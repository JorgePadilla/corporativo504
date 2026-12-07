require "test_helper"

# Criterio (docs/PLAN.md): "SAR Art. 38: Resumen de ventas de un mes → Coincide con la suma de facturas, anuladas y
# notas de crédito del periodo". Incluye el archivo de texto del Art. 53 (documentos del mes).
class Reportes::SarResumenVentasTest < ActionDispatch::IntegrationTest
  MES = Date.new(2026, 12, 15)

  setup do
    @sesion = sesiones_caja(:abierta)
    @cliente = con_tenant(empresas(:principal)) { Cliente.create!(nombre: "Ferretería | Olancho", rtn: "15019005123456") }
    arroz, cerveza, frijol = productos(:arroz), productos(:cerveza), productos(:frijol)

    # 1 de diciembre 00:30 en Honduras (06:30 UTC): dentro del mes.
    @f1 = documento!(Time.utc(2026, 12, 1, 6, 30), [ [ arroz, 2000 ], [ cerveza, 1000 ], [ frijol, 500 ] ], cliente: @cliente)
    @f2 = documento!(Time.utc(2026, 12, 10, 15), [ [ cerveza, 4000 ] ], descuento: 1_000)
    @anulada = documento!(Time.utc(2026, 12, 11, 15), [ [ frijol, 2000 ] ], estado: :anulada)
    @nota = crear_documento!(sesion: @sesion, tipo: :nota_credito, referencia: @f1, cliente: @cliente,
                             lineas: [ { producto: cerveza, cantidad_milesimas: 1000 } ],
                             pagos: [ { forma: :efectivo, monto_centavos: :total } ], creada_at: Time.utc(2026, 12, 12, 15))
    # Último instante del mes en Honduras (1 de enero 05:59 UTC): dentro.
    @f3 = documento!(Time.utc(2027, 1, 1, 5, 59), [ [ arroz, 1000 ] ])
    # 30 de noviembre 23:30 en Honduras (1 de diciembre 05:30 UTC) y 1 de enero en Honduras: fuera.
    @fuera = [ documento!(Time.utc(2026, 12, 1, 5, 30), [ [ cerveza, 9000 ] ]),
               documento!(Time.utc(2027, 1, 1, 6), [ [ cerveza, 9000 ] ]) ]

    @ajena = crear_documento!(sesion: sesiones_caja(:segunda_abierta),
                              lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1000 } ],
                              creada_at: Time.utc(2026, 12, 10, 15))
  end

  test "el resumen del mes coincide con la suma de facturas, anuladas y notas de crédito" do
    con_tenant(empresas(:principal)) do
      facturas = Factura.where(created_at: Reportes::Periodo.mes(MES))
      resumen = Reportes::Sar::ResumenVentas.new(rango: Reportes::Periodo.mes(MES), tiendas: Tienda.all)

      assert_equal [ @f1, @f2, @f3 ].map(&:id).sort, facturas.factura.emitida.ids.sort
      { emitidas: facturas.factura.emitida, anuladas: facturas.factura.anulada,
        notas_credito: facturas.nota_credito.emitida }.each do |grupo, documentos|
        totales = resumen.public_send(grupo)
        assert_equal documentos.count, totales.documentos, grupo
        { exento: :subtotal_exento, exonerado: :subtotal_exonerado, gravado15: :subtotal_g15, gravado18: :subtotal_g18,
          isv15: :isv15, isv18: :isv18, descuentos: :descuento, total: :total }.each do |campo, columna|
          assert_equal documentos.sum(:"#{columna}_centavos"), totales.public_send(campo), "#{grupo}.#{campo}"
        end
      end

      # A mano: 43.00 + 30.00 + 14.00 = 87.00; 120.00 − 10.00 = 110.00; 21.50 → 218.50 emitidas.
      assert_equal 3, resumen.emitidas.documentos
      assert_equal 21_850, resumen.emitidas.total
      assert_equal 1, resumen.anuladas.documentos
      assert_equal 5_600, resumen.anuladas.total
      assert_equal 1, resumen.notas_credito.documentos
      assert_equal 3_000, resumen.notas_credito.total
      assert_equal 18_850, resumen.neto.total
      assert_equal resumen.emitidas.isv18 - resumen.notas_credito.isv18, resumen.neto.isv18
      assert_equal [ @anulada.numero ], resumen.numeros_anulados

      serie = resumen.series.find { |s| s.identificador == "000-001-01" }
      assert_equal 4, serie.documentos, "emitidas y anuladas del mes de la caja 1"
      assert_equal 1, serie.anulados
      assert_equal 21_850, serie.total_emitido
    end
  end

  test "la pantalla del resumen muestra las cifras del mes y se exporta en PDF y Excel" do
    iniciar_sesion(usuarios(:admin))
    get reportes_sar_resumen_path(fecha: MES.iso8601)

    assert_response :success
    assert_select "#sar-emitidas", /L 218\.50/
    assert_select "#sar-emitidas", /3 facturas/
    assert_select "#sar-anuladas", /1.*L 56\.00/m
    assert_select "#sar-notas-credito", /L 30\.00/
    assert_select "#sar-neto", /L 188\.50/
    assert_select "#numeros-anulados", /#{@anulada.numero}/
    assert_respuesta_aislada(productos(:clavos).nombre, cai_rangos(:caja_segunda_factura).cai)

    get reportes_sar_resumen_path(fecha: MES.iso8601, format: :pdf)
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert_match(/SAR-Art38-resumen-ventas-2026-12\.pdf/, response.headers["Content-Disposition"])
    assert response.body.start_with?("%PDF")

    get reportes_sar_resumen_path(fecha: MES.iso8601, format: :xlsx)
    assert_response :success
    assert_equal Mime[:xlsx].to_s, response.media_type
  end

  test "el archivo del Art. 53 trae una línea por documento del mes, emitido o anulado" do
    iniciar_sesion(usuarios(:admin))
    get reportes_sar_documentos_path(fecha: MES.iso8601, format: :txt)

    assert_response :success
    assert_match(/attachment; filename="SAR-Art53-documentos-2026-12\.txt"/, response.headers["Content-Disposition"])
    lineas = response.body.split("\r\n")
    assert_equal Reportes::Sar::ArchivoFacturas::ENCABEZADO.join("|"), lineas.first
    assert_equal 5, lineas.size - 1, "3 emitidas + 1 anulada + 1 nota de crédito"

    campos = lineas.find { |l| l.include?(@f1.numero) }.split("|")
    assert_equal [ "01/12/2026", "01", @f1.numero, cai_rangos(:caja1_factura).cai, "EMITIDA", "15019005123456",
                   "Ferretería / Olancho" ], campos.first(7)
    assert_equal "87.00", campos[15], "total en lempiras con punto decimal"
    assert_equal Reportes::Formato.decimal(@f1.isv15_centavos), campos[12]

    assert(lineas.any? { |l| l.include?(@anulada.numero) && l.include?("|ANULADA|") })
    nota = lineas.find { |l| l.include?(@nota.numero) }.split("|")
    assert_equal "06", nota[1]
    assert_equal @f1.numero, nota.last, "la nota de crédito referencia la factura"
    @fuera.each { |f| refute_includes response.body, "|#{f.numero}|" }
    refute_includes response.body, cai_rangos(:caja_segunda_factura).cai

    get reportes_sar_root_path(fecha: MES.iso8601)
    assert_response :success
    assert_select "#sar-art53", /5 documentos/
  end

  private
    def documento!(creada_at, lineas, estado: :emitida, cliente: nil, descuento: 0)
      crear_documento!(sesion: @sesion, cliente: cliente, creada_at: creada_at, estado: estado,
                       lineas: lineas.each_with_index.map { |(producto, milesimas), i|
                         { producto: producto, cantidad_milesimas: milesimas, descuento_centavos: (i.zero? ? descuento : 0) }
                       },
                       pagos: [ { forma: :efectivo, monto_centavos: :total } ])
    end
end
