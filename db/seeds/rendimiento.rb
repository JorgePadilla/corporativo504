# 5,000 productos para la prueba de rendimiento del cobro (docs/PLAN.md: < 300 ms).
#   bin/rails runner db/seeds/rendimiento.rb
# Idempotente: insert_all salta los códigos que ya existen. Va a la empresa demo principal.
CANTIDAD = Integer(ENV.fetch("PRODUCTOS", 5_000))

empresa = Empresa.find_by!(rtn: "08019012345678") # la de db/seeds.rb
tipos = %w[g15 g15 g15 exento g18]
ahora = Time.current

filas = Array.new(CANTIDAD) do |i|
  { empresa_id: empresa.id, codigo: format("REND-%05d", i + 1), nombre: "Producto de prueba #{i + 1}",
    categoria: "Rendimiento #{i % 20}", unidad: i % 7 == 0 ? "LB" : "UND", precio_centavos: 500 + (i * 37 % 20_000),
    costo_centavos: 300 + (i * 23 % 15_000), tipo_isv: tipos[i % tipos.size], created_at: ahora, updated_at: ahora }
end

antes, despues = ActsAsTenant.with_tenant(empresa) do
  inicial = Producto.count
  filas.each_slice(1_000) { |lote| Producto.insert_all(lote, unique_by: %i[empresa_id codigo]) }
  [ inicial, Producto.count ]
end
puts "Productos de #{empresa.nombre_visible}: #{antes} → #{despues}"
