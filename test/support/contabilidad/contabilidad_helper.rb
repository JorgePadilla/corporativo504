# Ayudantes de prueba del módulo de contabilidad.
#
#   activar_contabilidad!(empresas(:principal), desde: Date.new(2026, 12, 1))
#   contabilizar!(empresas(:principal), [["110101", 10_000, 0], ["310101", 0, 10_000]])  # => Partida contabilizada
#   contador = crear_contador!(empresas(:principal))   # Usuario con membresía contador (clave SesionHelper::CLAVE)
module ContabilidadHelper
  # Como la consola plataforma: fecha de inicio + catálogo, cuentas de enlace, categorías y meses.
  def activar_contabilidad!(empresa, desde: Reportes::Periodo.hoy.beginning_of_month)
    empresa.update!(contabilidad_desde: desde, contabilidad_pausada_at: nil)
    Contabilidad::Activacion.new(empresa).ejecutar!
    empresa
  end

  # Partida contabilizada con Contabilidad::Asiento dentro del tenant de la empresa.
  #   contabilizar!(empresas(:principal), [["110101", 10_000, 0], ["310101", 0, 10_000]], fecha: hoy)
  def contabilizar!(empresa, lineas, fecha: Reportes::Periodo.hoy, concepto: "Prueba", tipo: "manual", **opciones)
    ActsAsTenant.with_tenant(empresa) do
      Contabilidad::Asiento.contabilizar!(fecha:, concepto:, tipo:, **opciones,
                                          lineas: lineas.map { |cuenta, debe, haber| { cuenta:, debe:, haber: } })
    end
  end

  def crear_contador!(empresa, email: "contador-#{SecureRandom.hex(4)}@#{empresa.id}.test")
    usuario = Usuario.create!(nombre: "Carmen Contadora", email: email, password: SesionHelper::CLAVE,
                              clave_creada_at: 1.week.ago)
    Membresia.create!(usuario: usuario, empresa: empresa, rol: "contador")
    usuario
  end
end

ActiveSupport.on_load(:active_support_test_case) { include ContabilidadHelper }
