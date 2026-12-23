# Documentos de proveedores (fase 5): facturas de compra de inventario (cubren las compras del bodeguero) y de gastos
# operativos (agua, luz, alquiler...). Se contabilizan al registrarlos; al contado llevan su pago en el mismo paso. No se
# modifican: sin pagos, se anulan (partida espejo).
module Contabilidad
  class DocumentosProveedorController < BaseController
    CAMPOS = %i[tipo comprobante proveedor_id proveedor_nombre rtn cai numero fecha_documento fecha_vencimiento categoria_gasto_id
                tienda_id subtotal_exento subtotal_g15 subtotal_g18 isv15 isv18 condicion descripcion de_apertura].freeze
    CAMPOS_PAGO = %i[medio cuenta_bancaria_id sesion_caja_id referencia].freeze

    before_action :cargar_documento, only: %i[show anular]

    def index
      authorize [ :contabilidad, :cuentas_por_pagar ], :index?
      @estado = params[:estado].to_s.presence_in(%w[por_pagar pagados anulados])
      documentos = DocumentoProveedor.where(fecha_documento: desde..hasta).or(DocumentoProveedor.where(de_apertura: true))
      documentos = documentos.vigentes if @estado.in?([ "por_pagar", "pagados" ])
      documentos = documentos.where.not(anulado_at: nil) if @estado == "anulados"
      @documentos = documentos.recientes.includes(:categoria_gasto, :pagos).limit(500).to_a
      @documentos.select! { |d| d.saldo_centavos.positive? } if @estado == "por_pagar"
      @documentos.select! { |d| d.saldo_centavos.zero? } if @estado == "pagados"
    end

    def show
      authorize [ :contabilidad, :cuentas_por_pagar ], :show?
      @pagos = @documento.pagos.order(:fecha, :id).includes(:cuenta_bancaria, :tienda).to_a
      preparar_pago
    end

    def new
      authorize [ :contabilidad, :cuentas_por_pagar ], :registrar?
      @documento = DocumentoProveedor.new(tipo: params[:tipo].to_s.presence_in(DocumentoProveedor::TIPOS) || "gasto",
                                          fecha_documento: Reportes::Periodo.hoy, comprobante: "factura_cai", condicion: "contado")
      preparar_formulario
    end

    def create
      authorize [ :contabilidad, :cuentas_por_pagar ], :registrar?
      datos = atributos
      @documento = DocumentoProveedor.registrar!(datos, usuario: Current.usuario, compras: Array(params[:compras]),
                                                 pago: (atributos_pago(datos) if datos[:condicion] == "contado"))
      redirect_to contabilidad_documento_proveedor_path(@documento), notice: "Documento registrado y contabilizado."
    rescue ActiveRecord::RecordInvalid => error
      @documento = error.record.is_a?(DocumentoProveedor) ? error.record : DocumentoProveedor.new(datos).tap { |d| d.errors.add(:base, error.message) }
      preparar_formulario
      render :new, status: :unprocessable_content
    rescue Contabilidad::Error => error
      @documento = DocumentoProveedor.new(datos).tap { |d| d.errors.add(:base, error.message) }
      preparar_formulario
      render :new, status: :unprocessable_content
    end

    def anular
      authorize [ :contabilidad, :cuentas_por_pagar ], :registrar?
      @documento.anular!(motivo: params[:motivo], usuario: Current.usuario)
      redirect_to contabilidad_documento_proveedor_path(@documento), notice: "Documento anulado (partida espejo)."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_documento_proveedor_path(@documento), alert: error.message
    end

    private
      def cargar_documento = @documento = DocumentoProveedor.find(params[:id])

      def atributos
        datos = params.expect(documento_proveedor: CAMPOS).to_h.symbolize_keys
        datos[:tienda_id] = nil unless tiendas_filtro.any? { |t| t.id.to_s == datos[:tienda_id].to_s }
        datos[:proveedor_id] = datos[:proveedor_id].presence
        datos[:categoria_gasto_id] = datos[:categoria_gasto_id].presence
        datos[:de_apertura] = datos[:de_apertura] == "1"
        datos[:condicion] = "credito" if datos[:de_apertura]
        datos
      end

      def atributos_pago(datos)
        pago = params.fetch(:pago, {}).permit(*CAMPOS_PAGO).to_h.symbolize_keys
        pago[:tienda_id] = datos[:tienda_id]
        pago[:sesion_caja_id] = nil unless pago[:medio] == "caja" && sesiones_abiertas.any? { |s| s.id.to_s == pago[:sesion_caja_id].to_s }
        pago[:cuenta_bancaria_id] = nil unless pago[:medio] == "banco"
        pago
      end

      def sesiones_abiertas
        @sesiones_abiertas ||= SesionCaja.abierta.joins(:caja).where(cajas: { tienda_id: tiendas_filtro.map(&:id) })
                                         .includes(caja: :tienda).order(:abierta_at).to_a
      end

      def preparar_formulario
        @proveedores = Proveedor.activos.por_nombre.to_a
        @categorias = CategoriaGasto.activas.order(:nombre).to_a
        @cuentas_bancarias = CuentaBancaria.activas.en_orden.to_a
        @sesiones = sesiones_abiertas
        facturadas = DocumentoProveedorCompra.vigentes.select(:compra_id)
        @compras = ::Compra.where(created_at: Reportes::Periodo.dia(empresa_contable.contabilidad_desde).begin..)
                           .where.not(id: facturadas).includes(bodega: :tienda).order(created_at: :desc).limit(200).to_a
      end

      def preparar_pago
        @cuentas_bancarias = CuentaBancaria.activas.en_orden.to_a
        @sesiones = sesiones_abiertas
      end
  end
end
