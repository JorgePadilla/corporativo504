require "test_helper"

# Criterio "Nota de crédito: Devolución parcial de una factura con RTN → Usa la serie 06, referencia la factura,
# devuelve el stock y resta en el cierre y los reportes". De punta a punta por la pantalla de fiscal: la venta (como
# la cobra pos: emisión, pago en efectivo y kardex venta), luego la devolución parcial con nota de crédito.
class FiscalNotaDeCreditoTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta) # fondo L 500.00
    @cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
    @factura = vender!(cliente: @cliente)
  end

  # Lo que hace pos al cobrar (Ventas::Cobrar): emisión, pago y kardex en una transacción.
  def vender!(cliente:)
    lineas = [ { producto: productos(:arroz), cantidad_milesimas: 4_000 },     # 4 × L 21.50 = L 86.00 (15 %)
               { producto: productos(:cerveza), cantidad_milesimas: 2_000 },   # 2 × L 30.00 = L 60.00 (18 %)
               { producto: productos(:frijol), cantidad_milesimas: 3_000 } ]   # 3 lb × L 28.00 = L 84.00 (exento)
    con_tenant(@empresa) do
      Factura.transaction do
        factura = Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                                      .emitir!(tipo: :factura, lineas: lineas, cliente: cliente)
        factura.pagos.create!(forma: :efectivo, monto_centavos: factura.total_centavos,
                              efectivo_recibido_centavos: 30_000, vuelto_centavos: 30_000 - factura.total_centavos)
        lineas.each do |linea|
          Inventario::Kardex.registrar!(bodega: bodegas(:centro), producto: linea[:producto], tipo: :venta,
                                        cantidad_milesimas: -linea[:cantidad_milesimas], referencia: factura.numero,
                                        usuario: usuarios(:cajero))
        end
        factura
      end
    end
  end

  def stock(producto) = con_tenant(@empresa) { Existencia.find_by(bodega: bodegas(:centro), producto: producto).cantidad_milesimas }
  def cierre = con_tenant(@empresa) { CierreSesion.find_by!(sesion_id: @sesion.id) }
  def clave(producto) = "#{producto.id}-#{producto.precio_centavos}"

  test "devolución parcial de una factura con RTN: serie 06, referencia, stock y resta en el cierre y los reportes" do
    assert_equal 23_000, @factura.total_centavos
    assert_equal 50_000 + 23_000, cierre.efectivo_esperado_calculado_centavos
    ventas_antes = con_tenant(@empresa) { VentaDiaria.where(tienda_id: tiendas(:centro).id).sum(:total) }

    iniciar_sesion(usuarios(:supervisor))
    get fiscal_notas_credito_path
    assert_response :success
    assert_select "#facturas-para-nota a[href=?]", fiscal_nueva_nota_credito_path(@factura)

    get fiscal_nueva_nota_credito_path(@factura)
    assert_response :success
    assert_select "#lineas-devolucion input[name=?]", "cantidades[#{clave(productos(:arroz))}]"

    # Devuelve 1 arroz y 1.5 lb de frijol (de 4 y 3): parcial.
    post fiscal_crear_nota_credito_path(@factura), params: {
      cantidades: { clave(productos(:arroz)) => "1", clave(productos(:cerveza)) => "", clave(productos(:frijol)) => "1.5" },
      motivo: "Bolsa rota y frijol húmedo", forma_pago: "efectivo", sesion_caja_id: @sesion.id
    }
    nota = con_tenant(@empresa) { Factura.nota_credito.sole }
    assert_redirected_to fiscal_factura_path(nota)
    follow_redirect!
    assert_select "#referencia-nota", text: /#{@factura.numero}/

    con_tenant(@empresa) do
      # Serie 06 con su CAI, referencia la factura (y lo dice el documento de invoicehn).
      assert_equal "000-001-06-00000001", nota.numero
      assert_equal cai_rangos(:caja1_nota_credito), nota.cai_rango
      assert_equal 1, SerieDocumento.ultimo_numero(cajas(:caja1), :nota_credito)
      assert_equal 1, SerieDocumento.ultimo_numero(cajas(:caja1), :factura), "la serie 01 no se mueve"
      assert_equal @factura, nota.factura_referencia
      documento = nota.documento_fiscal
      assert_equal @factura.numero, documento.reference.correlative.to_s
      assert_equal cai_rangos(:caja1_factura).cai, documento.reference.cai
      assert_equal "Bolsa rota y frijol húmedo", documento.motivo
      assert_equal "05019005123499", documento.customer.rtn.to_s
      documento.validate!
      # Parcial: L 21.50 + 1.5 × L 28.00 = L 63.50, positiva como la factura.
      assert_equal 6_350, nota.total_centavos
      assert_equal [ [ productos(:arroz).id, 1_000 ], [ productos(:frijol).id, 1_500 ] ],
                   nota.items.order(:id).pluck(:producto_id, :cantidad_milesimas)
      assert_equal [ [ "efectivo", 6_350 ] ], nota.pagos.pluck(:forma, :monto_centavos)
    end

    # Devuelve el stock (kardex devolucion en la bodega de la caja).
    assert_equal -3_000, stock(productos(:arroz))
    assert_equal -2_000, stock(productos(:cerveza))
    assert_equal -1_500, stock(productos(:frijol))
    assert_equal %w[devolucion devolucion],
                 con_tenant(@empresa) { MovimientoInventario.where(referencia: nota.numero).pluck(:tipo) }

    # Resta en el cierre: lo devuelto en efectivo sale del efectivo esperado del turno.
    assert_equal 6_350, cierre.devoluciones_efectivo
    assert_equal 50_000 + 23_000 - 6_350, cierre.efectivo_esperado_calculado_centavos
    assert_equal 23_000, cierre.efectivo, "las ventas en efectivo del turno no cambian"

    # Resta en los reportes: la vista de notas de crédito del día (que los reportes restan de las ventas).
    con_tenant(@empresa) do
      notas = NotaCreditoDiaria.where(tienda_id: tiendas(:centro).id).to_a
      assert_equal [ 1 ], notas.map(&:num_notas)
      assert_equal [ 6_350 ], notas.map(&:total)
      assert_equal ventas_antes, VentaDiaria.where(tienda_id: tiendas(:centro).id).sum(:total)
      assert_equal 23_000 - 6_350, VentaDiaria.where(tienda_id: tiendas(:centro).id).sum(:total) - notas.sum(&:total)
    end

    # Lo ya devuelto se descuenta: la segunda nota no puede pasar de lo que queda.
    get fiscal_nueva_nota_credito_path(@factura)
    assert_select "#lineas-devolucion input[name=?][placeholder=?]", "cantidades[#{clave(productos(:arroz))}]", "hasta 3"
    post fiscal_crear_nota_credito_path(@factura), params: {
      cantidades: { clave(productos(:arroz)) => "3.001" }, motivo: "Otra", forma_pago: "efectivo", sesion_caja_id: @sesion.id
    }
    assert_response :unprocessable_entity
    assert_select "#alert", text: /se pueden devolver hasta 3/
  end

  test "a consumidor final sin RTN: bloqueada con aviso" do
    sin_rtn = vender!(cliente: nil)
    iniciar_sesion(usuarios(:supervisor))

    get fiscal_notas_credito_path(q: sin_rtn.numero)
    assert_select "#facturas-para-nota", text: /Sin RTN: bloqueada/
    assert_select "#facturas-para-nota a[href=?]", fiscal_nueva_nota_credito_path(sin_rtn), count: 0

    get fiscal_nueva_nota_credito_path(sin_rtn)
    assert_response :success
    assert_select "#nota-bloqueada", text: /consumidor final sin RTN/
    assert_select "#form-nota-credito", count: 0

    post fiscal_crear_nota_credito_path(sin_rtn), params: {
      cantidades: { clave(productos(:arroz)) => "1" }, motivo: "x", forma_pago: "efectivo", sesion_caja_id: @sesion.id
    }
    assert_response :unprocessable_entity
    assert_equal 0, con_tenant(@empresa) { Factura.nota_credito.count }
  end

  test "cantidad mal escrita: aviso sin emitir" do
    iniciar_sesion(usuarios(:supervisor))
    post fiscal_crear_nota_credito_path(@factura), params: {
      cantidades: { clave(productos(:arroz)) => "1,5" }, motivo: "x", forma_pago: "efectivo", sesion_caja_id: @sesion.id
    }
    assert_response :unprocessable_entity
    assert_select "#alert", text: /Cantidad a devolver/
    assert_equal 0, con_tenant(@empresa) { Factura.nota_credito.count }
  end

  test "sin caja abierta en la tienda no se emite" do
    con_tenant(@empresa) { @sesion.update_columns(cerrada_at: Time.current) }
    iniciar_sesion(usuarios(:supervisor))
    get fiscal_nueva_nota_credito_path(@factura)
    assert_response :success
    assert_select "h2", text: "No hay una caja abierta"
    post fiscal_crear_nota_credito_path(@factura), params: {
      cantidades: { clave(productos(:arroz)) => "1" }, motivo: "x", forma_pago: "efectivo", sesion_caja_id: @sesion.id
    }
    assert_response :unprocessable_entity
  end

  test "cajero y bodeguero: acceso denegado" do
    %i[cajero bodeguero].each do |rol|
      iniciar_sesion(usuarios(rol))
      get fiscal_notas_credito_path
      assert_response :forbidden, rol
      get fiscal_nueva_nota_credito_path(@factura)
      assert_response :forbidden, rol
      post fiscal_crear_nota_credito_path(@factura), params: {
        cantidades: { clave(productos(:arroz)) => "1" }, motivo: "x", forma_pago: "efectivo", sesion_caja_id: @sesion.id
      }
      assert_response :forbidden, rol
      cerrar_sesion
    end
    assert_equal 0, con_tenant(@empresa) { Factura.nota_credito.count }
  end

  test "aislamiento: la búsqueda no ve facturas ni clientes de la otra empresa" do
    ajeno = con_tenant(empresas(:secundaria)) { Cliente.create!(nombre: "Constructora Guamilito", rtn: "05019005123488") }
    ajena = Facturacion::Emision.new(sesion_caja: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda))
                                .emitir!(tipo: :factura, cliente: ajeno, lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ])
    iniciar_sesion(usuarios(:admin))
    get fiscal_notas_credito_path
    assert_respuesta_aislada(ajeno.nombre, ajeno.rtn)
    get fiscal_notas_credito_path(q: "Guamilito")
    assert_respuesta_aislada(ajeno.nombre, ajeno.rtn)
    get fiscal_nueva_nota_credito_path(ajena)
    assert_response :not_found
    # La caja de otra empresa no se puede escoger para emitir.
    post fiscal_crear_nota_credito_path(@factura), params: {
      cantidades: { clave(productos(:arroz)) => "1" }, motivo: "x", forma_pago: "efectivo",
      sesion_caja_id: sesiones_caja(:segunda_abierta).id
    }
    assert_response :unprocessable_entity
    assert_equal 0, sin_tenant { Factura.nota_credito.count }
  end
end
