# Base de los controladores del frente caja (módulo Cajas::, no Caja::: Caja es un modelo).
module Cajas
  class BaseController < ApplicationController
    helper_method :ruta_venta, :hora_honduras

    private
      # Turno por id dentro de la empresa activa (otra empresa => 404 por acts_as_tenant).
      def cargar_sesion(id = params[:id])
        @sesion = SesionCaja.includes(caja: :tienda).find(id)
      end

      # Pantalla de venta de la caja (frente pos). Ruta congelada pos_venta_path(caja); mientras pos no se
      # integra, la caja manda al turno.
      def ruta_venta(sesion)
        if Rails.application.routes.named_routes.key?(:pos_venta)
          pos_venta_path(sesion.caja)
        else
          caja_sesion_path(sesion)
        end
      end

      def hora_honduras(momento, formato = :default)
        momento && I18n.l(momento.in_time_zone, format: formato).strip
      end
  end
end
