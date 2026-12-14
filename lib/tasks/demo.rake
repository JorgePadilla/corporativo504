# Cuenta de prueba de una clínica dental en producción (docs/DECISIONES.md, "Cuentas demo en producción"):
# empresa "Clínica Dental (demo)" en plan Total, catálogo dental, compra, consumo y 6 facturas de muestra con el CAI
# DEMO-SIN-VALOR-FISCAL, y un solo admin. Pide la contraseña sin mostrarla y no manda correos:
#   bin/kamal app exec -i "bin/rails demo:clinica EMAIL=odontologo@miclinica.test NOMBRE='Odontólogo Demo'"
# Se puede volver a correr (cambia la contraseña; no duplica nada). Para apagarla: desactivar la empresa en la consola.
namespace :demo do
  desc "Crea (o actualiza) la clínica dental de prueba con un admin; pide la contraseña por la terminal"
  task clinica: :environment do
    email = ENV.fetch("EMAIL") { abort "Falta EMAIL=..." }
    nombre = ENV.fetch("NOMBRE", email.split("@").first)

    clave = ClavePorTerminal.pedir
    empresa = Demo::ClinicaDental.cuenta_de_prueba!(email: email, nombre: nombre, clave: clave)
    puts "Lista: #{empresa.razon_social} (plan Total) · admin #{email.strip.downcase} · https://#{ENV.fetch("APP_HOST", "app.corporativo504.com")}"
  rescue ClavePorTerminal::NoCoinciden, Demo::ClinicaDental::CorreoOcupado => e
    abort e.message
  rescue ActiveRecord::RecordInvalid => e
    abort e.record.errors.full_messages.to_sentence
  end
end
