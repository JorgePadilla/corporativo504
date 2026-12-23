require "test_helper"

# Matriz de permisos (docs/DECISIONES.md): reportes y cifras de ventas solo admin y supervisor; SAR solo admin.
# Criterio de Roles (parte de reportes): "Un cajero intenta ver reportes → Acceso denegado".
class Reportes::AccesoTest < ActionDispatch::IntegrationTest
  RUTAS_DE_REPORTES = lambda do |prueba|
    [ prueba.reportes_root_path,
      prueba.reportes_cierre_path(periodo: "semana"),
      prueba.reportes_cierre_path(format: :xlsx),
      prueba.reportes_cierre_path(format: :pdf),
      prueba.reportes_diferencias_path,
      prueba.reportes_diferencias_path(format: :xlsx),
      prueba.reportes_diferencias_path(format: :pdf) ]
  end

  test "el cajero no ve reportes ni sus exportaciones" do
    iniciar_sesion(usuarios(:cajero))
    RUTAS_DE_REPORTES.(self).each do |ruta|
      get ruta
      assert_response :forbidden, "el cajero entró a #{ruta}"
    end
    get reportes_root_path
    assert_select "h2", "Acceso denegado"
  end

  test "el bodeguero no ve reportes ni sus exportaciones" do
    iniciar_sesion(usuarios(:bodeguero))
    RUTAS_DE_REPORTES.(self).each do |ruta|
      get ruta
      assert_response :forbidden, "el bodeguero entró a #{ruta}"
    end
  end

  test "admin y supervisor ven los reportes; el menú del SAR solo lo ve el admin" do
    iniciar_sesion(usuarios(:supervisor))
    RUTAS_DE_REPORTES.(self).each do |ruta|
      get ruta
      assert_response :success, "el supervisor no pudo entrar a #{ruta}"
    end
    get reportes_root_path
    assert_select "nav a[href=?]", reportes_sar_root_path, count: 0
    get reportes_sar_root_path
    assert_response :forbidden

    iniciar_sesion(usuarios(:admin))
    get reportes_root_path
    assert_select "nav a[href=?]", reportes_sar_root_path
    get reportes_sar_root_path
    assert_response :success
  end

  test "el menú de reportes no aparece para cajero ni bodeguero" do
    %i[cajero bodeguero].each do |usuario|
      iniciar_sesion(usuarios(usuario))
      get root_path
      assert_select "nav a[href=?]", reportes_root_path, count: 0
      cerrar_sesion
    end
  end

  test "las políticas siguen la matriz de permisos" do
    {
      Reportes::CierrePolicy => %w[admin supervisor contador],
      Reportes::DiferenciasPolicy => %w[admin supervisor contador],
      Reportes::SarPolicy => %w[admin contador]
    }.each do |politica, roles|
      Permisos::TODOS.each do |rol|
        membresia = Membresia.new(rol: rol, empresa: empresas(:principal)) # Tienda Centro: plan Total, con reportes
        assert_equal roles.include?(rol), politica.new(membresia, nil).show?, "#{politica} para #{rol}"
      end
      refute politica.new(nil, nil).show?, "#{politica} sin membresía"
    end
  end

  test "una fecha o un periodo inválidos caen en el día de hoy" do
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path(periodo: "anio", fecha: "no-es-fecha")

    assert_response :success
    assert_select "h1", "Cierre diario"
  end
end
