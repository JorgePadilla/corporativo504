require "test_helper"

# Cierre de varias tiendas (frente reporte-tiendas): filtro con la lista tienda_id (y tienda_ids[] de enlaces anteriores), tabla "Ventas por tienda"
# (días × tiendas) y turnos con la tienda y los movimientos de caja. Una tienda ajena (otra empresa, fuera de la
# membresía o sin el módulo reportes) se ignora y sus datos no aparecen.
class Reportes::CierreVariasTiendasTest < ActionDispatch::IntegrationTest
  FECHA = Date.new(2026, 12, 5) # sábado

  setup do
    tiendas(:norte).update!(modulos: { "inventario" => true, "reportes" => true })
    @norte = con_tenant(empresas(:principal)) do
      SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:admin), fondo_inicial_centavos: 0)
    end
    documento!(sesiones_caja(:abierta), Time.utc(2026, 12, 5, 15), productos(:arroz), 2000)   # Centro sáb L 43.00
    documento!(sesiones_caja(:abierta), Time.utc(2026, 12, 4, 15), productos(:frijol), 1500)  # Centro vie L 42.00
    documento!(@norte, Time.utc(2026, 12, 5, 18), productos(:cerveza), 10_000)                # Norte sáb L 300.00
    # Otra empresa, el mismo sábado: L 1,234.56 no debe aparecer en ningún lado.
    documento!(sesiones_caja(:segunda_abierta), Time.utc(2026, 12, 5, 18), productos(:clavos), 1000,
               precio: 123_456)
  end

  test "varias tiendas: tabla de ventas por tienda con totales por día, por tienda y consolidado" do
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "semana", fecha: FECHA.iso8601, tienda_ids: [ tiendas(:centro).id, tiendas(:norte).id ])

    assert_response :success
    assert_select "#total-facturas", /L 385\.00/
    assert_select "#filtro-tiendas select[name=tienda_id] option", 3
    assert_select "#filtro-tiendas option[selected]", 0 # Todas las tiendas
    assert_select "#ventas-por-tienda thead th", 4
    assert_select "#ventas-por-tienda thead", /Fecha.*Tienda Centro.*Tienda Norte.*Total/m
    assert_select "#ventas-por-tienda tbody tr", 8 # 7 días + total consolidado
    assert_select "#ventas-por-tienda tbody tr:nth-child(5)", /vie 04\/12.*L 42\.00.*L 0\.00.*L 42\.00/m
    assert_select "#ventas-por-tienda tbody tr:nth-child(6)", /sáb 05\/12.*L 43\.00.*L 300\.00.*L 343\.00/m
    assert_select "#ventas-por-tienda tbody tr:last-child", /Total consolidado.*L 85\.00.*L 300\.00.*L 385\.00/m
    assert_respuesta_aislada(tiendas(:segunda).nombre, "1,234.56", productos(:clavos).nombre)
  end

  test "una sola tienda escogida con las casillas: sin tabla por tienda y el encabezado la nombra" do
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, tienda_ids: [ tiendas(:norte).id ])

    assert_response :success
    assert_select "#total-facturas", /L 300\.00/
    assert_select "#ventas-por-tienda", 0
    assert_select "#filtro-tiendas option[selected]", /Tienda Norte/
    assert_select "header p, h1 ~ p", text: /Tienda Norte/
    assert_select "a[href*='.xlsx']" do |enlaces|
      assert_match(/tienda_id=#{tiendas(:norte).id}/, enlaces.first["href"], "el Excel lleva la tienda escogida")
    end
  end

  test "sin tiendas escogidas el cierre es de todas y el Excel y el PDF llevan la selección" do
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601)
    assert_select "#total-facturas", /L 343\.00/
    assert_select "#ventas-por-tienda tbody tr:last-child", /Total consolidado.*L 43\.00.*L 300\.00.*L 343\.00/m
    assert_select "header p, h1 ~ p", text: /Todas las tiendas/

    # Todas las casillas marcadas = todas las tiendas: los enlaces no repiten la lista.
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, tienda_ids: [ tiendas(:centro).id, tiendas(:norte).id ])
    assert_select "a[href*='.xlsx']" do |enlaces|
      refute_match(/tienda_id/, enlaces.first["href"])
    end
  end

  test "varias tiendas pero no todas: el encabezado las nombra y el Excel conserva la selección" do
    sur = con_tenant(empresas(:principal)) do
      Tienda.create!(nombre: "Tienda Sur", establecimiento: "002", direccion: "Col. Kennedy", telefono: "2222-5555",
                     plan: "total", modulos: { "inventario" => true, "reportes" => true })
    end
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, tienda_ids: [ tiendas(:centro).id, tiendas(:norte).id ])

    assert_response :success
    assert_select "#filtro-tiendas option[value='#{sur.id}']" # la tercera tienda se ofrece en la lista
    assert_select "#filtro-tiendas option:first-child", "Tienda Centro y Tienda Norte" # las escogidas por el enlace
    assert_select "#ventas-por-tienda thead th", 4
    assert_select "#ventas-por-tienda", text: /Tienda Sur/, count: 0
    assert_select "header p, h1 ~ p", text: /Tienda Centro y Tienda Norte/
    assert_select "header p, h1 ~ p", text: /Todas las tiendas/, count: 0

    excel = css_select("a[href*='.xlsx']").first["href"]
    assert_includes CGI.unescape(excel), "tienda_ids[]=#{tiendas(:centro).id}"
    assert_includes CGI.unescape(excel), "tienda_ids[]=#{tiendas(:norte).id}"
    get excel
    assert_response :success
    textos = textos_xlsx(response.body)
    assert_includes textos, "Tienda Centro y Tienda Norte"
    refute_includes textos, "Tienda Sur"
  end

  test "el tienda_id de los enlaces anteriores sigue sirviendo" do
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, tienda_id: tiendas(:centro).id)

    assert_select "#total-facturas", /L 43\.00/
    assert_select "#ventas-por-tienda", 0
    assert_select "#filtro-tiendas option[selected][value='#{tiendas(:centro).id}']"
  end

  test "una tienda de otra empresa en tienda_ids se ignora y sus datos no aparecen" do
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, tienda_ids: [ tiendas(:centro).id, tiendas(:segunda).id ])

    assert_response :success
    assert_select "#total-facturas", /L 43\.00/ # solo la Tienda Centro
    assert_select "#ventas-por-tienda", 0
    assert_respuesta_aislada(tiendas(:segunda).nombre, "1,234.56", productos(:clavos).nombre,
                             cajas(:caja_segunda).nombre, usuarios(:cajero_segunda).nombre)

    # Solo la ajena: se ignora y el cierre es de las tiendas propias, nunca de la otra empresa.
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, tienda_ids: [ tiendas(:segunda).id ])
    assert_select "#total-facturas", /L 343\.00/
    assert_respuesta_aislada(tiendas(:segunda).nombre, "1,234.56", productos(:clavos).nombre)

    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, tienda_ids: [ tiendas(:segunda).id ], format: :xlsx)
    assert_response :success
    refute_includes textos_xlsx(response.body), tiendas(:segunda).nombre
  end

  test "un supervisor limitado a una tienda no puede agregar otra" do
    iniciar_sesion(usuarios(:supervisor)) # limitado a la Tienda Centro
    get reportes_cierre_path(periodo: "semana", fecha: FECHA.iso8601, tienda_ids: [ tiendas(:centro).id, tiendas(:norte).id ])

    assert_response :success
    assert_select "#total-facturas", /L 85\.00/
    assert_select "#filtro-tiendas", 0 # con una sola tienda no hay lista
    assert_select "#ventas-por-tienda", 0
    assert_respuesta_aislada(tiendas(:norte).nombre, cajas(:caja_norte).nombre, "L 300.00")

    get reportes_cierre_path(periodo: "semana", fecha: FECHA.iso8601, tienda_ids: [ tiendas(:norte).id ], format: :xlsx)
    assert_response :success
    textos = textos_xlsx(response.body)
    refute_includes textos, tiendas(:norte).nombre
  end

  test "una tienda sin el módulo reportes no entra aunque se marque" do
    tiendas(:norte).update!(modulos: { "inventario" => true })
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601, tienda_ids: [ tiendas(:centro).id, tiendas(:norte).id ])

    assert_select "#total-facturas", /L 43\.00/
    assert_select "#ventas-por-tienda", 0
  end

  test "tienda_ids malformado no da 500" do
    iniciar_sesion(usuarios(:admin))
    [ { tienda_ids: { "a" => tiendas(:centro).id } }, { tienda_ids: tiendas(:centro).id.to_s }, { tienda_ids: [ "" ] },
      { tienda_ids: [ [ tiendas(:norte).id ] ] }, { tienda_id: [ tiendas(:norte).id ] } ].each do |parametros|
      get reportes_cierre_path(periodo: "dia", fecha: FECHA.iso8601), params: parametros
      assert_response :success, "con #{parametros.inspect}"
    end
  end

  test "turnos de caja con la tienda y los movimientos de caja aparte" do
    sesion = sesiones_caja(:abierta)
    con_tenant(empresas(:principal)) do
      MovimientoCaja.registrar!(sesion_caja: sesion, tipo: :salida, monto_centavos: 12_500, motivo: "Compra de hielo",
                                usuario: usuarios(:cajero))
      MovimientoCaja.registrar!(sesion_caja: sesion, tipo: :entrada, monto_centavos: 2_000, motivo: "Cambio",
                                usuario: usuarios(:cajero))
    end
    fecha = Reportes::Periodo.fechas(Reportes::Periodo.dia(sesion.abierta_at)).first

    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "dia", fecha: fecha.iso8601)

    assert_response :success
    assert_select "#turnos thead", /Tienda.*Caja.*Efectivo.*Tarjeta.*Movimientos.*Esperado/m
    assert_select "#turnos tbody tr", /Tienda Centro.*Caja 1.*-L 105\.00/m

    get reportes_cierre_path(periodo: "dia", fecha: fecha.iso8601, format: :xlsx)
    textos = textos_xlsx(response.body)
    assert_includes textos, "Movimientos"
    assert_includes textos, "-105"
  end

  test "Excel y PDF de varias tiendas con la hoja por tienda" do
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "mes", fecha: FECHA.iso8601, tienda_ids: [ tiendas(:centro).id, tiendas(:norte).id ],
                             format: :xlsx)

    assert_response :success
    textos = textos_xlsx(response.body)
    assert_includes textos, "Por tienda"
    assert_includes textos, "Total consolidado"
    assert_includes textos, "385", "el total consolidado (L 385.00) va como número"
    refute_includes textos, tiendas(:segunda).nombre

    get reportes_cierre_path(periodo: "mes", fecha: FECHA.iso8601, tienda_ids: [ tiendas(:centro).id, tiendas(:norte).id ],
                             format: :pdf)
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert response.body.start_with?("%PDF")
  end

  test "cajero y bodeguero siguen sin acceso aunque escojan tiendas" do
    %i[cajero bodeguero].each do |usuario|
      iniciar_sesion(usuarios(usuario))
      [ nil, :xlsx, :pdf ].each do |formato|
        get reportes_cierre_path(tienda_ids: [ tiendas(:centro).id ], format: formato)
        assert_response :forbidden, "#{usuario} entró al cierre (#{formato || :html})"
      end
      cerrar_sesion
    end
  end

  private
    def documento!(sesion, creada_at, producto, milesimas, precio: nil)
      linea = { producto: producto, cantidad_milesimas: milesimas }
      linea[:precio_unit_centavos] = precio if precio
      crear_documento!(sesion: sesion, creada_at: creada_at, lineas: [ linea ],
                       pagos: [ { forma: :efectivo, monto_centavos: :total } ])
    end

    def textos_xlsx(binario)
      textos = +""
      Zip::File.open_buffer(binario.b) do |zip|
        zip.glob("xl/**/*.xml").each { |entrada| textos << entrada.get_input_stream.read.force_encoding("UTF-8") }
      end
      textos
    end
end
