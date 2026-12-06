require "test_helper"

# Criterio (docs/PLAN.md): "Reportes: Cierre diario, semanal y mensual → Coinciden con la suma de facturas del periodo
# en hora de Honduras". Las notas de crédito se restan; las anuladas no suman; otra empresa no aparece.
class Reportes::CierresPorPeriodoTest < ActionDispatch::IntegrationTest
  FECHA = Date.new(2026, 12, 5) # sábado; semana lunes 30 nov a domingo 6 dic

  setup do
    @sesion = sesiones_caja(:abierta)
    @cliente = con_tenant(empresas(:principal)) { Cliente.create!(nombre: "Distribuidora Lempira", rtn: "08019005123456") }
    arroz = productos(:arroz)     # L 21.50 (15 %)
    cerveza = productos(:cerveza) # L 30.00 (18 %)
    frijol = productos(:frijol)   # L 28.00 la libra (exento)

    # Sábado 5 de diciembre en Honduras: de 06:00 UTC del 5 a 05:59:59 UTC del 6.
    @primera_del_dia = documento!(Time.utc(2026, 12, 5, 6, 0, 0), [ [ arroz, 2000 ] ], cliente: @cliente)   # L 43.00
    documento!(Time.utc(2026, 12, 6, 5, 59, 59), [ [ cerveza, 1000 ] ], forma: :tarjeta)                    # L 30.00
    documento!(Time.utc(2026, 12, 5, 15), [ [ cerveza, 3000 ] ], estado: :anulada)                         # anulada: no suma
    crear_documento!(sesion: @sesion, tipo: :nota_credito, referencia: @primera_del_dia, cliente: @cliente,
                     lineas: [ { producto: arroz, cantidad_milesimas: 1000 } ],                             # NC L 21.50
                     pagos: [ { forma: :efectivo, monto_centavos: :total } ], creada_at: Time.utc(2026, 12, 5, 20))
    # Viernes 4 a las 23:59 en Honduras (sábado 05:59 UTC): otro día, misma semana y mes.
    documento!(Time.utc(2026, 12, 5, 5, 59), [ [ frijol, 1500 ] ])                                          # L 42.00
    # Lunes 30 de noviembre 00:00 en Honduras: misma semana, otro mes.
    documento!(Time.utc(2026, 11, 30, 6), [ [ arroz, 1000 ] ])                                              # L 21.50
    # Domingo 29 de noviembre 23:00 en Honduras (lunes 05:00 UTC): semana anterior.
    documento!(Time.utc(2026, 11, 30, 5), [ [ arroz, 3000 ] ])                                              # L 64.50
    # Lunes 7 de diciembre: semana siguiente, mismo mes.
    documento!(Time.utc(2026, 12, 7, 6), [ [ cerveza, 2000 ] ])                                             # L 60.00

    # Otra empresa, el mismo sábado: no debe sumar ni aparecer.
    @ajena = crear_documento!(sesion: sesiones_caja(:segunda_abierta), cliente: nil,
                              lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1000 } ],
                              pagos: [ { forma: :efectivo, monto_centavos: :total } ], creada_at: Time.utc(2026, 12, 5, 18))
  end

  test "cierre diario: facturas del sábado en hora de Honduras menos la nota de crédito" do
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601)

    assert_response :success
    assert_select "h1", "Cierre diario"
    assert_select "#total-facturas", /L 73\.00/
    assert_select "#total-facturas", /2 facturas/
    assert_select "#total-notas-credito", /-L 21\.50/
    assert_select "#neto-periodo", /L 51\.50/
    assert_select "#total-anuladas", /L 90\.00/
    assert_select "#formas-de-pago tr", /Efectivo.*L 43\.00.*-L 21\.50.*L 21\.50/m
    assert_select "#formas-de-pago tr", /Tarjeta.*L 30\.00/m
    assert_coincide_con_facturas(:dia, 7_300, 2_150)
  end

  test "cierre semanal: lunes 30 de noviembre a domingo 6 de diciembre" do
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "semana", fecha: FECHA.iso8601)

    assert_response :success
    assert_select "h1", "Cierre semanal"
    # 21.50 (lun 30) + 42.00 (vie 4) + 43.00 + 30.00 (sáb 5) = 136.50; − 21.50 = 115.00
    assert_select "#total-facturas", /L 136\.50/
    assert_select "#neto-periodo", /L 115\.00/
    assert_select "#por-dia tbody tr", 7
    assert_select "#por-dia tbody tr:first-child", /lun 30\/11.*L 21\.50/m
    assert_select "#por-dia tbody tr:nth-child(5)", /vie 04\/12.*L 42\.00/m
    assert_select "#por-dia tbody tr:nth-child(6)", /sáb 05\/12.*L 73\.00.*-L 21\.50.*L 51\.50/m
    assert_coincide_con_facturas(:semana, 13_650, 2_150)
  end

  test "cierre mensual: diciembre en hora de Honduras" do
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "mes", fecha: FECHA.iso8601)

    assert_response :success
    assert_select "h1", "Cierre mensual"
    # 42.00 + 43.00 + 30.00 + 60.00 = 175.00; − 21.50 = 153.50 (el lunes 30 de noviembre es de otro mes)
    assert_select "#total-facturas", /L 175\.00/
    assert_select "#neto-periodo", /L 153\.50/
    assert_select "#por-dia tbody tr", 31
    assert_coincide_con_facturas(:mes, 17_500, 2_150)
  end

  test "el desglose por tarifa del periodo es la suma de los documentos" do
    cierre = con_tenant(empresas(:principal)) do
      Reportes::Cierre.new(periodo: "dia", fecha: FECHA, tiendas: Tienda.all).tap(&:ventas).tap(&:notas_credito)
    end
    con_tenant(empresas(:principal)) do
      facturas = Factura.where(created_at: Reportes::Periodo.dia(FECHA))
      %i[subtotal_g15 subtotal_g18 isv15 isv18 subtotal_exento total].zip(%i[gravado15 gravado18 isv15 isv18 exento total])
        .each do |columna, campo|
          esperado = facturas.factura.emitida.sum(:"#{columna}_centavos") - facturas.nota_credito.emitida.sum(:"#{columna}_centavos")
          assert_equal esperado, cierre.neto.public_send(campo), "tarifa #{campo}"
        end
    end
  end

  test "Excel y PDF del cierre se descargan con las cifras del periodo" do
    iniciar_sesion(usuarios(:supervisor))
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, format: :xlsx)

    assert_response :success
    assert_equal Mime[:xlsx].to_s, response.media_type
    assert_match(/attachment; filename="cierre-dia-2026-12-05\.xlsx"/, response.headers["Content-Disposition"])
    hojas = textos_xlsx(response.body)
    assert_includes hojas, "Facturas emitidas"
    assert_includes hojas, "51.5", "el neto del día (L 51.50) va como número"
    refute_includes hojas, productos(:clavos).nombre

    get reportes_cierre_path(periodo: "semana", fecha: FECHA.iso8601, format: :pdf)
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert response.body.start_with?("%PDF")
  end

  test "un supervisor de una tienda no ve otra tienda aunque la pida en el filtro" do
    norte = con_tenant(empresas(:principal)) do
      SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:admin), fondo_inicial_centavos: 0)
    end
    crear_documento!(sesion: norte, lineas: [ { producto: productos(:cerveza), cantidad_milesimas: 10_000 } ],
                     creada_at: Time.utc(2026, 12, 5, 16)) # L 300.00 en la Tienda Norte

    iniciar_sesion(usuarios(:supervisor)) # limitado a la Tienda Centro
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, tienda_id: tiendas(:norte).id)

    assert_response :success
    assert_select "#total-facturas", /L 73\.00/
    assert_respuesta_aislada(tiendas(:norte).nombre)

    iniciar_sesion(usuarios(:admin))
    # La Tienda Norte es plan Pro, sin el módulo reportes (tiendas.modulos): su venta no entra al cierre.
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601)
    assert_select "#total-facturas", /L 73\.00/
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, tienda_id: tiendas(:norte).id)
    assert_select "#total-facturas", /L 73\.00/ # la tienda sin el módulo se ignora en el filtro

    tiendas(:norte).update!(modulos: { "inventario" => true, "reportes" => true }) # con el módulo ve las dos tiendas
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601)
    assert_select "#total-facturas", /L 373\.00/
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, tienda_id: tiendas(:norte).id)
    assert_select "#total-facturas", /L 300\.00/
  end

  test "aislamiento: los documentos de otra empresa no aparecen en el cierre" do
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "mes", fecha: FECHA.iso8601)

    assert_respuesta_aislada(productos(:clavos).nombre, tiendas(:segunda).nombre, cajas(:caja_segunda).nombre,
                             usuarios(:cajero_segunda).nombre)
    assert_aislado(VentaDiaria, propia: empresas(:principal), ajena: empresas(:secundaria))
    assert_aislado(CierreSesion, propia: empresas(:principal), ajena: empresas(:secundaria))
  end

  private
    def documento!(creada_at, lineas, forma: :efectivo, estado: :emitida, cliente: nil)
      crear_documento!(sesion: @sesion, cliente: cliente, creada_at: creada_at, estado: estado,
                       lineas: lineas.map { |producto, milesimas| { producto: producto, cantidad_milesimas: milesimas } },
                       pagos: [ { forma: forma, monto_centavos: :total } ])
    end

    # El reporte es la suma directa de las facturas del periodo (Reportes::Periodo, hora de Honduras).
    def assert_coincide_con_facturas(periodo, ventas_esperadas, notas_esperadas)
      con_tenant(empresas(:principal)) do
        facturas = Factura.where(created_at: Reportes::Periodo.public_send(periodo, FECHA))
        ventas = facturas.factura.emitida.sum(:total_centavos)
        notas = facturas.nota_credito.emitida.sum(:total_centavos)
        assert_equal ventas_esperadas, ventas
        assert_equal notas_esperadas, notas

        cierre = Reportes::Cierre.new(periodo: periodo, fecha: FECHA, tiendas: Tienda.all)
        assert_equal ventas, cierre.ventas.total
        assert_equal notas, cierre.notas_credito.total
        assert_equal ventas - notas, cierre.neto.total
        assert_equal ventas - notas, cierre.dias.sum { |dia| dia.neto.total }
      end
    end

    def textos_xlsx(binario)
      require "zip"
      Zip::InputStream.open(StringIO.new(binario)) do |zip|
        textos = +""
        while (entrada = zip.get_next_entry)
          textos << zip.read if entrada.name.end_with?(".xml")
        end
        textos
      end
    end
end
