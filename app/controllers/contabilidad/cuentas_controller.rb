# Catálogo de cuentas de la empresa: árbol por código. Se agregan cuentas y se cambian nombres; el código de una cuenta
# de la plantilla o con movimientos no cambia.
module Contabilidad
  class CuentasController < BaseController
    CAMPOS = %i[codigo nombre acepta_movimiento activa].freeze

    before_action :cargar_cuenta, only: %i[edit update]

    def index
      authorize [ :contabilidad, CuentaContable ]
      @cuentas = CuentaContable.en_orden.to_a
    end

    def new
      @cuenta = CuentaContable.new(acepta_movimiento: true, activa: true)
      authorize [ :contabilidad, @cuenta ]
    end

    def create
      @cuenta = CuentaContable.new(params.expect(cuenta_contable: CAMPOS))
      authorize [ :contabilidad, @cuenta ]
      if @cuenta.save
        redirect_to contabilidad_cuentas_path, notice: "Cuenta #{@cuenta.etiqueta} creada."
      else
        render :new, status: :unprocessable_content
      end
    rescue ActiveRecord::RecordNotUnique
      @cuenta.errors.add(:codigo, :taken)
      render :new, status: :unprocessable_content
    end

    def edit
      authorize [ :contabilidad, @cuenta ]
    end

    def update
      authorize [ :contabilidad, @cuenta ]
      if @cuenta.update(params.expect(cuenta_contable: CAMPOS))
        redirect_to contabilidad_cuentas_path, notice: "Cuenta #{@cuenta.etiqueta} actualizada."
      else
        render :edit, status: :unprocessable_content
      end
    end

    private
      def cargar_cuenta = @cuenta = CuentaContable.find(params[:id])
  end
end
