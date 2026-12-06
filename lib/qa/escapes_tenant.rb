# Busca en app/ las salidas del tenant que acts_as_tenant no bloquea (bin/rails qa:tenant):
#   .unscoped   rewhere(empresa_id ...)   unscope(where: :empresa_id) / unscope(:where)   ActsAsTenant.without_tenant
# Cada uso legítimo lleva al final de la línea el comentario `# sin_tenant: <motivo>`; si no, es un error.
# Las líneas que son solo comentario no cuentan.
#
#   Qa::EscapesTenant.revisar(Rails.root.join("app"))  # => ["app/models/x.rb:12: Producto.unscoped.where(...)"]
module Qa
  module EscapesTenant
    PATRON = /
      \.unscoped\b |
      \brewhere\(\s*["':]?empresa_id |
      \bunscope\(\s*(?:where:\s*:empresa_id|:where\b) |
      \bActsAsTenant\.without_tenant\b
    /x
    ANOTACION = /#\s*sin_tenant:\s*\S/
    COMENTARIO = /\A\s*(?:#|<%#)/
    ARCHIVOS = "**/*.{rb,erb,rake}".freeze

    module_function

    def revisar(directorio)
      base = Pathname(directorio)
      Dir.glob(base.join(ARCHIVOS).to_s).sort.flat_map do |archivo|
        relativo = Pathname(archivo).relative_path_from(base.parent).to_s
        File.foreach(archivo).with_index(1).filter_map do |linea, numero|
          next if linea.match?(COMENTARIO) || !linea.match?(PATRON) || linea.match?(ANOTACION)

          "#{relativo}:#{numero}: #{linea.strip}"
        end
      end
    end
  end
end
