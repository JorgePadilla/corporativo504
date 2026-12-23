# Partidas del Libro Diario. Las manuales (apertura, ajustes, lo que el POS no registra: préstamos, depreciación,
# planilla...) se escriben como borrador, se revisan y se contabilizan; contabilizadas no cambian y se corrigen con una
# reversión (Código de Comercio Art. 434). Las automáticas (fase 2) llegan ya contabilizadas.
module Contabilidad
  class PartidasController < BaseController
    TIPOS_MANUALES = %w[manual ajuste apertura].freeze
    LINEAS_EN_BLANCO = 4

    before_action :cargar_partida, only: %i[show edit update destroy contabilizar revertir]

    def index
      authorize [ :contabilidad, Partida ]
      @estado = params[:estado].to_s.presence_in(Partida.estados.keys)
      partidas = Partida.entre(desde, hasta)
      partidas = partidas.where(estado: @estado) if @estado
      @partidas = partidas.en_orden.includes(:lineas).limit(500).to_a
      @borradores = Partida.estado_borrador.count
    end

    def show
      authorize [ :contabilidad, @partida ]
    end

    def new
      @partida = Partida.new(fecha: Reportes::Periodo.hoy, tipo: "manual")
      authorize [ :contabilidad, @partida ]
      preparar_formulario
    end

    def create
      @partida = Partida.new(atributos.merge(usuario: Current.usuario))
      authorize [ :contabilidad, @partida ]
      guardar(:new)
    end

    def edit
      authorize [ :contabilidad, @partida ]
      preparar_formulario
    end

    def update
      authorize [ :contabilidad, @partida ]
      @partida.assign_attributes(atributos)
      guardar(:edit)
    end

    def destroy
      authorize [ :contabilidad, @partida ]
      @partida.destroy!
      redirect_to contabilidad_partidas_path, notice: "Borrador eliminado."
    end

    def contabilizar
      authorize [ :contabilidad, @partida ]
      @partida.contabilizar!
      redirect_to contabilidad_partida_path(@partida), notice: "Partida contabilizada."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_partida_path(@partida), alert: error.message
    end

    def revertir
      authorize [ :contabilidad, @partida ]
      reversion = Reversion.revertir!(@partida, motivo: params[:motivo], usuario: Current.usuario)
      redirect_to contabilidad_partida_path(reversion), notice: "Partida revertida: esta es la reversión."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_partida_path(@partida), alert: error.message
    end

    private
      def cargar_partida = @partida = Partida.find(params[:id])

      def atributos
        datos = params.expect(partida: [ :fecha, :concepto, :tipo, :tienda_id,
                                         lineas_attributes: [ [ :id, :cuenta_contable_id, :debe, :haber, :descripcion, :_destroy ] ] ])
        datos[:tipo] = "manual" unless TIPOS_MANUALES.include?(datos[:tipo])
        datos[:tienda_id] = nil unless tiendas_filtro.any? { |t| t.id.to_s == datos[:tienda_id].to_s }
        datos
      end

      # Guarda el borrador (las líneas llevan la tienda de la partida) y, con "Guardar y contabilizar", lo contabiliza.
      # Si no se puede contabilizar (no cuadra, mes cerrado), el borrador queda guardado con el aviso.
      def guardar(vista)
        @partida.lineas.each { |linea| linea.tienda_id = @partida.tienda_id }
        unless @partida.save
          preparar_formulario
          return render(vista, status: :unprocessable_content)
        end
        return redirect_to(contabilidad_partida_path(@partida), notice: "Borrador guardado.") if params[:contabilizar].blank?

        @partida.contabilizar!
        redirect_to contabilidad_partida_path(@partida), notice: "Partida contabilizada."
      rescue Contabilidad::Error => error
        redirect_to contabilidad_partida_path(@partida), alert: "Borrador guardado, pero no se contabilizó: #{error.message}"
      end

      def preparar_formulario
        faltan = [ LINEAS_EN_BLANCO - @partida.lineas.reject(&:marked_for_destruction?).size, 2 ].max
        faltan.times { @partida.lineas.build }
        @cuentas = CuentaContable.activas.de_movimiento.en_orden.to_a
      end
  end
end
