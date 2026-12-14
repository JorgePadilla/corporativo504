# Usuario plataforma real en producción (los seeds no cargan usuarios ahí). Pide la contraseña sin mostrarla,
# así no queda en el historial de la terminal ni en los logs:
#   bin/kamal app exec -i "bin/rails plataforma:crear_usuario EMAIL=tu@correo NOMBRE='Tu Nombre'"
namespace :plataforma do
  desc "Crea (o reactiva) un usuario plataforma; pide la contraseña por la terminal"
  task crear_usuario: :environment do
    email = ENV.fetch("EMAIL") { abort "Falta EMAIL=..." }
    nombre = ENV.fetch("NOMBRE", email.split("@").first)

    clave = ClavePorTerminal.pedir

    usuario = Usuario.find_or_initialize_by(email: email.strip.downcase)
    usuario.assign_attributes(nombre: nombre, plataforma: true, activo: true, password: clave)
    usuario.save!
    puts "Usuario plataforma listo: #{usuario.email}"
  rescue ClavePorTerminal::NoCoinciden => e
    abort e.message
  rescue ActiveRecord::RecordInvalid => e
    abort e.record.errors.full_messages.to_sentence
  end
end
