require "test_helper"

# Usuarios y membresías de la empresa activa (frente admin).
class Admin::MembresiasTest < ActionDispatch::IntegrationTest
  setup { iniciar_sesion(usuarios(:admin)) }

  test "lista solo las membresías de la empresa activa" do
    get admin_membresias_path

    assert_response :success
    assert_select "#membresias", /María Cajera/
    assert_select "#membresias", /Bruno Bodeguero/
    assert_respuesta_aislada(usuarios(:cajero_segunda).nombre, usuarios(:cajero_segunda).email)
  end

  test "crea un usuario nuevo con contraseña, rol y tienda" do
    assert_difference -> { Usuario.count } => 1, -> { Membresia.count } => 1 do
      post admin_membresias_path, params: { membresia: { email: " Nueva@Principal.test ", nombre: "Nora Nueva",
                                                         password: "clave-segura-1", rol: "supervisor", tienda_id: tiendas(:norte).id } }
    end
    assert_redirected_to admin_membresias_path
    assert_equal "Usuario Nora Nueva creado.", flash[:notice]

    usuario = Usuario.find_by!(email: "nueva@principal.test")
    membresia = usuario.membresias.sole
    assert_equal [ empresas(:principal).id, "supervisor", tiendas(:norte).id, true ],
                 [ membresia.empresa_id, membresia.rol, membresia.tienda_id, membresia.activa ]
    assert usuario.authenticate("clave-segura-1")

    cerrar_sesion
    post session_path, params: { email: "nueva@principal.test", password: "clave-segura-1" }
    follow_redirect!
    assert_response :success
    assert_select "#empresa-activa", empresas(:principal).nombre_visible
  end

  test "un correo existente solo recibe la membresía: su nombre y su contraseña no cambian" do
    otro = usuarios(:cajero_segunda)
    digest = otro.password_digest

    assert_no_difference -> { Usuario.count } do
      assert_difference -> { Membresia.count } => 1 do
        post admin_membresias_path, params: { membresia: { email: otro.email.upcase, nombre: "Otro Nombre",
                                                           password: "clave-de-ataque", rol: "cajero", tienda_id: "" } }
      end
    end
    assert_redirected_to admin_membresias_path
    assert_match "ya tenía cuenta", flash[:notice]

    otro.reload
    assert_equal digest, otro.password_digest
    assert_equal "Carla Cajera Segunda", otro.nombre
    assert otro.membresias.exists?(empresa: empresas(:principal), rol: "cajero", tienda_id: nil)
    assert otro.membresias.exists?(empresa: empresas(:secundaria)), "conserva su otra empresa"
  end

  test "un correo nuevo sin contraseña o con contraseña corta no se guarda" do
    assert_no_difference [ "Usuario.count", "Membresia.count" ] do
      post admin_membresias_path, params: { membresia: { email: "sin-clave@principal.test", nombre: "Sin Clave", password: "", rol: "cajero" } }
    end
    assert_response :unprocessable_content
    assert_select "#errores", /Contraseña/

    post admin_membresias_path, params: { membresia: { email: "corta@principal.test", nombre: "Corta", password: "corta", rol: "cajero" } }
    assert_response :unprocessable_content
    refute Usuario.exists?(email: "corta@principal.test")
  end

  test "no duplica la membresía de alguien que ya está en la empresa" do
    assert_no_difference -> { Membresia.count } do
      post admin_membresias_path, params: { membresia: { email: usuarios(:cajero).email, rol: "admin" } }
    end
    assert_response :unprocessable_content
    assert_select "#errores", /ya tiene una membresía/
    assert_equal "cajero", membresias(:cajero).reload.rol
  end

  test "no asigna una tienda de otra empresa" do
    assert_no_difference [ "Usuario.count", "Membresia.count" ] do
      post admin_membresias_path, params: { membresia: { email: "t@principal.test", nombre: "T", password: "clave-segura-1",
                                                         rol: "cajero", tienda_id: tiendas(:segunda).id } }
    end
    assert_response :unprocessable_content
  end

  test "cambia rol y tienda, y activa o desactiva la membresía (no el usuario)" do
    patch admin_membresia_path(membresias(:cajero)), params: { membresia: { rol: "supervisor", tienda_id: tiendas(:norte).id } }
    assert_redirected_to admin_membresias_path
    assert_equal [ "supervisor", tiendas(:norte).id ], membresias(:cajero).reload.values_at(:rol, :tienda_id)

    patch estado_admin_membresia_path(membresias(:cajero))
    assert_redirected_to admin_membresias_path
    refute membresias(:cajero).reload.activa
    assert usuarios(:cajero).reload.activo, "el usuario global sigue activo"

    patch estado_admin_membresia_path(membresias(:cajero))
    assert membresias(:cajero).reload.activa
  end

  test "la membresía desactivada ya no entra a la empresa" do
    patch estado_admin_membresia_path(membresias(:bodeguero))
    cerrar_sesion

    iniciar_sesion(usuarios(:bodeguero))
    get root_path
    assert_redirected_to sin_acceso_path
  end

  test "el admin no puede cambiar ni desactivar su propia membresía" do
    propia = membresias(:admin)

    get edit_admin_membresia_path(propia)
    assert_response :forbidden
    patch admin_membresia_path(propia), params: { membresia: { rol: "cajero" } }
    assert_response :forbidden
    patch estado_admin_membresia_path(propia)
    assert_response :forbidden
    assert_equal [ "admin", true ], propia.reload.values_at(:rol, :activa)
  end

  test "una membresía de otra empresa no se ve ni se cambia (404)" do
    ajena = membresias(:cajero_segunda)

    get edit_admin_membresia_path(ajena)
    assert_response :not_found
    patch admin_membresia_path(ajena), params: { membresia: { rol: "admin" } }
    assert_response :not_found
    patch estado_admin_membresia_path(ajena)
    assert_response :not_found
    assert_equal [ "cajero", true ], ajena.reload.values_at(:rol, :activa)
  end

  test "un admin limitado a una tienda solo ve y asigna su tienda" do
    membresias(:dueno_principal).update!(tienda: tiendas(:centro))
    cerrar_sesion
    iniciar_sesion(usuarios(:dueno), empresa: empresas(:principal))

    get admin_membresias_path
    assert_select "#membresias", /María Cajera/       # cajero de la Tienda Centro
    assert_respuesta_aislada(usuarios(:bodeguero).nombre) # todas las tiendas: fuera de su alcance

    post admin_membresias_path, params: { membresia: { email: "n@principal.test", nombre: "N", password: "clave-segura-1",
                                                       rol: "cajero", tienda_id: tiendas(:norte).id } }
    assert_response :unprocessable_content
    post admin_membresias_path, params: { membresia: { email: "n@principal.test", nombre: "N", password: "clave-segura-1",
                                                       rol: "cajero", tienda_id: "" } }
    assert_response :unprocessable_content
    refute Usuario.exists?(email: "n@principal.test")

    get edit_admin_membresia_path(membresias(:bodeguero))
    assert_response :not_found
  end

  test "al editar una membresía de una tienda inactiva la conserva (no cae en todas las tiendas)" do
    membresias(:cajero).update!(tienda: tiendas(:norte))
    sin_tenant { tiendas(:norte).update!(activa: false) }

    get edit_admin_membresia_path(membresias(:cajero))
    assert_response :success
    assert_select "select#membresia_tienda_id option[selected][value=?]", tiendas(:norte).id.to_s

    patch admin_membresia_path(membresias(:cajero)), params: { membresia: { rol: "supervisor" } }
    assert_redirected_to admin_membresias_path
    assert_equal [ "supervisor", tiendas(:norte).id ], membresias(:cajero).reload.values_at(:rol, :tienda_id)
  end
end
