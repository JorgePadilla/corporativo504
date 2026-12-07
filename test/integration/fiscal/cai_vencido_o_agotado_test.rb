require "test_helper"

# Criterio "CAI: Rango vencido o agotado → El sistema bloquea la venta y muestra el aviso".
# La emisión (lo que pos llama al cobrar) se niega con Facturacion::Error y un aviso para el usuario;
# no queda factura ni se consume número. La pantalla de pos muestra ese mensaje tal cual.
class FiscalCaiVencidoOAgotadoTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
  end

  def sesion!(caja)
    con_tenant(@empresa) { SesionCaja.create!(caja: caja, usuario: usuarios(:supervisor), fondo_inicial_centavos: 0) }
  end

  def emitir!(sesion, tipo: :factura)
    Facturacion::Emision.new(sesion_caja: sesion, usuario: usuarios(:supervisor))
                        .emitir!(tipo: tipo, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
  end

  def ultimo(caja, tipo = :factura) = con_tenant(@empresa) { SerieDocumento.ultimo_numero(caja, tipo) }

  test "rango vencido: bloquea la venta con el aviso y no consume número" do
    sesion = sesion!(cajas(:caja_norte)) # su único CAI venció ayer

    error = assert_no_difference(-> { sin_tenant { Factura.count } }) do
      assert_raises(Facturacion::Error) { emitir!(sesion) }
    end
    assert_equal "No se puede emitir la factura en Caja Norte (001-001-01): su CAI venció el " \
                 "#{(Date.current - 1).strftime("%d/%m/%Y")}. El administrador debe registrar el nuevo CAI que otorgue el SAR.",
                 error.message
    assert_equal 0, ultimo(cajas(:caja_norte))
  end

  test "el último día de la fecha límite todavía se factura" do
    con_tenant(@empresa) { cai_rangos(:caja_norte_vencido).update!(fecha_limite: Date.current) }
    assert_equal "001-001-01-00000001", emitir!(sesion!(cajas(:caja_norte))).numero
  end

  test "rango agotado: factura el último número del rango y bloquea el siguiente" do
    sesion = sesion!(cajas(:caja2)) # CAI 1..300
    con_tenant(@empresa) { SerieDocumento.create!(caja: cajas(:caja2), tipo_documento: :factura, ultimo_numero: 299) }

    assert_equal "000-002-01-00000300", emitir!(sesion).numero

    error = assert_raises(Facturacion::Error) { emitir!(sesion) }
    assert_match "Caja 2 (000-002-01): el rango de su CAI se agotó", error.message
    assert_match "registrar el nuevo CAI", error.message
    assert_equal 300, ultimo(cajas(:caja2)), "el número que falló no se consume"
    assert_equal 1, sin_tenant { Factura.count }

    # Con el CAI nuevo que continúa la numeración, la caja sigue sin huecos.
    con_tenant(@empresa) do
      CaiRango.create!(caja: cajas(:caja2), cai: "8BF61B-7A9E36-4B2C8D-5F0A7B-6C3D9E-2F", tipo_documento: "01",
                       rango_inicial: 301, rango_final: 600, fecha_limite: Date.current + 300)
    end
    assert_equal "000-002-01-00000301", emitir!(sesion).numero
  end

  test "rango dado de baja: también bloquea" do
    con_tenant(@empresa) { cai_rangos(:caja1_factura).update!(activo: false) }
    error = assert_raises(Facturacion::Error) { emitir!(sesiones_caja(:abierta)) }
    assert_match "no tiene un CAI registrado", error.message
    assert_equal 0, ultimo(cajas(:caja1))
  end

  test "sin CAI para notas de crédito no se emite la nota" do
    sesion = sesion!(cajas(:caja2))
    cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Cliente RTN", rtn: "08019000000003") }
    factura = Facturacion::Emision.new(sesion_caja: sesion, usuario: usuarios(:supervisor))
                                  .emitir!(tipo: :factura, cliente: cliente,
                                           lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])

    error = assert_raises(Facturacion::Error) do
      Facturacion::Emision.new(sesion_caja: sesion, usuario: usuarios(:supervisor))
                          .emitir!(tipo: :nota_credito, cliente: cliente, referencia: factura, motivo: "Devolución",
                                   lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
    end
    assert_equal "No se puede emitir la nota de crédito en Caja 2 (000-002-06): no tiene un CAI registrado. " \
                 "El administrador debe registrar el nuevo CAI que otorgue el SAR.", error.message
  end
end
