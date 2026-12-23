# Ayudantes de prueba del módulo de contabilidad.
#
#   activar_contabilidad!(empresas(:principal), desde: Date.new(2026, 12, 1))
#   contabilizar!(empresas(:principal), [["110101", 10_000, 0], ["310101", 0, 10_000]])  # => Partida contabilizada
#   contador = crear_contador!(empresas(:principal))   # Usuario con membresía contador (clave SesionHelper::CLAVE)
#   barrer!(empresas(:principal))                       # Contabilidad::Barrido.run! (falla si dejó errores)
#   partida_de(factura, "emision")                      # la partida automática del documento
#   asientos(partida)                                   # => [["110101", 4_300, 0], ...] (código, debe, haber) ordenado
#   saldo_enlace(empresa, :inventario, tienda: t)       # debe − haber de la cuenta de enlace en las partidas contabilizadas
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

  def barrer!(empresa, permitir_errores: false)
    resultado = Contabilidad::Barrido.run!(empresa)
    unless permitir_errores
      errores = con_tenant(empresa) { ErrorContabilizacion.abiertos.pluck(:origen_type, :origen_id, :mensaje) }
      assert_empty errores, "el barrido dejó errores"
    end
    resultado
  end

  def partida_de(origen, evento)
    con_tenant(origen.empresa) { Partida.includes(lineas: :cuenta_contable).find_by!(origen: origen, evento: evento) }
  end

  def asientos(partida)
    con_tenant(partida.empresa) do
      partida.lineas.map { |l| [ l.cuenta_contable.codigo, l.debe_centavos, l.haber_centavos ] }.sort
    end
  end

  def saldo_enlace(empresa, clave, tienda: nil, sesion: nil)
    con_tenant(empresa) do
      lineas = PartidaLinea.joins(:partida).merge(Partida.contabilizadas)
                           .where(cuenta_contable_id: CuentaEnlace.where(clave: clave.to_s).select(:cuenta_contable_id))
      lineas = lineas.where(tienda_id: tienda.id) if tienda
      lineas = lineas.where(partidas: { sesion_caja_id: sesion.id }) if sesion
      lineas.sum(:debe_centavos) - lineas.sum(:haber_centavos)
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
