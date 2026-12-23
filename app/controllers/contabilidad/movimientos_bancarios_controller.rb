# Movimientos de una cuenta bancaria (fase 4): depósito de caja, liquidación de tarjetas, transferencias, abonos, cargos y
# retiros. Cada uno se contabiliza al guardarlo; no se borran: se anulan (partida espejo).
module Contabilidad
  class MovimientosBancariosController < BaseController
    CAMPOS = %i[tipo fecha monto comision descripcion referencia cuenta_contrapartida_id tienda_id sesion_caja_id].freeze

    def new
      @cuenta = CuentaBancaria.find(params[:cuenta_bancaria_id])
      authorize [ :contabilidad, :banco ], :create?
      @movimiento = @cuenta.movimientos.new(tipo: params[:tipo].to_s.presence_in(MovimientoBancario::TIPOS) || "deposito_caja",
                                            fecha: Reportes::Periodo.hoy)
      preparar_formulario
    end

    def create
      @cuenta = CuentaBancaria.find(params[:cuenta_bancaria_id])
      authorize [ :contabilidad, :banco ], :create?
      @movimiento = MovimientoBancario.registrar!(cuenta_bancaria: @cuenta, usuario: Current.usuario, **atributos)
      redirect_to contabilidad_cuenta_bancaria_path(@cuenta), notice: "Movimiento registrado y contabilizado."
    rescue ActiveRecord::RecordInvalid => error
      @movimiento = error.record.is_a?(MovimientoBancario) ? error.record : @cuenta.movimientos.new(atributos).tap { |m| m.errors.add(:base, error.message) }
      preparar_formulario
      render :new, status: :unprocessable_content
    rescue Contabilidad::Error => error
      @movimiento = @cuenta.movimientos.new(atributos).tap { |m| m.errors.add(:base, error.message) }
      preparar_formulario
      render :new, status: :unprocessable_content
    end

    def anular
      movimiento = MovimientoBancario.find(params[:id])
      authorize [ :contabilidad, :banco ], :update?
      movimiento.anular!(motivo: params[:motivo], usuario: Current.usuario)
      redirect_to contabilidad_cuenta_bancaria_path(movimiento.cuenta_bancaria), notice: "Movimiento anulado (partida espejo)."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_cuenta_bancaria_path(movimiento.cuenta_bancaria), alert: error.message
    end

    private
      def atributos
        datos = params.expect(movimiento_bancario: CAMPOS).to_h.symbolize_keys
        datos[:tienda_id] = nil unless tiendas_filtro.any? { |t| t.id.to_s == datos[:tienda_id].to_s }
        datos[:sesion_caja_id] = nil unless sesiones_abiertas.any? { |s| s.id.to_s == datos[:sesion_caja_id].to_s }
        datos[:cuenta_contrapartida_id] = datos[:cuenta_contrapartida_id].presence
        datos
      end

      def sesiones_abiertas
        @sesiones_abiertas ||= SesionCaja.abierta.joins(:caja).where(cajas: { tienda_id: tiendas_filtro.map(&:id) })
                                         .includes(caja: :tienda).order(:abierta_at).to_a
      end

      def preparar_formulario
        @cuentas = CuentaContable.activas.de_movimiento.en_orden.where.not(id: @cuenta.cuenta_contable_id).to_a
        @sesiones = sesiones_abiertas
      end
  end
end
