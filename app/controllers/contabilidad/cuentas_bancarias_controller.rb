# Cuentas bancarias de la empresa (fase 4): cada una es una subcuenta de Bancos. En la ficha, sus movimientos y
# conciliaciones; "recibe transferencias" apunta ahí los cobros por transferencia del POS (enlace "banco").
module Contabilidad
  class CuentasBancariasController < BaseController
    before_action :cargar_cuenta, only: %i[show edit update]

    def index
      authorize [ :contabilidad, :banco ], :index?
      @cuentas = CuentaBancaria.en_orden.includes(:cuenta_contable).to_a
    end

    def show
      authorize [ :contabilidad, :banco ], :show?
      @movimientos = @cuenta.movimientos.recientes.includes(:cuenta_contrapartida, :tienda, :conciliacion_bancaria).limit(200).to_a
      @conciliaciones = @cuenta.conciliaciones.recientes.limit(24).to_a
    end

    def new
      authorize [ :contabilidad, :banco ], :create?
      @cuenta = CuentaBancaria.new
    end

    def create
      authorize [ :contabilidad, :banco ], :create?
      datos = params.expect(cuenta_bancaria: %i[banco numero nombre recibe_transferencias])
      @cuenta = CuentaBancaria.abrir!(banco: datos[:banco], numero: datos[:numero], nombre: datos[:nombre],
                                      recibe_transferencias: datos[:recibe_transferencias] == "1")
      redirect_to contabilidad_cuenta_bancaria_path(@cuenta), notice: "Cuenta bancaria creada (#{@cuenta.cuenta_contable.etiqueta})."
    rescue ActiveRecord::RecordInvalid => error
      @cuenta = error.record.is_a?(CuentaBancaria) ? error.record : CuentaBancaria.new(datos.except(:recibe_transferencias))
      @cuenta.errors.add(:base, error.message) unless error.record.is_a?(CuentaBancaria)
      render :new, status: :unprocessable_content
    end

    def edit
      authorize [ :contabilidad, :banco ], :update?
    end

    def update
      authorize [ :contabilidad, :banco ], :update?
      datos = params.expect(cuenta_bancaria: %i[nombre activa recibe_transferencias])
      CuentaBancaria.transaction do
        @cuenta.update!(datos.except(:recibe_transferencias))
        @cuenta.recibir_transferencias! if datos[:recibe_transferencias] == "1"
      end
      redirect_to contabilidad_cuenta_bancaria_path(@cuenta), notice: "Cuenta bancaria actualizada."
    rescue ActiveRecord::RecordInvalid
      render :edit, status: :unprocessable_content
    end

    private
      def cargar_cuenta = @cuenta = CuentaBancaria.find(params[:id])
  end
end
