# Conciliación de una cuenta bancaria (fase 4): el saldo del estado de cuenta a la fecha de corte contra los libros, con
# los movimientos que el banco aún no refleja (en tránsito). Se recalcula hasta cerrarla; cerrada solo si cuadra.
module Contabilidad
  class ConciliacionesBancariasController < BaseController
    before_action :cargar_cuenta

    def new
      authorize [ :contabilidad, :banco ], :create?
      fecha = fecha_param(:fecha_corte) || Reportes::Periodo.hoy.prev_month.end_of_month
      @conciliacion = @cuenta.conciliaciones.find_by(fecha_corte: fecha) || @cuenta.conciliaciones.new(fecha_corte: fecha)
      @pendientes = pendientes_para(@conciliacion)
    end

    def create
      authorize [ :contabilidad, :banco ], :create?
      datos = params.expect(conciliacion_bancaria: %i[fecha_corte saldo_estado_cuenta notas])
      fecha = Date.iso8601(datos[:fecha_corte].to_s)
      @conciliacion = ConciliacionBancaria.preparar(@cuenta, fecha_corte: fecha, saldo_estado_cuenta: datos[:saldo_estado_cuenta],
                                                    conciliados: Array(params[:conciliados]), usuario: Current.usuario, notas: datos[:notas])
      if @conciliacion.persisted? && @conciliacion.errors.empty?
        redirect_to contabilidad_cuenta_bancaria_conciliacion_bancaria_path(@cuenta, @conciliacion), notice: "Conciliación guardada."
      else
        @pendientes = pendientes_para(@conciliacion)
        render :new, status: :unprocessable_content
      end
    rescue ArgumentError, TypeError
      redirect_to new_contabilidad_cuenta_bancaria_conciliacion_bancaria_path(@cuenta), alert: "Escriba la fecha de corte."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_cuenta_bancaria_path(@cuenta), alert: error.message
    end

    def show
      authorize [ :contabilidad, :banco ], :show?
      @conciliacion = @cuenta.conciliaciones.find(params[:id])
      @conciliados = @conciliacion.movimientos.order(:fecha, :id).to_a
      @transito = @conciliacion.cerrada? ? [] : @conciliacion.en_transito.order(:fecha, :id).to_a
    end

    def cerrar
      authorize [ :contabilidad, :banco ], :update?
      conciliacion = @cuenta.conciliaciones.find(params[:id])
      conciliacion.cerrar!(usuario: Current.usuario)
      redirect_to contabilidad_cuenta_bancaria_conciliacion_bancaria_path(@cuenta, conciliacion), notice: "Conciliación cerrada: cuadra."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_cuenta_bancaria_conciliacion_bancaria_path(@cuenta, conciliacion), alert: error.message
    end

    private
      def cargar_cuenta = @cuenta = CuentaBancaria.find(params[:cuenta_bancaria_id])

      def pendientes_para(conciliacion)
        MovimientoBancario.vigentes.where(cuenta_bancaria_id: @cuenta.id, fecha: ..conciliacion.fecha_corte)
                          .where("conciliacion_bancaria_id IS NULL OR conciliacion_bancaria_id = ?", conciliacion.id.to_i)
                          .order(:fecha, :id).to_a
      end
  end
end
