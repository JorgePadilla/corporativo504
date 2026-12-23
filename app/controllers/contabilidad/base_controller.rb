# Base de los controladores del frente contabilidad. Todo lo de este frente pide, en su política, el permiso y que la
# empresa tenga el módulo (ApplicationPolicy#contabilidad?); lo que registra pide además contabilidad_activa?
# (pausado = solo lectura).
module Contabilidad
  class BaseController < ApplicationController
    helper_method :empresa_contable

    private
      def empresa_contable = Current.empresa
  end
end
