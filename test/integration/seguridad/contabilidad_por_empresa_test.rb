require "test_helper"

# Contabilidad es un módulo de la EMPRESA (docs/DECISIONES.md, 23 de diciembre de 2026): sin activarlo nadie ve el menú
# ni las páginas; activado, solo admin y contador. El contador no vende ni opera caja.
class SeguridadContabilidadPorEmpresaTest < ActionDispatch::IntegrationTest
  test "sin el módulo: el admin no ve el menú y la página da 403" do
    assert_nil empresas(:principal).contabilidad_desde
    iniciar_sesion(usuarios(:admin))

    get contabilidad_root_path
    assert_response :forbidden
    get root_path
    assert_select "nav a[href=?]", contabilidad_root_path, count: 0
  end

  test "activado: admin entra y ve el menú; supervisor, cajero y bodeguero no" do
    activar_contabilidad!(empresas(:principal))

    iniciar_sesion(usuarios(:admin))
    get contabilidad_root_path
    assert_response :success
    assert_select "nav a[href=?]", contabilidad_root_path
    cerrar_sesion

    %i[supervisor cajero bodeguero].each do |usuario|
      iniciar_sesion(usuarios(usuario))
      get contabilidad_root_path
      assert_response :forbidden, usuario
      get root_path
      assert_select "nav a[href=?]", contabilidad_root_path, { count: 0 }, usuario
      cerrar_sesion
    end
  end

  test "activado en una empresa no abre la contabilidad de otra" do
    activar_contabilidad!(empresas(:principal))
    membresias(:cajero_segunda).update!(rol: "admin")
    iniciar_sesion(usuarios(:cajero_segunda))

    get contabilidad_root_path
    assert_response :forbidden
  end

  test "pausada: los libros se siguen viendo, en solo lectura" do
    activar_contabilidad!(empresas(:principal)).update!(contabilidad_pausada_at: Time.current)
    iniciar_sesion(usuarios(:admin))

    get contabilidad_root_path
    assert_response :success
    assert_select "#estado-contabilidad", text: /solo lectura/
  end

  test "el contador entra a contabilidad, ve facturas y reportes, pero no vende ni opera caja" do
    activar_contabilidad!(empresas(:principal))
    iniciar_sesion(crear_contador!(empresas(:principal)))

    get contabilidad_root_path
    assert_response :success
    get root_path
    assert_select "nav a[href=?]", contabilidad_root_path
    assert_select "nav a[href=?]", pos_root_path, count: 0

    [ pos_root_path, pos_venta_path(cajas(:caja1)), caja_root_path, new_admin_membresia_path ].each do |ruta|
      get ruta
      assert_response :forbidden, ruta
    end
    get reportes_cierre_path
    assert_response :success
  end

  test "el contador solo existe con el módulo y ve todas las tiendas" do
    empresa = empresas(:principal)
    membresia = Membresia.new(usuario: usuarios(:dueno), empresa: empresas(:secundaria), rol: "contador")
    refute membresia.valid?
    assert_includes membresia.errors[:rol].join, "contabilidad"

    activar_contabilidad!(empresa)
    usuario = Usuario.create!(nombre: "Otro Contador", email: "otro-contador@principal.test", password: SesionHelper::CLAVE)
    limitado = Membresia.new(usuario: usuario, empresa: empresa, rol: "contador", tienda: tiendas(:centro))
    refute limitado.valid?
    assert limitado.errors[:tienda_id].any?
    limitado.tienda = nil
    assert limitado.valid?
  end

  test "la administración ofrece el rol contador solo si la empresa tiene contabilidad" do
    iniciar_sesion(usuarios(:admin))
    get new_admin_membresia_path
    assert_select "select[name='membresia[rol]'] option[value=contador]", count: 0

    post admin_membresias_path, params: { membresia: { email: "nuevo-contador@principal.test", nombre: "Nuevo", rol: "contador" } }
    assert_response :unprocessable_content
    assert_nil Usuario.find_by(email: "nuevo-contador@principal.test")

    activar_contabilidad!(empresas(:principal))
    get new_admin_membresia_path
    assert_select "select[name='membresia[rol]'] option[value=contador]", text: "Contador"
    post admin_membresias_path, params: { membresia: { email: "nuevo-contador@principal.test", nombre: "Nuevo", rol: "contador" } }
    assert_response :redirect
    assert Membresia.exists?(usuario: Usuario.find_by(email: "nuevo-contador@principal.test"), rol: "contador")
  end
end
