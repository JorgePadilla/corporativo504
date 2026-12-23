# Ayudantes de prueba del módulo de contabilidad.
#
#   activar_contabilidad!(empresas(:principal), desde: Date.new(2026, 12, 1))
#   contador = crear_contador!(empresas(:principal))   # Usuario con membresía contador (clave SesionHelper::CLAVE)
module ContabilidadHelper
  def activar_contabilidad!(empresa, desde: Reportes::Periodo.hoy.beginning_of_month)
    empresa.update!(contabilidad_desde: desde, contabilidad_pausada_at: nil)
    empresa
  end

  def crear_contador!(empresa, email: "contador-#{SecureRandom.hex(4)}@#{empresa.id}.test")
    usuario = Usuario.create!(nombre: "Carmen Contadora", email: email, password: SesionHelper::CLAVE,
                              clave_creada_at: 1.week.ago)
    Membresia.create!(usuario: usuario, empresa: empresa, rol: "contador")
    usuario
  end
end

ActiveSupport.on_load(:active_support_test_case) { include ContabilidadHelper }
