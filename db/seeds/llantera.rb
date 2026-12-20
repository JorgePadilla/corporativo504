# Demo de una llantera: llantas por medida y marca con su etiqueta QR, accesorios y servicios de taller.
#   bin/rails runner db/seeds/llantera.rb
#
# Idempotente: se puede correr varias veces. Corre sobre la base de desarrollo; no en producción salvo SEED_DEMO=1.
# Datos inventados (empresa, RTN, CAI y personas). Contraseña: SEED_PASSWORD (por defecto "demo-504-demo").
# Lo que carga (catálogo, proveedores, compra, ventas en dos tiendas, caja chica y conteo) está en
# app/models/demo/llantera.rb: la misma llantera que crea bin/rails demo:llantera en producción.
if Rails.env.production? && ENV["SEED_DEMO"] != "1"
  puts "llantera: en producción no se carga (para cargarlo a propósito: SEED_DEMO=1)."
  return
end

clave = ENV.fetch("SEED_PASSWORD", "demo-504-demo")

usuario = lambda do |email, nombre|
  Usuario.find_or_initialize_by(email: email).tap do |u|
    u.nombre = nombre
    u.activo = true
    u.password = clave if u.new_record?
    u.save!
  end
end

Demo::Llantera.new(
  empresa: { rtn: "05019026000031", razon_social: "Llantas y Servicios del Valle, S. de R.L.",
             nombre_comercial: "Llantera Demo 504", direccion: "Bulevar del Norte, frente a la gasolinera, San Pedro Sula",
             telefono: "2551-5040", email: "ventas@llantera-demo.hn" },
  tiendas: [ { nombre: "Llantera Bulevar del Norte", direccion: "Bulevar del Norte, San Pedro Sula", telefono: "2551-5040" },
             { nombre: "Llantera Salida a La Lima", direccion: "Salida a La Lima, San Pedro Sula", telefono: "2557-3030",
               bodega: "Bodega La Lima", caja: "Mostrador La Lima" } ],
  usuarios: { usuario.("dueno@llantera.test", "Rafael Ruedas") => "admin",
              usuario.("mostrador@llantera.test", "Carla Caja") => "cajero",
              usuario.("bodega@llantera.test", "Beto Bodega") => "bodeguero" }
).cargar!

puts <<~TEXTO

  Llantera demo (contraseña: #{clave})
    dueno@llantera.test       admin      · todo: catálogo, etiquetas, compras, caja chica, reportes, usuarios, aplica conteos
    mostrador@llantera.test   cajero     · vende llantas y servicios en la caja Mostrador
    bodega@llantera.test      bodeguero  · recibe mercadería escaneando, imprime etiquetas, ajustes, conteo físico
TEXTO
