require "test_helper"

# Avisos del Panel del frente caja-chica: "Turnos de caja abiertos desde ayer" (operar_cajas_tienda: admin y
# supervisor, de sus tiendas) y "Caja chica baja" (usar_caja_chica: saldo bajo el 20 % del fondo).
class CajaChicaPanelAvisosTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @ayer = Reportes::Periodo.dia.begin - 3.hours # antes de la medianoche de hoy en Honduras
    # El turno de la fixture se abrió "hace 2 horas": se fija a ahora para que la prueba no dependa de la hora.
    sesiones_caja(:abierta).update_column(:abierta_at, Time.current)
    con_tenant(@empresa) do
      @caja2 = SesionCaja.abrir!(caja: cajas(:caja2), usuario: usuarios(:supervisor), fondo_inicial_centavos: 0)
      @norte = SesionCaja.abrir!(caja: cajas(:caja_norte), usuario: usuarios(:admin), fondo_inicial_centavos: 0)
    end
    @caja2.update_column(:abierta_at, @ayer)
    sesiones_caja(:segunda_abierta).update_column(:abierta_at, @ayer - 1.day) # otra empresa
  end

  def consultas_del_panel
    consultas = []
    contar = ->(*, payload) { consultas << payload[:sql] unless payload[:name] == "SCHEMA" }
    ActiveSupport::Notifications.subscribed(contar, "sql.active_record") { get root_path }
    assert_response :success
    consultas.size
  end

  test "el admin ve los turnos abiertos desde ayer de todas sus tiendas, sin los de hoy ni los de otra empresa" do
    @norte.update_column(:abierta_at, @ayer - 2.days)
    iniciar_sesion(usuarios(:admin))
    get root_path

    assert_select "#turnos-desde-ayer li", 2
    assert_select "#turnos-desde-ayer li[data-sesion='#{@norte.id}']", /Caja Norte \(Tienda Norte\)/
    assert_select "#turnos-desde-ayer li[data-sesion='#{@caja2.id}']", /Caja 2 \(Tienda Centro\).*#{usuarios(:supervisor).nombre}/m
    assert_select "#turnos-desde-ayer li[data-sesion='#{sesiones_caja(:abierta).id}']", count: 0
    assert_select "#turnos-desde-ayer a[href='#{caja_cierre_path(@caja2)}']", "Cerrar turno"
    assert_respuesta_aislada(cajas(:caja_segunda).nombre)
  end

  test "el supervisor ve solo los de su tienda; cajero y bodeguero no ven el aviso" do
    @norte.update_column(:abierta_at, @ayer)
    iniciar_sesion(usuarios(:supervisor))
    get root_path
    assert_select "#turnos-desde-ayer li", 1
    assert_select "#turnos-desde-ayer", /Caja 2/
    cerrar_sesion

    %i[cajero bodeguero].each do |rol|
      iniciar_sesion(usuarios(rol))
      get root_path
      assert_response :success
      assert_select "#turnos-desde-ayer", count: 0
      cerrar_sesion
    end
  end

  test "un turno cerrado o abierto hoy no avisa" do
    con_tenant(@empresa) { SesionCaja.find(@caja2.id).cerrar!(efectivo_contado_centavos: 0) }
    iniciar_sesion(usuarios(:admin))
    get root_path
    assert_select "#turnos-desde-ayer", count: 0
  end

  test "la lista de turnos viejos no hace consultas por turno" do
    iniciar_sesion(usuarios(:admin))
    con_uno = consultas_del_panel
    assert_select "#turnos-desde-ayer li", 1

    @norte.update_column(:abierta_at, @ayer)
    con_dos = consultas_del_panel
    assert_select "#turnos-desde-ayer li", 2
    assert_equal con_uno, con_dos, "el aviso hace consultas por cada turno"
  end

  test "caja chica baja: bajo el 20 % del fondo, solo activas, de las tiendas permitidas y con usar_caja_chica" do
    centro = caja_chica!(tiendas(:centro), fondo: 100_000)
    movimiento_chica!(centro, :gasto, 85_000)                     # quedan L 150.00 (15 %)
    norte = caja_chica!(tiendas(:norte), fondo: 100_000)
    movimiento_chica!(norte, :gasto, 85_000)
    caja_chica!(tiendas(:segunda), fondo: 100_000).tap { |c| movimiento_chica!(c, :gasto, 99_000, usuario: usuarios(:cajero_segunda)) }

    iniciar_sesion(usuarios(:admin))
    get root_path
    assert_select "#caja-chica-baja li", 2
    assert_select "#caja-chica-baja", /Tienda Centro: quedan L 150\.00 de un fondo de L 1,000\.00/
    enlaces = css_select("#caja-chica-baja a").map { |a| [ a.text, a["href"] ] }
    assert_includes enlaces, [ "Reponer", nuevo_movimiento_caja_chica_path(centro, tipo: "reposicion") ]
    assert_respuesta_aislada(tiendas(:segunda).nombre)
    cerrar_sesion

    con_tenant(@empresa) { norte.update!(activa: false) }
    iniciar_sesion(usuarios(:supervisor))
    get root_path
    assert_select "#caja-chica-baja li", 1
    assert_select "#caja-chica-baja", text: /Tienda Norte/, count: 0
    cerrar_sesion

    movimiento_chica!(centro, :reposicion, 10_000) # L 250.00 = 25 %: ya no está baja
    iniciar_sesion(usuarios(:admin))
    get root_path
    assert_select "#caja-chica-baja", count: 0
    cerrar_sesion

    movimiento_chica!(centro, :gasto, 10_000)
    iniciar_sesion(usuarios(:cajero))
    get root_path
    assert_select "#caja-chica-baja", count: 0
  end
end
