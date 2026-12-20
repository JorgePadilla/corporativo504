# Cuenta de prueba de una clínica dental en producción (docs/DECISIONES.md, "Cuentas demo en producción"):
# empresa "Clínica Dental (demo)" en plan Total, catálogo dental, compra, consumo y 6 facturas de muestra con el CAI
# DEMO-SIN-VALOR-FISCAL, y un solo admin. Pide la contraseña sin mostrarla y no manda correos:
#   bin/kamal app exec -i "bin/rails demo:clinica EMAIL=odontologo@miclinica.test NOMBRE='Odontólogo Demo'"
# Cuenta de prueba de una llantera: empresa "Llantera (demo)" con dos tiendas en plan Total (para los reportes por
# tienda), llantas con etiqueta QR, proveedores, compra, ventas, caja chica y conteo, con el mismo CAI de demostración:
#   bin/kamal app exec -i "bin/rails demo:llantera EMAIL=llantera@demo504.test NOMBRE='Llantera Demo'"
# Se pueden volver a correr (cambian la contraseña; no duplican nada). Para apagarlas: desactivar la empresa en la consola.
namespace :demo do
  desc "Crea (o actualiza) la clínica dental de prueba con un admin; pide la contraseña por la terminal"
  task clinica: :environment do
    email = ENV.fetch("EMAIL") { abort "Falta EMAIL=..." }
    nombre = ENV.fetch("NOMBRE", email.split("@").first)

    clave = ClavePorTerminal.pedir
    empresa = Demo::ClinicaDental.cuenta_de_prueba!(email: email, nombre: nombre, clave: clave)
    puts "Lista: #{empresa.razon_social} (plan Total) · admin #{email.strip.downcase} · https://#{ENV.fetch("APP_HOST", "app.corporativo504.com")}"
  rescue ClavePorTerminal::NoCoinciden, Demo::CuentaDePrueba::CorreoOcupado => e
    abort e.message
  rescue ActiveRecord::RecordInvalid => e
    abort e.record.errors.full_messages.to_sentence
  end

  desc "Crea (o actualiza) la llantera de prueba (dos tiendas) con un admin; pide la contraseña por la terminal"
  task llantera: :environment do
    email = ENV.fetch("EMAIL") { abort "Falta EMAIL=..." }
    nombre = ENV.fetch("NOMBRE", email.split("@").first)

    clave = ClavePorTerminal.pedir
    empresa = Demo::Llantera.cuenta_de_prueba!(email: email, nombre: nombre, clave: clave)
    puts "Lista: #{empresa.razon_social} (2 tiendas, plan Total) · admin #{email.strip.downcase} · https://#{ENV.fetch("APP_HOST", "app.corporativo504.com")}"
  rescue ClavePorTerminal::NoCoinciden, Demo::CuentaDePrueba::CorreoOcupado => e
    abort e.message
  rescue ActiveRecord::RecordInvalid => e
    abort e.record.errors.full_messages.to_sentence
  end
end
