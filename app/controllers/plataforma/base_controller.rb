# Base de la consola plataforma: no necesita empresa activa (permitir_sin_empresa) y autoriza con
# Plataforma::*Policy (solo usuarios plataforma). Sin empresa no hay tenant: lo que es de una empresa corre
# dentro de con_tenant_de_la_empresa (ActsAsTenant.with_tenant, no es salida del tenant).
class Plataforma::BaseController < ApplicationController
  helper Admin::AyudantesDeVista
  permitir_sin_empresa

  private
    def cargar_empresa
      @empresa = Empresa.find(params[:empresa_id] || params[:id])
    end

    # around_action: la acción y su vista (carga perezosa incluida) con el tenant de @empresa.
    def con_tenant_de_la_empresa(&)
      cargar_empresa
      ActsAsTenant.with_tenant(@empresa, &)
    end
end
