require "test_helper"

# Frente plataforma-panel: ningún rol de empresa entra al panel, la lista, el Resumen, los Usuarios, aplicar el plan ni
# editar una tienda desde la consola. 403 tanto con una empresa que existe (la propia o la ajena) como con una que no:
# no se puede enumerar las empresas del SaaS.
class SeguridadPlataformaPanelRolesTest < ActionDispatch::IntegrationTest
  NO_EXISTE = 999_999_999

  def solicitudes(empresa_id, tienda_id)
    [
      [ :get, plataforma_root_path ],
      [ :get, plataforma_empresas_path ],
      [ :get, plataforma_empresas_path(estado: "vencida") ],
      [ :get, plataforma_empresa_path(empresa_id) ],
      [ :get, plataforma_empresa_usuarios_path(empresa_id) ],
      [ :patch, plataforma_empresa_aplicar_plan_path(empresa_id), { plan: "total" } ],
      [ :get, edit_plataforma_empresa_tienda_path(empresa_id, tienda_id) ]
    ]
  end

  test "cada rol de empresa recibe 403 en cada ruta del frente, exista o no la empresa, y nada cambia" do
    planes = -> { sin_tenant { Tienda.order(:id).pluck(:plan, :modulos) } }
    antes = planes.call

    { admin: nil, supervisor: nil, cajero: nil, bodeguero: nil, dueno: empresas(:principal) }.each do |rol, empresa|
      iniciar_sesion(usuarios(rol), empresa: empresa)
      get root_path # consume el aviso de un solo uso ("Trabajando en ...") para comparar las páginas de 403

      respuestas = [ [ empresas(:principal).id, tiendas(:centro).id ], [ empresas(:secundaria).id, tiendas(:segunda).id ],
                     [ NO_EXISTE, NO_EXISTE ] ].map do |empresa_id, tienda_id|
        solicitudes(empresa_id, tienda_id).map do |verbo, ruta, parametros|
          public_send(verbo, ruta, params: parametros)
          assert_response :forbidden, "#{rol}: #{verbo.upcase} #{ruta}"
          Nokogiri::HTML(response.body).at_css("main").text.squish
        end
      end
      assert_equal 1, respuestas.uniq.size, "#{rol}: la página de 403 cambia según exista o no la empresa: #{respuestas.uniq.map(&:uniq).inspect}"
      assert_match "Acceso denegado", respuestas.first.first
      cerrar_sesion
    end

    assert_equal antes, planes.call, "aplicar_plan cambió tiendas sin ser plataforma"
  end

  test "sin sesión, las rutas del frente piden entrar" do
    solicitudes(empresas(:principal).id, tiendas(:centro).id).each do |verbo, ruta, parametros|
      public_send(verbo, ruta, params: parametros)
      assert_redirected_to new_session_path, "#{verbo.upcase} #{ruta}"
    end
  end
end
