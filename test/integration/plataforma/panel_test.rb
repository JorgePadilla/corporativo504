require "test_helper"

# Frente plataforma-panel: panel de ingresos (/plataforma), lista de empresas (/plataforma/empresas), Resumen y
# Usuarios de una empresa, aplicar el plan a todas las tiendas, módulos por plan al editar una tienda.
class Plataforma::PanelIntegracionTest < ActionDispatch::IntegrationTest
  include PanelDatosHelper

  test "el panel muestra MRR, cobrado del mes y del año por moneda, por cobrar, estados, ingresos por mes y avisos" do
    travel_to Time.zone.local(2026, 6, 15, 12) do
      empresas = crear_datos_del_panel!
      iniciar_sesion(usuarios(:plataforma))
      get plataforma_root_path

      assert_response :success
      assert_select "#kpi-mrr", /US\$ 125\.95/
      assert_select "#kpi-suscripciones-mes", /junio/
      assert_select "#kpi-suscripciones-mes", /US\$ 125\.95/
      assert_select "#kpi-implementacion-mes", /L 3,000\.00/
      assert_select "#kpi-suscripciones-anio", /US\$ 351\.90/
      assert_select "#kpi-implementacion-anio", /L 6,000\.00/
      assert_select "#kpi-por-cobrar", /L 3,000\.00/
      Suscripcion::ESTADOS.each { |estado| assert_select "#estados-plataforma li[data-estado=#{estado}]", /1/ }

      assert_select "#ingresos-por-mes tbody tr", 12
      assert_select "#ingresos-por-mes tbody tr:first-child", /Junio de 2026.*US\$ 125\.95.*L 3,000\.00/m
      assert_select "#ingresos-por-mes tbody tr", text: /Diciembre de 2025.*US\$ 75\.95.*L 0\.00/m
      assert_select "#ingresos-por-mes tbody tr:last-child", /Julio de 2025/

      assert_select "#requieren-atencion li[data-aviso=vence]", 3
      assert_select "#requieren-atencion li[data-aviso=sin_suscripcion]", text: /#{empresas[:sin_control].nombre_visible}/
      assert_select "#requieren-atencion li[data-aviso=saldo_implementacion]", text: /L 3,000\.00/
      assert_select "#requieren-atencion a[href='#{new_plataforma_empresa_admin_path(empresas[:b])}']"
    end
  end

  test "la lista de empresas: tiendas, usuarios activos, plan, estado, vence, mensual, implementación y último pago" do
    travel_to Time.zone.local(2026, 6, 15, 12) do
      crear_datos_del_panel!
      iniciar_sesion(usuarios(:plataforma))
      get plataforma_empresas_path

      assert_response :success
      fila = css_select("#empresas-plataforma tbody tr").find { |tr| tr.text.include?("Pulpería La Principal") }
      assert_equal [ "2", "5" ], [ fila.at_css("[data-conteo=tiendas]").text, fila.at_css("[data-conteo=usuarios]").text ]
      [ "Pro", "Total", "Activa", "30/07/2026", "US$ 75.95", "L 8,000.00", "L 5,000.00", "L 3,000.00", "10/06/2026" ].each do |texto|
        assert_includes fila.text, texto
      end
      assert_select "a[href='#{new_plataforma_empresa_path}']", "+ Nueva empresa"
    end
  end

  test "filtra la lista por estado (GET); un estado desconocido muestra todas" do
    travel_to Time.zone.local(2026, 6, 15, 12) do
      empresas = crear_datos_del_panel!
      iniciar_sesion(usuarios(:plataforma))

      get plataforma_empresas_path(estado: "sin_control")
      assert_select "#empresas-plataforma tbody tr", 1
      assert_select "#empresas-plataforma", /#{empresas[:sin_control].razon_social}/
      assert_select "#filtro-estado a[aria-current=page]", /Sin control/

      get plataforma_empresas_path(estado: "por_vencer")
      assert_select "#empresas-plataforma tbody tr", 1
      assert_select "#empresas-plataforma", /Ferretería La Segunda/

      get plataforma_empresas_path(estado: "<script>")
      assert_response :success
      assert_select "#empresas-plataforma tbody tr", Empresa.count
    end
  end

  test "panel y lista sin N+1: las consultas no crecen con la cantidad de empresas" do
    travel_to Time.zone.local(2026, 6, 15, 12) do
      crear_datos_del_panel!
      iniciar_sesion(usuarios(:plataforma))
      rutas = [ plataforma_root_path, plataforma_empresas_path ]
      rutas.each { |ruta| get ruta } # descarta lo que se carga una sola vez
      pocas = rutas.map { |ruta| consultas_de(ruta) }

      5.times { |i| empresa_completa!(i) }
      muchas = rutas.map { |ruta| consultas_de(ruta) }

      assert_equal pocas, muchas, "con 5 empresas más (cada una con tienda, usuario y pagos) cambió el número de consultas"
      assert_select "#empresas-plataforma tbody tr", Empresa.count
    end
  end

  test "Resumen de la empresa: pestañas, tiendas con plan y módulos, conteos y aplicar el plan" do
    iniciar_sesion(usuarios(:plataforma))
    get plataforma_empresa_path(empresas(:principal))

    assert_response :success
    assert_select "#pestanas-empresa a[aria-current=page]", "Resumen"
    assert_select "a[href='#{plataforma_empresas_path}']", "← Todas las empresas"
    assert_select "#resumen-tiendas", /2/
    assert_select "#resumen-usuarios", /5/
    assert_select "#resumen-suscripcion", /Sin control/
    assert_select "#resumen-suscripcion a[href='#{plataforma_empresa_suscripcion_path(empresas(:principal))}']"
    assert_select "#resumen-implementacion a[href='#{plataforma_empresa_implementacion_path(empresas(:principal))}']"
    assert_select "#tiendas-plataforma", /Tienda Norte.*Pro.*Inventario/m
    assert_select "#form-aplicar-plan[action='#{plataforma_empresa_aplicar_plan_path(empresas(:principal))}'] select[name=plan]"
  end

  test "aplicar el plan pone el plan y sus módulos a todas las tiendas de la empresa, y nada a otra empresa" do
    sin_tenant { tiendas(:norte).update!(modulos: { "inventario" => true, "otro" => true }) }
    iniciar_sesion(usuarios(:plataforma))

    patch plataforma_empresa_aplicar_plan_path(empresas(:principal)), params: { plan: "basico" }
    assert_redirected_to plataforma_empresa_path(empresas(:principal))
    assert_match "Plan Básico aplicado a 2 tiendas", flash[:notice]
    sin_tenant do
      assert_equal [ "basico", { "inventario" => false, "reportes" => false } ], tiendas(:centro).reload.values_at(:plan, :modulos)
      assert_equal [ "basico", { "inventario" => false, "otro" => true, "reportes" => false } ], tiendas(:norte).reload.values_at(:plan, :modulos),
                   "conserva las llaves que no son de MODULOS"
    end

    patch plataforma_empresa_aplicar_plan_path(empresas(:principal)), params: { plan: "pro" }
    sin_tenant do
      assert_equal [ %w[pro pro], [ %w[inventario], %w[inventario] ] ],
                   [ [ tiendas(:centro).reload.plan, tiendas(:norte).reload.plan ], [ tiendas(:centro).modulos_activos, tiendas(:norte).modulos_activos ] ]
      assert_equal [ "basico", {} ], tiendas(:segunda).reload.values_at(:plan, :modulos), "la otra empresa no cambia"
    end

    patch plataforma_empresa_aplicar_plan_path(empresas(:principal)), params: { plan: "oro" }
    assert_redirected_to plataforma_empresa_path(empresas(:principal))
    assert_equal "Escoja un plan válido.", flash[:alert]
    assert_equal "pro", sin_tenant { tiendas(:centro).reload.plan }
  end

  test "editar tienda: el plan marca sus módulos con Stimulus, y sin JavaScript se guarda lo marcado a mano" do
    iniciar_sesion(usuarios(:plataforma))
    get edit_plataforma_empresa_tienda_path(empresas(:principal), tiendas(:norte))

    assert_response :success
    contenedor = css_select("#modulos-por-plan[data-controller='plataforma--modulos-plan']").sole
    assert_equal "change->plataforma--modulos-plan#cambiar", contenedor["data-action"]
    assert_equal Tienda::Administracion::MODULOS_POR_PLAN, JSON.parse(contenedor["data-plataforma--modulos-plan-modulos-value"])
    assert_select "#modulos-por-plan select[name='tienda[plan]']"
    assert_select "#modulos-por-plan input[type=checkbox][name='tienda[modulos_activos][]']", Tienda::Administracion::MODULOS.size

    # Sin JavaScript nada marca los módulos: el servidor guarda lo que llegó, aunque no sea lo sugerido del plan.
    patch plataforma_empresa_tienda_path(empresas(:principal), tiendas(:norte)), params: { tienda: { plan: "total", modulos_activos: [ "" ] } }
    assert_redirected_to plataforma_empresa_path(empresas(:principal))
    assert_equal [ "total", [] ], sin_tenant { [ tiendas(:norte).reload.plan, tiendas(:norte).modulos_activos ] }
  end

  test "editar tienda: solo la consola plataforma ve los checkboxes de módulos (el formulario del admin no muestra ninguno)" do
    iniciar_sesion(usuarios(:plataforma))
    get edit_plataforma_empresa_tienda_path(empresas(:principal), tiendas(:centro))
    assert_response :success
    assert_select "#tienda_modulo_inventario"
    assert_select "#tienda_modulo_demo", count: 0, text: nil # el modo demo de la caja se quitó (22 de diciembre de 2026)

    cerrar_sesion
    iniciar_sesion(usuarios(:admin))
    get edit_admin_tienda_path(tiendas(:centro))
    assert_response :success
    assert_select "#tienda_modulo_inventario", count: 0
  end

  test "pestaña Usuarios: todas las membresías con rol, tienda, activa y último acceso en hora de Honduras" do
    usuarios(:supervisor).update_column(:ultimo_acceso_at, Time.utc(2026, 12, 9, 2, 30)) # 8 de diciembre, 20:30 en Honduras
    iniciar_sesion(usuarios(:plataforma))
    get plataforma_empresa_usuarios_path(empresas(:principal))

    assert_response :success
    assert_select "#pestanas-empresa a[aria-current=page]", "Usuarios"
    assert_select "#usuarios-plataforma tbody tr", 7
    fila = ->(nombre) { css_select("#usuarios-plataforma tbody tr").find { |tr| tr.text.include?(nombre) }.text.squish }
    assert_match(/Sergio Supervisor supervisor@principal.test Supervisor Tienda Centro Activa 08\/12\/2026 20:30/, fila.("Sergio Supervisor"))
    assert_match(/Ana Admin .* Todas Activa Nunca/, fila.("Ana Admin"))
    assert_match(/Iván Inactivo .* Inactiva Nunca/, fila.("Iván Inactivo"))
    assert_match(/Delia Desactivada .* Usuario desactivado/, fila.("Delia Desactivada"))
    assert_respuesta_aislada(usuarios(:cajero_segunda).email, usuarios(:cajero_segunda).nombre)
  end

  test "último acceso: se anota al entrar y en los requests, como máximo una vez cada 5 minutos" do
    usuario = usuarios(:cajero)
    inicio = Time.zone.local(2026, 12, 9, 10)
    travel_to(inicio) { iniciar_sesion(usuario) }
    assert_equal inicio, usuario.reload.ultimo_acceso_at

    travel_to(inicio + 4.minutes) { get root_path }
    assert_equal inicio, usuario.reload.ultimo_acceso_at, "no se reescribe antes de 5 minutos"

    travel_to(inicio + 6.minutes) { get root_path }
    assert_equal inicio + 6.minutes, usuario.reload.ultimo_acceso_at

    travel_to(inicio + 7.minutes) do
      assert_no_queries_match(/UPDATE "usuarios"/) { get root_path }
    end
    assert_equal inicio + 6.minutes, usuario.reload.ultimo_acceso_at
  end

  test "último acceso: si la base no puede escribir, el request sigue" do
    iniciar_sesion(usuarios(:cajero))
    travel 10.minutes
    Usuario.define_method(:update_column) { |*| raise ActiveRecord::StatementInvalid, "database is locked" }
    get root_path
    assert_response :success
  ensure
    Usuario.remove_method(:update_column) if Usuario.instance_methods(false).include?(:update_column)
  end

  private
    def consultas_de(ruta)
      consultas = []
      contar = lambda do |*, datos|
        consultas << datos[:sql] unless datos[:name].in?([ "SCHEMA", "TRANSACTION" ]) # también las del caché de consultas
      end
      ActiveSupport::Notifications.subscribed(contar, "sql.active_record") { get ruta }
      assert_response :success
      consultas.size
    end

    def empresa_completa!(i)
      empresa = Empresa.create!(razon_social: "Empresa extra #{i}, S. A.")
      con_tenant(empresa) { Tienda.create!(nombre: "Tienda #{i}", establecimiento: "000", plan: "pro") }
      usuario = Usuario.create!(nombre: "Usuario #{i}", email: "usuario#{i}@extra.test", password: "clave-segura-#{i}")
      Membresia.create!(usuario: usuario, empresa: empresa, rol: "admin")
      suscripcion = Suscripcion.create!(empresa: empresa, pagado_hasta: HOY + i, monto_mensual_centavos: 1_000,
                                        implementacion_centavos: 50_000)
      pago_suscripcion!(suscripcion, HOY - i, 1_000)
      abono!(suscripcion, HOY - i, 10_000)
    end
end
