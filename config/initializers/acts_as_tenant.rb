# Toda consulta a un modelo con acts_as_tenant exige empresa fijada; si no, lanza
# ActsAsTenant::Errors::NoTenantSet. Así un olvido falla en voz alta en vez de mezclar empresas.
#
# Para trabajar sin tenant (pantalla de escoger empresa, consola plataforma, seeds,
# jobs que recorren todas las empresas) hay que decirlo explícitamente:
#
#   ActsAsTenant.without_tenant { Empresa.find(id).tiendas.to_a }   # sin filtro
#   ActsAsTenant.with_tenant(empresa) { Producto.count }            # una empresa
#
# En las pruebas: con_tenant(empresa) { ... } (test/support/tenant_helper.rb).
# Usuario, Membresia, SesionUsuario y Empresa no son tenant y se consultan siempre.
ActsAsTenant.configure do |config|
  config.require_tenant = true
end
