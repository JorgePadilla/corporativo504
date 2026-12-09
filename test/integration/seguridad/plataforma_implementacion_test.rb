require "test_helper"

# La pestaña "Implementación" de la consola plataforma es solo del usuario plataforma. Cada rol de empresa recibe 403 en
# cada ruta, con un id de empresa que existe y con uno que no (no puede enumerar las empresas), y no cambia nada.
class SeguridadPlataformaImplementacionTest < ActionDispatch::IntegrationTest
  ROLES = %i[admin supervisor cajero bodeguero dueno].freeze

  setup do
    @suscripcion = Suscripcion.create!(empresa: empresas(:secundaria), prueba_hasta: Date.current + 14,
                                       implementacion_centavos: 800_000)
  end

  def solicitudes(empresa_id)
    abono = { abono: { monto: "100.00", metodo: "efectivo", pagado_el: Date.current.iso8601, ultimo_abono_visto: "0" } }
    pactado = { implementacion: { pactado: "1.00", implementacion_notas: "cambiada" } }
    [
      [ :get, plataforma_empresa_implementacion_path(empresa_id), nil ],
      [ :get, edit_plataforma_empresa_implementacion_path(empresa_id), nil ],
      [ :patch, plataforma_empresa_implementacion_path(empresa_id), pactado ],
      [ :put, plataforma_empresa_implementacion_path(empresa_id), pactado ],
      [ :post, plataforma_empresa_implementacion_abonos_path(empresa_id), abono ]
    ]
  end

  test "cada rol de empresa recibe 403 en cada ruta, exista o no la empresa, y no cambia nada" do
    ROLES.each do |rol|
      iniciar_sesion(usuarios(rol))
      [ empresas(:secundaria).id, empresas(:principal).id, 999_999_999 ].each do |empresa_id|
        solicitudes(empresa_id).each do |verbo, ruta, parametros|
          public_send(verbo, ruta, params: parametros)
          assert_response :forbidden, "#{rol}: #{verbo.upcase} #{ruta} debía negarse"
        end
      end
      cerrar_sesion
    end

    assert_equal 0, PagoImplementacion.count
    assert_equal [ 800_000, nil ], @suscripcion.reload.values_at(:implementacion_centavos, :implementacion_notas)
  end

  test "la respuesta 403 es la misma con una empresa que existe y con una que no" do
    iniciar_sesion(usuarios(:admin))
    get plataforma_empresa_implementacion_path(empresas(:secundaria))
    existe = [ response.status, response.body.gsub(/<meta name="csrf-token"[^>]*>/, "") ]
    get plataforma_empresa_implementacion_path(999_999_999)
    no_existe = [ response.status, response.body.gsub(/<meta name="csrf-token"[^>]*>/, "") ]
    assert_equal existe, no_existe
  end

  test "sin sesión no entra: lleva al inicio de sesión" do
    get plataforma_empresa_implementacion_path(empresas(:secundaria))
    assert_redirected_to new_session_path
    post plataforma_empresa_implementacion_abonos_path(empresas(:secundaria)), params: { abono: { monto: "1" } }
    assert_redirected_to new_session_path
    assert_equal 0, PagoImplementacion.count
  end
end
