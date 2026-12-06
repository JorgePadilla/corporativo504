# Apertura del turno con su fondo inicial: GET/POST /caja/cajas/:caja_id/abrir (caja_abrir_path, congelada).
module Cajas
  class AperturasController < BaseController
    before_action :cargar_caja

    def new
      @sesion = SesionCaja.new(caja: @caja, usuario: Current.usuario)
      authorize @sesion, :create?
      redirigir_turno_abierto if @caja.sesion_abierta
    end

    def create
      @sesion = SesionCaja.new(caja: @caja, usuario: Current.usuario)
      authorize @sesion, :create?
      return redirigir_turno_abierto if @caja.sesion_abierta

      @fondo_texto = params.dig(:apertura, :fondo_inicial).to_s
      fondo = Cajas::Monto.parse(@fondo_texto)
      raise SesionCaja::Cuadre::Error, "Escriba el fondo inicial (puede ser 0)." if fondo.nil?

      sesion = SesionCaja.abrir!(caja: @caja, usuario: Current.usuario, fondo_inicial_centavos: fondo)
      redirect_to ruta_venta(sesion), notice: "#{@caja.nombre} abierta con un fondo de #{Dinero.lempiras(fondo)}."
    rescue ArgumentError, SesionCaja::Cuadre::Error => error
      @error = error.message
      render :new, status: :unprocessable_entity
    end

    private
      def cargar_caja
        @caja = Caja.includes(:tienda).find(params[:caja_id])
      end

      # La caja ya tiene turno: quien puede operarlo sigue a vender; los demás vuelven a la lista.
      def redirigir_turno_abierto
        abierta = @caja.sesion_abierta
        if policy(abierta).show?
          redirect_to ruta_venta(abierta), notice: "#{@caja.nombre} ya tiene un turno abierto."
        else
          redirect_to caja_root_path, alert: "#{@caja.nombre} ya tiene un turno abierto por #{abierta.usuario.nombre}."
        end
      end
  end
end
