require "test_helper"

# Reportes::Administrativo con las ventas reales (Ventas::Cobrar, EmitirRecibo, FacturarRecibo, Facturacion::NotaCredito):
# ventas sin ISV, costo, utilidad, margen, descuentos y gastos de caja chica; lo que sale de un recibo cuenta una vez.
#
# Arroz: L 21.50 con ISV 15 % (base L 18.70), costo L 17.00. Frijol: L 28.00 exento, costo L 20.00.
class Reportes::AdministrativoTest < ActiveSupport::TestCase
  include ServiciosPruebasHelper

  RTN = "08019005123499"

  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta) # Caja 1, Tienda Centro, la cajera
    entrada!(productos(:arroz), 50_000)
    entrada!(productos(:frijol), 50_000)
  end

  def linea(producto, cantidad = 1_000, descuento = 0)
    { producto: productos(producto), cantidad_milesimas: cantidad, descuento_centavos: descuento }
  end

  def cobrar!(*lineas, usuario: usuarios(:cajero), **opciones)
    Ventas::Cobrar.new(sesion_caja: @sesion, usuario: usuario).cobrar!(lineas: lineas, forma: :efectivo, **opciones).factura
  end

  def reporte(categoria: nil, tiendas: [ tiendas(:centro), tiendas(:norte) ])
    con_tenant(@empresa) do
      Reportes::Administrativo.new(rango: Reportes::Periodo.mes(Reportes::Periodo.hoy), tiendas: Tienda.where(id: tiendas),
                                   categoria: categoria).tap do |r| # carga todo dentro del tenant
        %i[lineas resumen gastos_caja_chica gastos_por_categoria por_dia por_producto por_categoria por_vendedor bajo_costo
           descuentos].each { |metodo| r.public_send(metodo) }
      end
    end
  end

  def bases(*documentos)
    documentos.sum { |d| d.subtotal_exento_centavos + d.subtotal_exonerado_centavos + d.subtotal_g15_centavos + d.subtotal_g18_centavos }
  end

  test "factura: venta sin ISV, costo, utilidad y margen" do
    factura = cobrar!(linea(:arroz, 2_000), linea(:frijol, 1_000))
    r = reporte

    con_tenant(@empresa) do
      assert_equal bases(factura), r.resumen.venta
      assert_equal 3_739 + 2_800, r.resumen.venta # 2 × 18.70 (redondeo de invoicehn) + 28.00
      assert_equal 2 * 1_700 + 2_000, r.resumen.costo
      assert_equal r.resumen.venta - r.resumen.costo, r.resumen.utilidad
      assert_equal Rational(r.resumen.utilidad * 1_000, r.resumen.venta).round(half: :up), r.resumen.margen_decimas
      assert_equal 1, r.documentos
    end
  end

  test "todo cuadra: por día, por producto, por categoría y por vendedor suman lo mismo que el resumen" do
    cobrar!(linea(:arroz, 3_000), linea(:frijol, 1_500))
    cobrar!(linea(:arroz, 1_000, 100), usuario: usuarios(:admin))
    r = reporte

    %i[venta costo descuento].each do |campo|
      total = r.resumen.public_send(campo)
      assert_equal total, r.por_dia.sum(&campo), "por día / #{campo}"
      assert_equal total, r.por_producto.sum(&campo), "por producto / #{campo}"
      assert_equal total, r.por_categoria.sum(&campo), "por categoría / #{campo}"
      assert_equal total, r.por_vendedor.sum(&campo), "por vendedor / #{campo}"
    end
    assert_equal [ "Granos" ], r.por_categoria.map(&:nombre)
    assert_equal [ usuarios(:cajero).nombre, usuarios(:admin).nombre ].sort, r.por_vendedor.map(&:nombre).sort
  end

  test "un recibo cuenta al emitirse; la factura que sale de él no se cuenta otra vez" do
    recibo = Ventas::EmitirRecibo.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                                 .emitir!(lineas: [ linea(:arroz, 2_000) ], forma: :efectivo).recibo
    antes = reporte.resumen
    factura = Ventas::FacturarRecibo.new(recibo: recibo, sesion_caja: @sesion, usuario: usuarios(:cajero)).facturar!.factura
    despues = reporte

    con_tenant(@empresa) { assert_equal bases(recibo.reload), antes.venta }
    assert_equal antes, despues.resumen
    assert_equal [ "Recibo" ], despues.lineas.map(&:documento_tipo).uniq
    con_tenant(@empresa) { assert_equal bases(factura), despues.resumen.venta }
  end

  test "lo anulado no cuenta: factura y recibo anulados" do
    factura = cobrar!(linea(:arroz))
    recibo = Ventas::EmitirRecibo.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                                 .emitir!(lineas: [ linea(:frijol) ], forma: :efectivo).recibo
    con_tenant(@empresa) do
      factura.update!(estado: :anulada, anulada_at: Time.current, motivo_anulacion: "Prueba")
      recibo.update!(estado: :anulado, anulado_at: Time.current, motivo_anulacion: "Prueba")
    end

    assert_equal Reportes::Administrativo::Cifras.cero, reporte.resumen
  end

  test "la nota de crédito resta venta y costo, al vendedor de la factura" do
    factura = cobrar!(linea(:arroz, 3_000), cliente_documento: RTN, cliente_nombre: "Distribuidora, S.A.")
    clave = "#{productos(:arroz).id}-#{productos(:arroz).precio_centavos}"
    nota = Facturacion::NotaCredito.new(factura: factura, sesion_caja: @sesion, usuario: usuarios(:supervisor))
                                   .emitir!(cantidades: { clave => 1_000 }, motivo: "Devolución")
    r = reporte

    con_tenant(@empresa) { assert_equal bases(factura) - bases(nota), r.resumen.venta }
    assert_equal 2 * 1_700, r.resumen.costo
    assert_equal [ usuarios(:cajero).nombre ], r.por_vendedor.map(&:nombre)
    assert_equal 2_000, r.por_producto.sole.unidades_milesimas
  end

  test "descuentos sin ISV y los autorizados con PIN, con quién autorizó" do
    sin_tenant { @empresa.update!(descuento_libre_pct: 50) }
    usuarios(:supervisor).update!(pin: "4821", pin_confirmation: "4821")
    libre = cobrar!(linea(:arroz, 1_000, 50))                                                    # dentro del límite libre
    pin = cobrar!(linea(:arroz, 1_000, 1_150), autorizador: usuarios(:supervisor), pin: "4821") # pasa del límite
    d = reporte.descuentos

    # El descuento de la línea (con ISV) llevado a base: descuento × base de la línea / total de la línea.
    esperado = [ [ libre, 50 ], [ pin, 1_150 ] ].sum { |f, desc| Rational(desc * bases(f), f.total_centavos).round(half: :up) }
    assert_equal esperado, d.total
    assert_in_delta 1_043, d.total, 1 # ≈ (50 + 1_150) / 1.15
    assert_equal 2, d.documentos_con_descuento
    assert_equal 1, d.autorizados
    assert_equal [ usuarios(:supervisor).nombre ], d.por_autorizador.map { |a| a[:nombre] }
  end

  test "vendido bajo costo: aparece en la alerta con su pérdida" do
    sin_tenant { @empresa.update!(descuento_libre_pct: 50) }
    usuarios(:supervisor).update!(pin: "4821", pin_confirmation: "4821")
    cobrar!(linea(:arroz, 1_000, 1_000), autorizador: usuarios(:supervisor), pin: "4821") # L 11.50: base L 10.00 < costo L 17.00
    r = reporte

    linea_bajo = r.bajo_costo.sole
    assert_equal productos(:arroz).nombre, linea_bajo.descripcion
    assert_equal 1_700 - linea_bajo.venta, linea_bajo.perdida
    assert_equal usuarios(:supervisor).id, linea_bajo.autorizado_por_id
    assert_predicate r.resumen.utilidad, :negative?
  end

  test "gastos de caja chica: restan de la utilidad; reposiciones no" do
    caja = caja_chica!(tiendas(:centro))
    movimiento_chica!(caja, :gasto, 12_500, categoria: "limpieza")
    movimiento_chica!(caja, :reposicion, 50_000)
    cobrar!(linea(:frijol))
    r = reporte

    assert_equal 12_500, r.gastos_caja_chica
    assert_equal({ "limpieza" => 12_500 }, r.gastos_por_categoria)
    assert_equal r.resumen.utilidad - 12_500, r.utilidad_despues_de_gastos
    assert_equal 0, reporte(tiendas: [ tiendas(:norte) ]).gastos_caja_chica
  end

  test "filtro por categoría y por tienda" do
    con_tenant(@empresa) { productos(:frijol).update!(categoria: "Legumbres") }
    cobrar!(linea(:arroz), linea(:frijol))

    assert_equal [ "Granos" ], reporte(categoria: "Granos").por_categoria.map(&:nombre)
    assert_equal 2_000, reporte(categoria: "Legumbres").resumen.costo
    assert_empty reporte(tiendas: [ tiendas(:norte) ]).lineas
  end

  test "otra empresa no aparece" do
    Ventas::Cobrar.new(sesion_caja: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda))
                  .cobrar!(lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000, descuento_centavos: 0 } ], forma: :efectivo)

    assert_empty reporte.lineas
  end
end
