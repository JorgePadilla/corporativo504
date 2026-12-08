# Conteo físico de una bodega con la pistola (llantera, cliente 2). Se abre, se escanea (Inventario::ConteoLineasController),
# se cierra (lo no contado queda en 0 y cada línea guarda la existencia del sistema), y un admin lo aplica (cada
# diferencia es un ajuste de kardex con la referencia CONTEO-<id>) o se cancela.
# Permisos: contar_inventario (admin, supervisor, bodeguero) y aplicar_conteo (admin), con el módulo inventario y solo
# en las bodegas que la membresía puede ver (ConteoInventarioPolicy). Un conteo de otra empresa o de una bodega que no
# puede ver da 404. El reporte de diferencias se exporta a Excel y PDF (show.xlsx, show.pdf).
module Inventario
  class ConteosController < BaseController
    permitir_formatos :xlsx, :pdf

    before_action :cargar_conteo, only: %i[ show cerrar aplicar cancelar ]

    # Un paso que no se puede dar (aplicar uno abierto, bodega inactiva...) vuelve al conteo con el motivo.
    rescue_from Inventario::Conteo::Error do |error|
      redirect_to inventario_conteo_path(@conteo), status: :see_other, alert: error.message
    end

    def index
      authorize ConteoInventario
      @conteos = paginar(policy_scope(ConteoInventario).order(id: :desc))
                 .includes(:iniciado_por, :aplicado_por, bodega: :tienda).to_a
      @lineas_por_conteo = ConteoLinea.where(conteo_inventario_id: @conteos.map(&:id)).group(:conteo_inventario_id).count
      @abiertos = policy_scope(ConteoInventario).estado_abierto.includes(:bodega).order(:id).to_a
    end

    def new
      authorize ConteoInventario, :create?
      @apertura = apertura(bodega_id: params[:bodega_id].presence || bodega_unica&.id)
    end

    def create
      authorize ConteoInventario, :create?
      @apertura = apertura(**formulario_params(:inventario_conteo_apertura, :bodega_id, :nota))
      if @apertura.guardar
        conteo = @apertura.conteo
        redirect_to inventario_conteo_path(conteo), status: :see_other,
                                                    notice: "Conteo #{conteo.referencia} abierto en #{conteo.bodega.nombre}. Empiece a escanear."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def show
      authorize @conteo
      @diferencias = Conteo::Diferencias.new(@conteo, medida: params[:medida], solo_con_diferencia: params[:solo_diferencia])
      respond_to do |format|
        format.html do
          if @conteo.estado_abierto?
            @lineas = @conteo.lineas.includes(:producto).order(updated_at: :desc, id: :desc).to_a
            render :contar
          end
        end
        format.xlsx { render xlsx: "show", filename: nombre_archivo("xlsx") }
        format.pdf do
          documento = Conteo::Pdf.new(@diferencias, empresa: Current.empresa, titulo: "Conteo físico #{@conteo.referencia}",
                                                    subtitulo: subtitulo_reporte, tienda: @conteo.bodega.nombre_con_tienda)
          send_data documento.render, filename: nombre_archivo("pdf"), type: "application/pdf", disposition: "attachment"
        end
      end
    end

    def cerrar
      authorize @conteo
      paso(Conteo::Flujo.cerrar!(@conteo), hecho: "Conteo cerrado. Revise las diferencias antes de aplicarlo.",
                                           sin_cambio: "El conteo ya estaba cerrado.")
    end

    def aplicar
      authorize @conteo
      paso(Conteo::Flujo.aplicar!(@conteo, Current.usuario),
           hecho: "Conteo aplicado: las diferencias quedaron como ajustes en el kardex con la referencia #{@conteo.referencia}.",
           sin_cambio: "El conteo ya estaba aplicado: no se registró nada otra vez.")
    end

    def cancelar
      authorize @conteo
      paso(Conteo::Flujo.cancelar!(@conteo), hecho: "Conteo cancelado. El inventario no cambió.",
                                             sin_cambio: "El conteo ya estaba cancelado.")
    end

    private
      def cargar_conteo
        @conteo = policy_scope(ConteoInventario).includes(:iniciado_por, :aplicado_por, bodega: :tienda).find(params[:id])
      end

      def apertura(**atributos) = Inventario::Conteo::Apertura.new(bodegas: policy_scope(Bodega), usuario: Current.usuario, **atributos)

      def bodega_unica
        bodegas = policy_scope(Bodega).activas.limit(2).to_a
        bodegas.first if bodegas.one?
      end

      # El paso ya corrió (o lanzó Conteo::Error, que se muestra como alerta).
      def paso(resultado, hecho:, sin_cambio:)
        redirect_to inventario_conteo_path(@conteo), status: :see_other, notice: (resultado == :hecho ? hecho : sin_cambio)
      end

      def subtitulo_reporte
        cierre = @conteo.cerrado_at ? Reportes::Formato.fecha_hora(@conteo.cerrado_at) : "sin cerrar"
        "Abierto #{Reportes::Formato.fecha_hora(@conteo.created_at)} · cerrado #{cierre}"
      end

      def nombre_archivo(extension) = "conteo-#{@conteo.id}-#{@conteo.bodega.nombre.parameterize}.#{extension}"
  end
end
