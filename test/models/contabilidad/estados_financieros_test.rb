require "test_helper"

# Fase 3: Estado de Resultados, Balance General, Libro de Inventarios y Balances, cierre del ejercicio (con el cierre de
# diciembre) y reserva legal. Un diciembre de punta a punta con partidas contabilizadas y el cierre real del mes.
class Contabilidad::EstadosFinancierosTest < ActiveSupport::TestCase
  include ActiveSupport::Testing::TimeHelpers

  setup do
    @empresa = empresas(:principal)
    @tienda = tiendas(:centro)
    @zona = ActiveSupport::TimeZone[Reportes::Periodo::ZONA]
    @anio = Reportes::Periodo.hoy.year - 1
    @dic = Date.new(@anio, 12, 1)
    travel_to(@zona.local(@anio, 12, 1, 8)) { activar_contabilidad!(@empresa, desde: @dic) }
  end

  def en_tenant(&) = con_tenant(@empresa, &)
  def periodo(fecha) = en_tenant { PeriodoContable.para!(fecha) }
  def el(dia, &) = travel_to(@zona.local(@anio, 12, dia, 10), &)
  def enero(&) = travel_to(@zona.local(@anio + 1, 1, 5, 10), &)

  # Capital L 10,000 (apertura), ventas exentas L 5,000, costo L 1,500 y alquiler L 1,000: utilidad L 2,500.
  def diciembre!
    el(1) do
      contabilizar!(@empresa, [ [ "110101", 1_000_000, 0 ], [ "310101", 0, 1_000_000 ] ], fecha: @dic, tipo: "apertura",
                                                                                              concepto: "Apertura", tienda: @tienda)
    end
    el(10) do
      contabilizar!(@empresa, [ [ "110101", 500_000, 0 ], [ "410103", 0, 500_000 ] ], fecha: @dic + 9, concepto: "Ventas", tienda: @tienda)
      contabilizar!(@empresa, [ [ "510101", 150_000, 0 ], [ "110101", 0, 150_000 ] ], fecha: @dic + 9, concepto: "Costo", tienda: @tienda)
      contabilizar!(@empresa, [ [ "610103", 100_000, 0 ], [ "110101", 0, 100_000 ] ], fecha: @dic + 9, concepto: "Alquiler", tienda: @tienda)
    end
  end

  def cerrar_diciembre!
    enero do
      barrer!(@empresa)
      Contabilidad::CierreMes.new(periodo(@dic), usuario: usuarios(:admin)).cerrar!
    end
  end

  def saldo_resultados(hasta)
    en_tenant do
      PartidaLinea.joins(:partida, :cuenta_contable).merge(Partida.contabilizadas.where(fecha: ..hasta))
                  .where(cuentas_contables: { tipo: %w[ingreso costo gasto] }).group(:cuenta_contable_id)
                  .sum(Arel.sql("partida_lineas.debe_centavos - partida_lineas.haber_centavos")).values.reject(&:zero?)
    end
  end

  test "Estado de Resultados: secciones, utilidad bruta y neta, mes anterior, acumulado del año y por tienda" do
    diciembre!
    er = en_tenant { Contabilidad::EstadoResultados.new(desde: @dic, hasta: @dic.end_of_month) }
    en_tenant do
      assert_equal [ "Período", "Mes anterior", "Acumulado #{@anio}" ], er.columnas.map(&:titulo)
      assert_equal [ @dic.prev_month, @dic.prev_month.end_of_month ], [ er.columnas[1].desde, er.columnas[1].hasta ]
      assert_equal @dic, er.columnas[2].desde, "el acumulado empieza con la contabilidad"
      assert_equal [ 500_000, 0, 500_000 ], er.total("ingreso")
      assert_equal [ 150_000, 0, 150_000 ], er.total("costo")
      assert_equal [ 100_000, 0, 100_000 ], er.total("gasto")
      assert_equal [ 350_000, 0, 350_000 ], er.utilidad_bruta
      assert_equal [ 250_000, 0, 250_000 ], er.utilidad_neta
      ventas = er.secciones.first.filas.find { |f| f.cuenta.codigo == "410103" }
      assert_equal [ 500_000, 0, 500_000 ], ventas.montos
      assert er.secciones.first.filas.any? { |f| f.cuenta.codigo == "4" && f.grupo? }, "los grupos suman a sus hijas"
      assert_equal 3, Contabilidad::EstadoResultados.new(desde: @dic, hasta: @dic.end_of_month, nivel: 3).secciones.first.filas.map(&:nivel).max

      quince = Contabilidad::EstadoResultados.new(desde: @dic + 5, hasta: @dic + 14)
      assert_equal "Período anterior", quince.columnas[1].titulo
      assert_equal [ @dic - 5, @dic + 4 ], [ quince.columnas[1].desde, quince.columnas[1].hasta ], "los diez días justo antes"

      assert_equal 250_000, Contabilidad::EstadoResultados.new(desde: @dic, hasta: @dic.end_of_month, tienda: @tienda).utilidad_neta.first
      assert_equal 0, Contabilidad::EstadoResultados.new(desde: @dic, hasta: @dic.end_of_month, tienda: tiendas(:norte)).utilidad_neta.first
    end
  end

  test "Balance General: Activo = Pasivo + Patrimonio + resultado en curso" do
    diciembre!
    en_tenant do
      bg = Contabilidad::BalanceGeneral.new(fecha: @dic.end_of_month)
      assert_equal 1_250_000, bg.total_activo
      assert_equal 0, bg.total("pasivo")
      assert_equal 1_000_000, bg.total("patrimonio")
      assert_equal 250_000, bg.resultado_en_curso
      assert bg.cuadra?
      assert_equal 1_000_000, Contabilidad::BalanceGeneral.new(fecha: @dic + 5).total_activo, "solo lo contabilizado hasta la fecha"
    end
  end

  test "cerrar diciembre cierra el ejercicio: 4, 5 y 6 a cero, resultado, traslado y reserva legal en borrador" do
    diciembre!
    cerrar_diciembre!
    enero do
      en_tenant do
        fin = @dic.end_of_month
        utilidad = Contabilidad::EstadoResultados.new(desde: @dic, hasta: fin).utilidad_neta.first
        valuacion = PartidaLinea.joins(:partida).merge(Partida.tipo_ajuste.where(fecha: fin))
                                .where(cuenta_contable: CuentaContable.codigo!("510102")).sum("haber_centavos - debe_centavos")
        assert_equal 250_000 + valuacion, utilidad, "la utilidad del mes más el ajuste de valuación del cierre"

        cierre = Partida.tipo_cierre.estado_contabilizada.find_by!(fecha: fin)
        assert cierre.numero.present?, "la partida de cierre se numera con el mes"
        assert_equal cierre.numero, Partida.where(ejercicio: @anio).maximum(:numero), "es la última del ejercicio"
        assert_empty saldo_resultados(fin), "las cuentas de resultados quedan en cero"
        assert_equal utilidad, Contabilidad::ReservaLegal.new(anio: @anio).utilidad, "la utilidad pasa a Resultado del ejercicio"

        bg = Contabilidad::BalanceGeneral.new(fecha: fin)
        assert bg.cuadra?
        assert_equal 0, bg.resultado_en_curso
        assert_equal 1_000_000 + utilidad, bg.total("patrimonio")
        assert_equal utilidad, Contabilidad::EstadoResultados.new(desde: @dic, hasta: fin).utilidad_neta.first, "el Estado de Resultados no cuenta el cierre"

        traslado = Partida.find_by!(origen: periodo(@dic), evento: "traslado_resultado")
        assert traslado.estado_borrador?
        assert_equal Date.new(@anio + 1, 1, 1), traslado.fecha
        assert_equal [ [ "310301", 0, utilidad ], [ "310401", utilidad, 0 ] ], asientos(traslado)

        reserva = Partida.find_by!(origen: periodo(@dic), evento: "reserva_legal")
        assert_equal (utilidad * 5 / 100r).round(half: :up), reserva.total_debe
        assert_equal [ "310201", "310301" ], asientos(reserva).map(&:first)

        traslado.contabilizar!
        reserva.contabilizar!
        assert Contabilidad::BalanceGeneral.new(fecha: Date.new(@anio + 1, 1, 1)).cuadra?
      end
    end
  end

  test "reabrir diciembre y cerrarlo de nuevo cierra lo que faltó y recalcula el borrador del traslado" do
    diciembre!
    cerrar_diciembre!
    enero do
      Contabilidad::CierreMes.new(periodo(@dic), usuario: usuarios(:admin)).reabrir!(motivo: "Faltó un gasto")
      contabilizar!(@empresa, [ [ "610105", 20_000, 0 ], [ "110101", 0, 20_000 ] ], fecha: @dic + 27, concepto: "Agua", tienda: @tienda)
      Contabilidad::CierreMes.new(periodo(@dic), usuario: usuarios(:admin)).cerrar!
      en_tenant do
        assert_equal 2, Partida.tipo_cierre.estado_contabilizada.where(fecha: @dic.end_of_month).count
        assert_empty saldo_resultados(@dic.end_of_month)
        utilidad = Contabilidad::ReservaLegal.new(anio: @anio).utilidad
        traslado = Partida.find_by!(origen: periodo(@dic), evento: "traslado_resultado")
        assert_equal utilidad, traslado.reload.total_debe
        assert_equal 1, Partida.where(origen: periodo(@dic), evento: "traslado_resultado").count
      end
    end
  end

  test "reserva legal: 5 % de la utilidad con tope del 20 % del capital, y nada sin utilidad" do
    el(10) do
      contabilizar!(@empresa, [ [ "110101", 100_000, 0 ], [ "310101", 0, 100_000 ] ], fecha: @dic, concepto: "Capital")
      contabilizar!(@empresa, [ [ "310301", 19_000, 0 ], [ "310201", 0, 19_000 ] ], fecha: @dic, concepto: "Reserva anterior")
      contabilizar!(@empresa, [ [ "110101", 250_000, 0 ], [ "310401", 0, 250_000 ] ], fecha: @dic, concepto: "Resultado")
    end
    en_tenant do
      reserva = Contabilidad::ReservaLegal.new(anio: @anio)
      assert_equal [ 250_000, 100_000, 19_000, 20_000 ], [ reserva.utilidad, reserva.capital, reserva.reserva_actual, reserva.tope ]
      assert_equal 1_000, reserva.monto, "solo lo que falta para el 20 % del capital"
      assert_match "tope", reserva.explicacion
    end
    el(11) { contabilizar!(@empresa, [ [ "310401", 300_000, 0 ], [ "110101", 0, 300_000 ] ], fecha: @dic + 10, concepto: "Pérdida") }
    en_tenant do
      assert_equal 0, Contabilidad::ReservaLegal.new(anio: @anio).monto
      assert_match "sin utilidad", Contabilidad::ReservaLegal.new(anio: @anio).explicacion
    end
  end

  test "Libro de Inventarios y Balances: en un mes cerrado el inventario de cada tienda es el de libros" do
    diciembre!
    cerrar_diciembre!
    enero do
      en_tenant do
        libro = Contabilidad::LibroInventarios.new(fecha: @dic.end_of_month)
        assert_equal ::Tienda.count, libro.inventarios.size
        libro.inventarios.each do |inv|
          assert inv.cuadra?, "#{inv.tienda.nombre}: inventario #{inv.total}, libros #{inv.saldo_libros}"
          assert_equal inv.total, inv.lineas.sum(&:valor) + inv.redondeo
        end
        assert libro.balance.cuadra?
        assert_equal @dic, libro.inicio_ejercicio
      end
    end
  end

  test "las cuentas y partidas de otra empresa no entran en los estados" do
    diciembre!
    otra = empresas(:secundaria)
    travel_to(@zona.local(@anio, 12, 1, 8)) { activar_contabilidad!(otra, desde: @dic) }
    el(12) { contabilizar!(otra, [ [ "110101", 777_777, 0 ], [ "410103", 0, 777_777 ] ], fecha: @dic + 11) }
    en_tenant do
      assert_equal 500_000, Contabilidad::EstadoResultados.new(desde: @dic, hasta: @dic.end_of_month).total("ingreso").first
      assert_equal 1_250_000, Contabilidad::BalanceGeneral.new(fecha: @dic.end_of_month).total_activo
    end
  end
end
