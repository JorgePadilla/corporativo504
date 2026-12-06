require "test_helper"

# Criterio "Rendimiento: Cobro en caja con 5,000 productos cargados → Responde en menos de 300 ms".
# Solo con bin/qa --final (los tiempos de CI no son confiables: ahí se salta con QA_SIN_RENDIMIENTO=1).
# Mide el request completo de COBRAR (factura con invoicehn, pago y kardex) y la búsqueda por código del escáner,
# con 5,000 productos en la empresa (los mismos que carga db/seeds/rendimiento.rb, creados aquí con insert_all).
class PosRendimientoCobroTest < ActionDispatch::IntegrationTest
  PRODUCTOS = 5_000
  LIMITE_MS = 300
  COBROS = 10

  setup do
    solo_qa_final! :rendimiento

    @empresa = empresas(:principal)
    @caja = cajas(:caja1)
    tipos = %w[g15 g15 g15 exento g18]
    ahora = Time.current
    filas = Array.new(PRODUCTOS) do |i|
      { empresa_id: @empresa.id, codigo: format("REND-%05d", i + 1), nombre: "Producto de prueba #{i + 1}",
        categoria: "Rendimiento #{i % 20}", unidad: (i % 7).zero? ? "LB" : "UND", precio_centavos: 500 + (i * 37 % 20_000),
        costo_centavos: 300 + (i * 23 % 15_000), tipo_isv: tipos[i % tipos.size], created_at: ahora, updated_at: ahora }
    end
    con_tenant(@empresa) do
      filas.each_slice(1_000) { |lote| Producto.insert_all(lote) }
      assert_operator Producto.count, :>=, PRODUCTOS
      @ids = Producto.where("codigo LIKE 'REND-%'").order(:id).pluck(:id, :unidad)
    end
  end

  def milisegundos
    inicio = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - inicio) * 1000).round(1)
  end

  def carrito(semilla)
    @ids.values_at(*Array.new(5) { |i| (semilla * 997 + i * 613) % @ids.size }).map do |id, unidad|
      { producto_id: id, cantidad: unidad == "LB" ? "1.5" : "2", descuento: "" }
    end
  end

  def cobrar!(semilla, serie)
    post pos_cobros_path(@caja), params: { lineas: carrito(semilla), forma: "efectivo", efectivo_recibido: "",
                                           serie_vista: serie.to_s }
    assert_response :see_other
  end

  test "cobro en caja con 5,000 productos cargados responde en menos de 300 ms" do
    iniciar_sesion(usuarios(:cajero))
    get pos_venta_path(@caja) # calienta vistas y consultas
    assert_response :success
    assert_select "#pos-tarjetas button", count: Pos::BaseController::PRODUCTOS_POR_PAGINA # nunca el catálogo completo
    cobrar!(0, 0)

    tiempos = (1..COBROS).map { |i| milisegundos { cobrar!(i, i) } }
    assert_equal COBROS + 1, sin_tenant { Factura.count }
    peor = tiempos.max
    mediana = tiempos.sort[COBROS / 2]
    puts "\n  Cobro con #{PRODUCTOS} productos: mediana #{mediana} ms, peor #{peor} ms (#{tiempos.join(", ")})"
    assert_operator peor, :<, LIMITE_MS, "el cobro más lento tardó #{peor} ms"

    escaneo = milisegundos { get pos_productos_path(@caja, q: "REND-04321") }
    assert_select "#pos-tarjetas button[data-exacto]", count: 1
    busqueda = milisegundos { get pos_productos_path(@caja, q: "prueba 49") }
    puts "  Escaneo por código: #{escaneo} ms · búsqueda por nombre: #{busqueda} ms"
    assert_operator escaneo, :<, LIMITE_MS
    assert_operator busqueda, :<, LIMITE_MS

    pantalla = milisegundos { get pos_venta_path(@caja) }
    puts "  Pantalla de venta: #{pantalla} ms"
    assert_operator pantalla, :<, LIMITE_MS
  end
end
