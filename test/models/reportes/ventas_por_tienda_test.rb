require "test_helper"

# Ventas por tienda del cierre (frente reporte-tiendas): neto por tienda y día con dos tiendas de la misma empresa.
# La suma de las tiendas es el total consolidado del cierre; la otra empresa nunca suma.
class Reportes::VentasPorTiendaTest < ActiveSupport::TestCase
  FECHA = Date.new(2026, 12, 5) # sábado; semana lunes 30 nov a domingo 6 dic

  setup do
    @centro = tiendas(:centro)
    @norte = tiendas(:norte)
    centro = sesiones_caja(:abierta)
    norte = con_tenant(empresas(:principal)) do
      SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:admin), fondo_inicial_centavos: 0)
    end

    # Tienda Centro: sábado L 43.00 − nota de crédito L 21.50; viernes L 42.00.
    factura = documento!(centro, Time.utc(2026, 12, 5, 15), productos(:arroz), 2000)
    crear_documento!(sesion: centro, tipo: :nota_credito, referencia: factura,
                     lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ],
                     pagos: [ { forma: :efectivo, monto_centavos: :total } ], creada_at: Time.utc(2026, 12, 5, 20))
    documento!(centro, Time.utc(2026, 12, 5, 5, 59), productos(:frijol), 1500) # viernes 4, 23:59 en Honduras
    documento!(centro, Time.utc(2026, 12, 5, 16), productos(:cerveza), 3000, estado: :anulada) # no suma
    documento!(centro, Time.utc(2026, 11, 30, 5), productos(:arroz), 3000) # domingo 29: semana anterior

    # Tienda Norte: sábado L 300.00; lunes 30 de noviembre L 30.00.
    documento!(norte, Time.utc(2026, 12, 5, 18), productos(:cerveza), 10_000)
    documento!(norte, Time.utc(2026, 11, 30, 6), productos(:cerveza), 1000)

    # Otra empresa, el mismo sábado.
    documento!(sesiones_caja(:segunda_abierta), Time.utc(2026, 12, 5, 18), productos(:clavos), 1000)
  end

  test "neto por tienda y día, totales por tienda y por día" do
    con_tenant(empresas(:principal)) do
      vt = cierre(Tienda.where(id: [ @centro.id, @norte.id ])).ventas_por_tienda

      assert_equal [ @centro, @norte ], vt.tiendas
      assert_equal 7, vt.fechas.count
      assert_equal 2_150, vt.neto(@centro, FECHA)
      assert_equal 4_200, vt.neto(@centro, FECHA - 1)
      assert_equal 30_000, vt.neto(@norte, FECHA)
      assert_equal 3_000, vt.neto(@norte, Date.new(2026, 11, 30))
      assert_equal 0, vt.neto(@centro, Date.new(2026, 11, 30))
      assert_equal 0, vt.neto(@norte, FECHA + 1)

      assert_equal 32_150, vt.total_dia(FECHA)
      assert_equal 6_350, vt.total_tienda(@centro)
      assert_equal 33_000, vt.total_tienda(@norte)
      assert_equal 39_350, vt.total
    end
  end

  test "la suma de las tiendas es el total consolidado del cierre, día por día" do
    con_tenant(empresas(:principal)) do
      %w[dia semana mes].each do |periodo|
        c = cierre(Tienda.where(id: [ @centro.id, @norte.id ]), periodo: periodo)
        vt = c.ventas_por_tienda

        assert_equal c.neto.total, vt.total, "total consolidado (#{periodo})"
        assert_equal c.neto.total, vt.tiendas.sum { |t| vt.total_tienda(t) }, "suma de tiendas (#{periodo})"
        c.dias.each { |dia| assert_equal dia.neto.total, vt.total_dia(dia.fecha), "#{periodo} #{dia.fecha}" }
      end
    end
  end

  test "con una sola tienda la tabla no se pinta y cuenta solo esa tienda" do
    con_tenant(empresas(:principal)) do
      c = cierre(Tienda.where(id: @norte.id))

      refute c.varias_tiendas?
      assert_equal 33_000, c.ventas_por_tienda.total
      assert_equal 33_000, c.neto.total
      assert cierre(Tienda.where(id: [ @centro.id, @norte.id ])).varias_tiendas?
    end
  end

  test "una tienda de otra empresa no suma aunque se pida" do
    con_tenant(empresas(:principal)) do
      vt = cierre(Tienda.where(id: [ @centro.id, @norte.id, tiendas(:segunda).id ])).ventas_por_tienda

      assert_equal [ @centro, @norte ], vt.tiendas # el tenant la deja fuera
      assert_equal 39_350, vt.total
    end
  end

  test "las consultas agrupadas no repiten consultas por tienda ni por día" do
    con_tenant(empresas(:principal)) do
      vt = cierre(Tienda.where(id: [ @centro.id, @norte.id ]), periodo: "mes").ventas_por_tienda
      vt.tiendas # carga las tiendas antes de contar

      consultas = contar_consultas do
        vt.fechas.each { |f| vt.tiendas.each { |t| vt.neto(t, f) } }
        vt.total
      end
      assert_equal 2, consultas, "una consulta a v_ventas_diarias y otra a v_notas_credito_diarias"
    end
  end

  private
    def cierre(tiendas, periodo: "semana") = Reportes::Cierre.new(periodo: periodo, fecha: FECHA, tiendas: tiendas)

    def documento!(sesion, creada_at, producto, milesimas, estado: :emitida)
      crear_documento!(sesion: sesion, creada_at: creada_at, estado: estado,
                       lineas: [ { producto: producto, cantidad_milesimas: milesimas } ],
                       pagos: [ { forma: :efectivo, monto_centavos: :total } ])
    end

    def contar_consultas(&)
      consultas = 0
      contador = ->(*, payload) { consultas += 1 unless payload[:name].in?([ "SCHEMA", "TRANSACTION" ]) || payload[:cached] }
      ActiveSupport::Notifications.subscribed(contador, "sql.active_record", &)
      consultas
    end
end
