# Portada de la administración de la empresa: resumen de usuarios, tiendas, cajas, CAI y emisor.
class Admin::InicioController < ApplicationController
  helper Admin::AyudantesDeVista

  def show
    authorize :navegacion, :admin?

    @membresias = policy_scope(Membresia)
    @tiendas = policy_scope(Tienda)
    @cajas = policy_scope(Caja)
    @rangos = policy_scope(CaiRango).includes(caja: :tienda).to_a
    ultimos = SerieDocumento.pluck(:caja_id, :tipo_documento, :ultimo_numero)
                            .to_h { |caja_id, tipo, ultimo| [ [ caja_id, tipo ], ultimo ] }
    @estados_cai = @rangos.map { |rango| rango.estado_administracion(ultimos.fetch([ rango.caja_id, rango.tipo_documento ], 0)) }.tally
    @faltantes_emisor = Current.empresa.faltantes_emisor
  end
end
