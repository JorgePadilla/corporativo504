require "test_helper"

class InflexionesTest < ActiveSupport::TestCase
  test "plurales del español del dominio" do
    {
      "sesion" => "sesiones", "serie" => "series", "rol" => "roles", "unidad" => "unidades",
      "proveedor" => "proveedores", "membresia" => "membresias", "existencia" => "existencias",
      "nota" => "notas", "venta" => "ventas", "factura" => "facturas", "caja" => "cajas",
      "sesion_caja" => "sesiones_caja", "movimiento_inventario" => "movimientos_inventario",
      "serie_documento" => "series_documento", "nota_credito" => "notas_credito",
      "conteo_inventario" => "conteos_inventario", "conteo_linea" => "conteo_lineas", "caja_chica" => "cajas_chicas",
      "movimiento_caja_chica" => "movimientos_caja_chica", "suscripcion" => "suscripciones",
      "pago_suscripcion" => "pagos_suscripcion", "pago_implementacion" => "pagos_implementacion",
      "implementacion" => "implementaciones", "acceso_soporte" => "accesos_soporte"
    }.each do |singular, plural|
      assert_equal plural, singular.pluralize, "pluralize(#{singular})"
      assert_equal singular, plural.singularize, "singularize(#{plural})"
    end
  end

  test "las palabras inglesas de Rails no cambian" do
    assert_equal "sessions", "session".pluralize
    assert_equal "users", "user".pluralize
    assert_equal "blobs", "blob".pluralize
  end

  test "cada modelo apunta a su tabla" do
    {
      Empresa => "empresas", Tienda => "tiendas", Usuario => "usuarios", Membresia => "membresias",
      SesionUsuario => "sesiones_usuario", Caja => "cajas", Bodega => "bodegas", Producto => "productos",
      Existencia => "existencias", MovimientoInventario => "movimientos_inventario", Cliente => "clientes",
      CaiRango => "cai_rangos", SerieDocumento => "series_documento", SesionCaja => "sesiones_caja",
      MovimientoCaja => "movimientos_caja", Factura => "facturas", FacturaItem => "factura_items", Pago => "pagos",
      CierreSesion => "v_cierre_sesion", VentaDiaria => "v_ventas_diarias", NotaCreditoDiaria => "v_notas_credito_diarias",
      Proveedor => "proveedores", ConteoInventario => "conteos_inventario", ConteoLinea => "conteo_lineas",
      CajaChica => "cajas_chicas", MovimientoCajaChica => "movimientos_caja_chica", Suscripcion => "suscripciones",
      PagoSuscripcion => "pagos_suscripcion", PagoImplementacion => "pagos_implementacion", AccesoSoporte => "accesos_soporte"
    }.each do |modelo, tabla|
      assert_equal tabla, modelo.table_name
      assert modelo.table_exists?, "No existe #{tabla}"
    end
  end

  test "las asociaciones con nombres compuestos resuelven su clase" do
    assert_equal SesionCaja, Caja.reflect_on_association(:sesiones_caja).klass
    assert_equal SerieDocumento, Caja.reflect_on_association(:series_documento).klass
    assert_equal MovimientoInventario, Producto.reflect_on_association(:movimientos_inventario).klass
    assert_equal MovimientoCaja, SesionCaja.reflect_on_association(:movimientos_caja).klass
    assert_equal FacturaItem, Factura.reflect_on_association(:items).klass
    assert_equal SesionUsuario, Usuario.reflect_on_association(:sesiones_usuario).klass
    assert_equal CaiRango, Caja.reflect_on_association(:cai_rangos).klass
  end
end
