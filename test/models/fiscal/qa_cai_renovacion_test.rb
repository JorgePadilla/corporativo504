require "test_helper"

# Renovación normal de CAI: el rango viejo (1..1000) vence con números sin usar (801..1000, que se avisan al SAR por
# el Art. 42) y el SAR otorga el siguiente rango (1001..2000). La caja debe poder seguir facturando desde 1001;
# hoy queda bloqueada para siempre: la serie sigue en 800, el mensaje pide "ajustar la numeración de la caja" y en la
# app no hay ninguna pantalla ni método que escriba series_documento.ultimo_numero (solo SerieDocumento.avanzar!).
class QaCaiRenovacionTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @caja = cajas(:caja_norte) # su CAI de facturas (caja_norte_vencido, 1..1000) venció ayer
    @sesion = con_tenant(@empresa) { SesionCaja.create!(caja: @caja, usuario: usuarios(:supervisor)) }
    # La caja facturó hasta la 800 con el CAI viejo.
    crear_documento!(sesion: @sesion, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ],
                     numero: "001-001-01-00000800", creada_at: 2.days.ago)
    con_tenant(@empresa) do
      SerieDocumento.create!(caja: @caja, tipo_documento: :factura, ultimo_numero: 800)
      # El administrador registra el CAI nuevo por la pantalla de administración (mismo camino que Admin::CaiRangos).
      @nuevo = CaiRango.new(empresa: @empresa, caja: @caja, cai: "9C072C-8BAF47-5C3D9E-6A1B8C-7D4E0F-3A",
                            tipo_documento: "factura", rango_inicial: 1_001, rango_final: 2_000,
                            fecha_limite: Date.current + 300)
      assert @nuevo.registrar_con_serie, @nuevo.errors.full_messages.to_sentence
    end
  end

  test "con el CAI nuevo registrado, la caja sigue facturando desde el inicio del rango nuevo" do
    # Lo que el aviso del Art. 42 informa como no usado (esto ya funciona).
    filas = con_tenant(@empresa) { Reportes::Sar::DocumentosNoUsados.new(tiendas: Tienda.all).filas }
    assert_equal [ "001-001-01-00000801 al 001-001-01-00001000" ], filas.map(&:rango_sin_usar)

    factura = Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:supervisor))
                                  .emitir!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
    assert_equal "001-001-01-00001001", factura.numero

    # Después del salto, el aviso del Art. 42 sigue informando 801..1000 como no usados.
    filas = con_tenant(@empresa) { Reportes::Sar::DocumentosNoUsados.new(tiendas: Tienda.all).filas }
    assert_equal [ "001-001-01-00000801 al 001-001-01-00001000" ], filas.map(&:rango_sin_usar)
    assert_equal 1_001, con_tenant(@empresa) { SerieDocumento.ultimo_numero(@caja, :factura) }
    siguiente = Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:supervisor))
                                    .emitir!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
    assert_equal "001-001-01-00001002", siguiente.numero
  end

  test "la pantalla de venta no bloquea la caja con el CAI renovado" do
    estado = con_tenant(@empresa) { Pos::EstadoCai.new(@caja) }
    assert_not estado.bloqueado?, estado.mensaje.to_s
    assert_equal "001-001-01-00001001", estado.siguiente
  end

  test "si la emisión falla, el salto se deshace con el savepoint" do
    # L 10,750 a consumidor final sin identidad: invoicehn la rechaza dentro de allocate (después del salto).
    error = assert_raises(Facturacion::Error) do
      Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:supervisor))
                          .emitir!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 500_000 } ])
    end
    assert_match "identidad", error.message
    assert_equal 800, con_tenant(@empresa) { SerieDocumento.ultimo_numero(@caja, :factura) }
  end

  test "la salud del CAI no dice agotado cuando hay un CAI vigente intacto" do
    salud = Facturacion::SaludCai.new(caja: @caja)
    refute_equal :agotado, salud.estado, "el rango 1001..2000 está intacto; #{salud.mensaje}"
    assert_equal :vigente, salud.estado
    assert_equal 1_001, salud.siguiente_numero
    assert_equal 1_000, salud.disponibles
  end
end
