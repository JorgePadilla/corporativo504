# Tenant en las pruebas. Nunca hay un tenant fijo para todo el proceso: cada prueba lo fija
# solo dentro del bloque que lo necesita.
#
#   con_tenant(empresas(:principal)) { assert_equal 3, Producto.count }
#   assert_aislado(Producto, propia: empresas(:principal), ajena: empresas(:secundaria))
#
# Los accesos a fixtures (productos(:arroz), cajas(:caja1)...) funcionan sin tenant.
module TenantHelper
  def con_tenant(empresa, &)
    ActsAsTenant.with_tenant(empresa, &)
  end

  def sin_tenant(&)
    ActsAsTenant.without_tenant(&)
  end

  # Prueba de aislamiento entre empresas para un modelo con acts_as_tenant: con el tenant de
  # `propia`, los registros de `ajena` no aparecen en consultas, find lanza RecordNotFound y
  # todo lo visible es de `propia`. Exige que `ajena` tenga al menos un registro del modelo
  # (créelo antes con sin_tenant / con_tenant(ajena) si las fixtures no lo traen).
  # Las vistas sin llave primaria (VentaDiaria, NotaCreditoDiaria) se comparan por empresa_id.
  def assert_aislado(modelo, propia:, ajena:)
    return assert_aislado_sin_llave(modelo, propia:, ajena:) if modelo.primary_key.nil?

    ids_ajenos = sin_tenant { modelo.where(empresa_id: ajena.id).pluck(modelo.primary_key) }
    assert ids_ajenos.any?, "#{modelo.name}: la empresa ajena no tiene registros; la prueba de aislamiento no prueba nada"

    con_tenant(propia) do
      assert_empty modelo.where(modelo.primary_key => ids_ajenos).to_a,
                   "#{modelo.name}: se ven registros de #{ajena.razon_social}"
      assert_raises(ActiveRecord::RecordNotFound) { modelo.find(ids_ajenos.first) }
      assert modelo.all.all? { |registro| registro.empresa_id == propia.id },
             "#{modelo.name}: hay registros de otra empresa en la consulta"
    end
  end

  def assert_aislado_sin_llave(modelo, propia:, ajena:)
    assert sin_tenant { modelo.where(empresa_id: ajena.id).exists? },
           "#{modelo.name}: la empresa ajena no tiene registros; la prueba de aislamiento no prueba nada"

    con_tenant(propia) do
      assert_empty modelo.distinct.pluck(:empresa_id) - [ propia.id ], "#{modelo.name}: hay filas de otra empresa en la consulta"
      refute modelo.where(empresa_id: ajena.id).exists?, "#{modelo.name}: se ven filas de #{ajena.razon_social}"
    end
  end

  # Para pruebas de integración y de sistema: la respuesta no contiene datos de la otra empresa.
  #   get productos_path; assert_respuesta_aislada(productos(:clavos).nombre)
  # Exige una respuesta que muestre algo: en integración, un 2xx (una redirección al login o un 403
  # no prueban nada); en sistema, que no esté en la pantalla de entrada. Busca cada texto tal cual,
  # escapado como lo pinta ERB ("Tom &amp; Jerry&#39;s") y en el texto visible del HTML.
  def assert_respuesta_aislada(*textos_ajenos)
    if respond_to?(:page)
      refute_equal new_session_path, page.current_path,
                   "assert_respuesta_aislada: la página es la de entrada; no hay nada que comparar"
      cuerpo = page.html
    else
      assert response.successful?,
             "assert_respuesta_aislada necesita una respuesta 2xx; fue #{response.status}" \
             "#{" a #{response.location}" if response.redirect?}"
      cuerpo = response.body
    end

    visible = Nokogiri::HTML(cuerpo).text
    textos_ajenos.each do |texto|
      texto = texto.to_s
      [ cuerpo.include?(texto), cuerpo.include?(ERB::Util.html_escape(texto)), visible.include?(texto) ].each do |aparece|
        refute aparece, "La respuesta muestra un dato de otra empresa: #{texto.inspect}"
      end
    end
  end
end
