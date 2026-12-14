# Demo de una clínica dental: insumos que se gastan con cada paciente y productos de higiene que se venden.
#   bin/rails runner db/seeds/clinica_dental.rb
#
# Idempotente: se puede correr varias veces. Corre sobre la base de desarrollo; no en producción salvo SEED_DEMO=1.
# Datos inventados (empresa, RTN, CAI y personas). Contraseña: SEED_PASSWORD (por defecto "demo-504-demo").
# Lo que carga está en app/models/demo/clinica_dental.rb (la misma clínica que crea bin/rails demo:clinica en producción).
#
# Qué muestra:
#   - Catálogo con dos categorías: "Higiene (venta)" (cepillos, interdentales, enjuagues, pastas, hilo) e
#     "Insumos clínicos" (guantes, resinas, brochas de profilaxis, pasta profiláctica, mascarillas, eyectores).
#   - Servicios sin stock (consulta, limpieza, restauración, blanqueamiento) con receta: al facturarlos restan sus insumos.
#   - Compra al proveedor con varias líneas y la foto de su factura (db/seeds/archivos/, imagen de demostración).
#   - Orden de consumo interno: los insumos que pide la asistente, restados de un solo.
#   - Ventas facturadas en caja (factura 01 con CAI): higiene y servicios, en la misma venta.
#   - Kardex por producto y existencias bajo mínimo para cuadrar a fin de mes.
if Rails.env.production? && ENV["SEED_DEMO"] != "1"
  puts "clinica_dental: en producción no se carga (para cargarlo a propósito: SEED_DEMO=1)."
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

Demo::ClinicaDental.new(
  empresa: { rtn: "08019024000017", razon_social: "Clínica Dental Sonrisa, S. de R.L.",
             nombre_comercial: "Clínica Dental Sonrisa (demo)", direccion: "Col. Los Andes, 7 calle, San Pedro Sula",
             telefono: "2550-5040", email: "recepcion@sonrisa-demo.hn" },
  tienda: { nombre: "Clínica Los Andes", direccion: "Col. Los Andes, San Pedro Sula", telefono: "2550-5040" },
  usuarios: { usuario.("doctor@clinica.test", "Dr. Daniel Demo") => "admin",
              usuario.("recepcion@clinica.test", "Rebeca Recepción") => "cajero",
              usuario.("asistente@clinica.test", "Alicia Asistente") => "bodeguero" }
).cargar!

puts <<~TEXTO

  Clínica dental demo (contraseña: #{clave})
    doctor@clinica.test      admin      · todo: catálogo, compras, reportes, usuarios
    recepcion@clinica.test   cajero     · factura servicios e higiene en la caja Recepción
    asistente@clinica.test   bodeguero  · compras con foto y órdenes de consumo de insumos
TEXTO
