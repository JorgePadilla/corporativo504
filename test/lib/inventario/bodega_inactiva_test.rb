require "test_helper"

# El kardex rechaza una bodega inactiva (Inventario::Kardex::BodegaInactiva). Cada flujo que lo llama muestra
# un mensaje al usuario (no un 500) y no deja nada a medias: ni factura, ni pago, ni kardex, ni número consumido.
class Inventario::BodegaInactivaTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta) # Caja 1 → bodega centro
    @bodega = bodegas(:centro)
  end

  def desactivar_bodega! = con_tenant(@empresa) { @bodega.update_columns(activa: false) }

  def conteos
    sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count, SerieDocumento.sum(:ultimo_numero) ] }
  end

  def emitir!(cliente: nil)
    Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                        .emitir!(tipo: :factura, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2_000 } ], cliente: cliente)
  end

  test "pos: la caja con bodega inactiva no cobra (Ventas::Error antes de emitir)" do
    desactivar_bodega!
    antes = conteos

    error = assert_raises(Ventas::Error) do
      Ventas::Cobrar.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                    .cobrar!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ], forma: :efectivo)
    end
    assert_match "La bodega #{@bodega.nombre} de Caja 1 está inactiva", error.message
    assert_equal antes, conteos
  end

  test "fiscal: anular con la bodega de la caja inactiva da Facturacion::Error y la factura sigue emitida" do
    factura = emitir!
    desactivar_bodega!
    antes = conteos

    error = assert_raises(Facturacion::Error) do
      Facturacion::Anulacion.new(factura: factura, usuario: usuarios(:supervisor)).anular!(motivo: "Error")
    end
    assert_match "No se pudo anular la factura #{factura.numero}: La bodega #{@bodega.nombre} está inactiva", error.message
    assert_predicate factura.reload, :emitida?
    assert_equal antes, conteos
  end

  test "fiscal: la nota de crédito con la bodega de la caja inactiva da Facturacion::Error y no queda nota" do
    cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
    factura = emitir!(cliente: cliente)
    desactivar_bodega!
    antes = conteos

    nota = Facturacion::NotaCredito.new(factura: factura, sesion_caja: @sesion, usuario: usuarios(:supervisor))
    clave = nota.lineas.first.clave
    error = assert_raises(Facturacion::Error) { nota.emitir!(cantidades: { clave => 1_000 }, motivo: "Dañado") }
    assert_match "No se pudo emitir la nota de crédito: La bodega #{@bodega.nombre} está inactiva", error.message
    assert_equal antes, conteos
  end

  test "inventario: el formulario muestra el error en lugar de lanzar" do
    con_tenant(@empresa) do
      todas = Bodega.all
      todas.define_singleton_method(:activas) { Bodega.all } # como si la lista la hubiera dejado pasar
      compra = Inventario::Compra.new(bodegas: todas, usuario: usuarios(:bodeguero), bodega_id: @bodega.id,
                                      producto_id: productos(:arroz).id, cantidad: "2", costo: "17.50", proveedor: "X")
      @bodega.update_columns(activa: false)

      refute compra.guardar
      assert_includes compra.errors[:base].join, "La bodega #{@bodega.nombre} está inactiva"
    end
  end
end
