# Cuentas por cobrar (fase 6): auxiliar por cliente con su antigüedad (días desde la fecha), el detalle con sus abonos y
# los saldos iniciales (lo que se debía al inicio de la contabilidad). Las de las ventas al crédito las crea el barrido.
module Contabilidad
  class CuentasPorCobrarController < BaseController
    permitir_formatos :xlsx
    before_action :cargar_cuenta, only: %i[show anular]

    def index
      authorize [ :contabilidad, :cuentas_por_cobrar ], :index?
      CuentasPorCobrar.sincronizar!(empresa_contable) if empresa_contable.contabilidad_activa?
      @al = Reportes::Periodo.hoy
      cuentas = alcance.vigentes.includes(:abonos, factura: :pagos).antiguas.to_a
      @antiguedad = Antiguedad.new(cuentas, tramos: Antiguedad::EDAD, tercero: ->(c) { c.cliente_nombre },
                                            dias: ->(c) { (@al - c.fecha).to_i }, saldo: ->(c) { c.saldo_centavos })
      @abiertas = cuentas.reject { |c| c.saldo_centavos.zero? }
      respond_to do |format|
        format.html
        format.xlsx { render xlsx: "index", filename: "cuentas-por-cobrar-#{@al.iso8601}.xlsx" }
      end
    end

    def show
      authorize [ :contabilidad, :cuentas_por_cobrar ], :show?
      @abonos = @cuenta.abonos.order(:fecha, :id).includes(:cuenta_bancaria).to_a
      @cuentas_bancarias = CuentaBancaria.activas.en_orden.to_a
      @sesiones = SesionCaja.abierta.joins(:caja).where(cajas: { tienda_id: tiendas_filtro.map(&:id) }).includes(caja: :tienda).to_a
    end

    def new
      authorize [ :contabilidad, :cuentas_por_cobrar ], :registrar?
      @cuenta = CuentaPorCobrar.new(origen: "apertura", fecha: empresa_contable.contabilidad_desde - 1)
      preparar_formulario
    end

    def create
      authorize [ :contabilidad, :cuentas_por_cobrar ], :registrar?
      datos = params.expect(cuenta_por_cobrar: %i[cliente_id cliente_nombre factura_id tienda_id fecha vencimiento monto descripcion]).to_h.symbolize_keys
      datos[:cliente_id] = datos[:cliente_id].presence
      datos[:factura_id] = datos[:factura_id].presence
      datos[:vencimiento] = datos[:vencimiento].presence
      datos[:tienda_id] = nil unless tiendas_filtro.any? { |t| t.id.to_s == datos[:tienda_id].to_s }
      @cuenta = CuentaPorCobrar.registrar_apertura!(usuario: Current.usuario, **datos)
      redirect_to contabilidad_cuenta_por_cobrar_path(@cuenta), notice: "Saldo inicial registrado y contabilizado."
    rescue ActiveRecord::RecordInvalid => error
      @cuenta = error.record
      preparar_formulario
      render :new, status: :unprocessable_content
    rescue Contabilidad::Error => error
      @cuenta = CuentaPorCobrar.new(datos.merge(origen: "apertura")).tap { |c| c.errors.add(:base, error.message) }
      preparar_formulario
      render :new, status: :unprocessable_content
    end

    def anular
      authorize [ :contabilidad, :cuentas_por_cobrar ], :registrar?
      @cuenta.anular!(motivo: params[:motivo], usuario: Current.usuario)
      redirect_to contabilidad_cuenta_por_cobrar_path(@cuenta), notice: "Saldo inicial anulado (partida espejo)."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_cuenta_por_cobrar_path(@cuenta), alert: error.message
    end

    private
      # El supervisor ve las de sus tiendas; quien ve toda la contabilidad, todas.
      def alcance
        return CuentaPorCobrar.all if policy([ :contabilidad, :libro ]).show?

        CuentaPorCobrar.where(tienda_id: tiendas_filtro.map(&:id))
      end

      def cargar_cuenta = @cuenta = alcance.find(params[:id])

      def preparar_formulario
        @clientes = Cliente.order(:nombre).limit(500).to_a
        desde = Reportes::Periodo.dia(empresa_contable.contabilidad_desde).begin
        @facturas = ::Factura.factura.emitida.where(created_at: ...desde).where(id: ::Pago.where(forma: "credito").select(:factura_id))
                             .where.not(id: CuentaPorCobrar.vigentes.where.not(factura_id: nil).select(:factura_id))
                             .order(created_at: :desc).limit(200).to_a
      end
  end
end
