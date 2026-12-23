# Abonos de clientes a una cuenta por cobrar (fase 6): por caja (con el turno si entra a una gaveta abierta) o banco. Se
# contabilizan al registrarlos; solo el abono por banco se anula (partida espejo).
module Contabilidad
  class AbonosClienteController < BaseController
    def create
      cuenta = alcance.find(params[:cuenta_por_cobrar_id])
      authorize [ :contabilidad, :cuentas_por_cobrar ], :abonar?
      datos = params.expect(abono_cliente: %i[monto fecha medio cuenta_bancaria_id tienda_id sesion_caja_id referencia]).to_h.symbolize_keys
      datos[:tienda_id] = nil unless tiendas_filtro.any? { |t| t.id.to_s == datos[:tienda_id].to_s }
      datos[:sesion_caja_id] = nil unless datos[:medio] == "caja" && SesionCaja.abierta.joins(:caja)
                                                                              .where(cajas: { tienda_id: tiendas_filtro.map(&:id) }).exists?(id: datos[:sesion_caja_id])
      datos[:cuenta_bancaria_id] = nil unless datos[:medio] == "banco"
      AbonoCliente.registrar!(cuenta_por_cobrar: cuenta, usuario: Current.usuario, **datos)
      redirect_to contabilidad_cuenta_por_cobrar_path(cuenta), notice: "Abono registrado y contabilizado."
    rescue ActiveRecord::RecordInvalid => error
      redirect_to contabilidad_cuenta_por_cobrar_path(cuenta), alert: error.record.errors.full_messages.to_sentence.presence || error.message
    rescue Contabilidad::Error => error
      redirect_to contabilidad_cuenta_por_cobrar_path(cuenta), alert: error.message
    end

    def anular
      abono = AbonoCliente.where(cuenta_por_cobrar_id: alcance.select(:id)).find(params[:id])
      authorize [ :contabilidad, :cuentas_por_cobrar ], :abonar?
      abono.anular!(motivo: params[:motivo], usuario: Current.usuario)
      redirect_to contabilidad_cuenta_por_cobrar_path(abono.cuenta_por_cobrar), notice: "Abono anulado (partida espejo)."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_cuenta_por_cobrar_path(abono.cuenta_por_cobrar), alert: error.message
    end

    private
      def alcance
        return CuentaPorCobrar.all if policy([ :contabilidad, :libro ]).show?

        CuentaPorCobrar.where(tienda_id: tiendas_filtro.map(&:id))
      end
  end
end
