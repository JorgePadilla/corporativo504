# Usuario plataforma real en producción (los seeds no cargan usuarios ahí). Pide la contraseña sin mostrarla,
# así no queda en el historial de la terminal ni en los logs:
#   bin/kamal app exec -i "bin/rails plataforma:crear_usuario EMAIL=tu@correo NOMBRE='Tu Nombre'"
namespace :plataforma do
  desc "Crea (o reactiva) un usuario plataforma; pide la contraseña por la terminal"
  task crear_usuario: :environment do
    require "io/console"

    email = ENV.fetch("EMAIL") { abort "Falta EMAIL=..." }
    nombre = ENV.fetch("NOMBRE", email.split("@").first)

    # Sin terminal (entrada por tubería) no se puede ocultar lo que se escribe: se lee tal cual.
    leer = -> { ($stdin.tty? ? $stdin.noecho(&:gets) : $stdin.gets).to_s.chomp }
    print "Contraseña (mínimo #{Usuario::CLAVE_MINIMA} caracteres): "
    clave = leer.call
    print "\nRepítela: "
    repetida = leer.call
    puts
    abort "Las contraseñas no coinciden." unless clave == repetida

    usuario = Usuario.find_or_initialize_by(email: email.strip.downcase)
    usuario.assign_attributes(nombre: nombre, plataforma: true, activo: true, password: clave)
    usuario.save!
    puts "Usuario plataforma listo: #{usuario.email}"
  rescue ActiveRecord::RecordInvalid => e
    abort e.record.errors.full_messages.to_sentence
  end
end
