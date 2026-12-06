require "test_helper"

# Quién emite (respaldo de FacturaPolicy para quien llama a la emisión directamente): usuario activo con
# membresía activa en la empresa de la sesión, con permiso de vender (de emitir notas en una nota), y en su
# propia sesión de caja salvo admin y supervisor (operar_cajas_tienda).
class FiscalEmisionUsuarioTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
  end

  def arroz = { producto: productos(:arroz), cantidad_milesimas: 1_000 }

  def emision(usuario, sesion = sesiones_caja(:abierta)) = Facturacion::Emision.new(sesion_caja: sesion, usuario: usuario)

  def facturas = sin_tenant { Factura.count }

  test "rechaza a un usuario sin membresía en la empresa de la sesión" do
    error = assert_raises(Facturacion::Error) { emision(usuarios(:cajero_segunda)).emitir!(lineas: [ arroz ]) }
    assert_match "no tiene permiso para emitir la factura", error.message
    assert_equal 0, facturas
  end

  test "rechaza a un usuario cuyo rol no puede vender" do
    assert_raises(Facturacion::Error) { emision(usuarios(:bodeguero)).emitir!(lineas: [ arroz ]) }
    assert_equal 0, facturas
  end

  test "rechaza una membresía inactiva o un usuario desactivado" do
    assert_raises(Facturacion::Error) { emision(usuarios(:membresia_inactiva)).emitir!(lineas: [ arroz ]) }
    con_tenant(@empresa) { usuarios(:cajero).update_columns(activo: false) }
    assert_raises(Facturacion::Error) { emision(usuarios(:cajero)).emitir!(lineas: [ arroz ]) }
    assert_equal 0, facturas
  end

  test "un cajero no factura en la sesión abierta de otro usuario" do
    sesion_admin = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja2), usuario: usuarios(:admin)) }
    error = assert_raises(Facturacion::Error) { emision(usuarios(:cajero), sesion_admin).emitir!(lineas: [ arroz ]) }
    assert_equal "La sesión abierta de Caja 2 es de otro usuario: abra su propia caja para facturar.", error.message
    assert_equal 0, facturas
  end

  test "admin y supervisor sí operan la caja de otro usuario de su tienda" do
    %i[admin supervisor].each { |u| assert_predicate emision(usuarios(u)).emitir!(lineas: [ arroz ]), :persisted? }
  end

  test "el cajero no emite notas de crédito" do
    cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Cliente RTN", rtn: "08019000000003") }
    factura = emision(usuarios(:cajero)).emitir!(cliente: cliente, lineas: [ arroz ])
    error = assert_raises(Facturacion::Error) do
      emision(usuarios(:cajero)).emitir!(tipo: :nota_credito, cliente: cliente, referencia: factura, motivo: "Devolución",
                                         lineas: [ arroz ])
    end
    assert_match "no tiene permiso para emitir la nota de crédito", error.message
  end
end
