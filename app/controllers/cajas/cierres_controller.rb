# Cierre del turno (caja_cierre_path, congelada): conteo por denominación, cuadre contra v_cierre_sesion y,
# al cerrar, esperado/contado/diferencia guardados. Impresión del cierre en 80 mm (layout print).
module Cajas
  class CierresController < BaseController
    before_action { cargar_sesion }

    def new
      authorize @sesion, :cerrar?
      return redirect_to(caja_sesion_path(@sesion), notice: "Este turno ya está cerrado.") if @sesion.cerrada?

      @conteo = Cajas::Conteo.new
      preparar_cuadre
    end

    def create
      authorize @sesion, :cerrar?
      return redirect_to(caja_sesion_path(@sesion), alert: "Este turno ya estaba cerrado.") if @sesion.cerrada?

      @conteo = Cajas::Conteo.new(conteo_params)
      @notas = params[:notas].is_a?(String) ? params[:notas] : ""
      @error = error_del_formulario
      if @error
        preparar_cuadre
        return render(:new, status: :unprocessable_entity)
      end

      @sesion.cerrar!(efectivo_contado_centavos: @conteo.total_centavos, notas: @notas)
      redirect_to caja_sesion_path(@sesion), notice: aviso_de_cierre
    rescue SesionCaja::Cuadre::Error => error
      redirect_to caja_sesion_path(@sesion), alert: error.message
    end

    # Impresión del cierre (o corte parcial si el turno sigue abierto).
    def show
      authorize @sesion, :imprimir?
      preparar_cuadre
      render layout: "print"
    end

    private
      # conteo[<centavos>] por denominación. Sin conteo (todo en blanco) es un conteo de L 0.00; con otra forma
      # (conteo=abc) Cajas::Conteo lo marca como inválido y el formulario vuelve con el aviso.
      def conteo_params
        conteo = params.fetch(:conteo, {})
        return conteo unless conteo.is_a?(ActionController::Parameters)

        conteo.permit(*Cajas::Conteo::DENOMINACIONES.map { |d| d.centavos.to_s })
      end

      def error_del_formulario
        return @conteo.errores.to_sentence unless @conteo.valid?

        maximo = SesionCaja::Cuadre::NOTAS_MAXIMO
        notas = SesionCaja.normalizar_notas(@notas).to_s
        "Las notas del cierre no pueden pasar de #{maximo} caracteres (tienen #{notas.length})." if notas.length > maximo
      end

      def preparar_cuadre
        @cuadre = @sesion.cuadre
        @ver_cuadre = policy(@sesion).ver_cuadre?
        @entradas = @sesion.entradas_centavos
        @salidas = @sesion.salidas_centavos
        facturas = @sesion.facturas.factura.emitida
        @ventas = { total: facturas.sum(:total_centavos), cantidad: facturas.count,
                    isv15: facturas.sum(:isv15_centavos), isv18: facturas.sum(:isv18_centavos) }
      end

      def aviso_de_cierre
        resultado = @sesion.resultado_cierre
        return "#{@sesion.caja.nombre} cerrada. #{resultado}." if @sesion.cuadrada?

        "#{@sesion.caja.nombre} cerrada. #{resultado} de #{Dinero.lempiras(@sesion.diferencia_centavos.abs)}: " \
          "queda pendiente de aprobación del supervisor."
      end
  end
end
