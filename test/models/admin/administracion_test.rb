require "test_helper"

# Concerns del frente admin (Empresa/Tienda/Caja/CaiRango/Membresia::Administracion), Admin::AltaMembresia
# y las políticas de la administración (Membresia no es tenant: su aislamiento lo hace la política).
class Admin::AdministracionTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  test "estado de cada rango CAI según su serie y su fecha" do
    con_tenant(empresas(:principal)) do
      assert_equal :vigente, cai_rangos(:caja1_factura).estado_administracion(0)
      assert_equal :agotado, cai_rangos(:caja1_factura).estado_administracion(5000)
      assert_equal :por_vencer, cai_rangos(:caja1_factura).estado_administracion(4600)
      assert_equal :por_vencer, cai_rangos(:caja2_factura).estado_administracion(0)
      assert_equal :vencido, cai_rangos(:caja_norte_vencido).estado_administracion(0)
      assert_equal :vigente, cai_rangos(:caja1_factura).estado_administracion
      cai_rangos(:caja1_factura).update!(activo: false)
      assert_equal :inactivo, cai_rangos(:caja1_factura).estado_administracion(0)
    end
  end

  test "el rango se valida con invoicehn y con su caja" do
    con_tenant(empresas(:principal)) do
      rango = CaiRango.new(caja: cajas(:caja1), cai: "  ABC-123  ", tipo_documento: "nota_credito", rango_inicial: 501,
                           rango_final: 600, fecha_limite: Date.current + 10)
      assert rango.valid?(:administracion), rango.errors.full_messages.to_sentence
      assert_equal "ABC-123", rango.cai
      assert_equal "000-001-06-00000501 al 000-001-06-00000600", rango.autorizacion_invoicehn.range_label

      rango.rango_inicial = 400
      refute rango.valid?(:administracion)
      assert_includes rango.errors[:rango_inicial].join, "traslapa"

      rango.assign_attributes(rango_inicial: 501, caja: cajas(:caja_segunda))
      refute rango.valid?(:administracion)
      assert rango.errors.key?(:caja)
    end
  end

  test "módulos de la tienda como booleanos reales" do
    tienda = sin_tenant { tiendas(:segunda) }
    tienda.modulos_activos = [ "reportes", "desconocido" ]
    assert_equal({ "inventario" => false, "reportes" => true, "demo" => false }, tienda.modulos)
    assert_equal [ "reportes" ], tienda.modulos_activos
  end

  test "demo es un módulo que se activa y desactiva sin migración" do
    assert_includes Tienda::Administracion::MODULOS, "demo"
    assert Tienda::Administracion::MODULOS_POR_PLAN.values.none? { |mods| mods.include?("demo") },
           "ningún plan lo sugiere: se activa solo a mano desde la consola"

    tienda = sin_tenant { tiendas(:centro) }
    tienda.modulos_activos = [ "demo" ]
    assert tienda.modulo?(:demo)
    tienda.modulos_activos = []
    refute tienda.modulo?(:demo)
  end

  test "demo_activo?: la llave demo ausente significa activo por defecto" do
    sin_tenant do
      tienda = tiendas(:centro)

      tienda.update!(modulos: { "inventario" => true })
      assert tienda.demo_activo?, "llave ausente → activo por defecto (entrenamiento)"

      tienda.update!(modulos: { "demo" => false })
      refute tienda.demo_activo?, "la consola plataforma lo apaga explícitamente"

      tienda.update!(modulos: { "demo" => true })
      assert tienda.demo_activo?
    end
  end

  test "faltantes del emisor según invoicehn" do
    assert_empty empresas(:principal).faltantes_emisor
    empresa = Empresa.new(razon_social: "Solo Razón")
    assert_includes empresa.faltantes_emisor, "RTN de 14 dígitos (Art. 10 num. 1 lit. a)"
    assert_includes empresa.faltantes_emisor, "correo electrónico (Art. 10 num. 1 lit. f)"
    refute empresa.emisor_completo?
  end

  test "AltaMembresia: correo nuevo crea usuario y le manda la invitación (no el reset); existente solo la membresía" do
    alta = Admin::AltaMembresia.new(empresa: empresas(:secundaria), email: "NUEVO@x.test", nombre: "Nuevo", rol: "bodeguero",
                                    invitado_por: usuarios(:dueno))
    freeze_time do
      assert_enqueued_email_with InvitacionesMailer, :bienvenida,
                                 args: ->(args) { args.first.email == "nuevo@x.test" && args.second == empresas(:secundaria) && args.third == usuarios(:dueno) } do
        assert alta.guardar, alta.errors.full_messages.to_sentence
      end
      assert_equal Time.current, alta.usuario.invitado_at, "anota invitado_at (límite de reenvío)"
    end
    assert_enqueued_emails 1 # solo la bienvenida: ya no sale PasswordsMailer.reset
    assert alta.usuario_nuevo?
    assert alta.usuario.pendiente_de_invitacion?, "la cuenta nueva queda Pendiente hasta crear su contraseña"
    assert_equal "nuevo@x.test", alta.usuario.email
    assert_match "Le enviamos a nuevo@x.test el enlace", alta.aviso("se agregó a la empresa")
    assert_match "vence en 72 horas", alta.aviso("se agregó a la empresa")

    assert_raises(ActiveModel::UnknownAttributeError, "quien da de alta no escoge la contraseña") do
      Admin::AltaMembresia.new(empresa: empresas(:secundaria), email: "otro@x.test", nombre: "Otro", password: "clave-segura-1")
    end

    digest = usuarios(:admin).password_digest
    alta = Admin::AltaMembresia.new(empresa: empresas(:secundaria), email: usuarios(:admin).email, rol: "cajero",
                                    invitado_por: usuarios(:dueno))
    assert_enqueued_email_with InvitacionesMailer, :agregado, args: [ usuarios(:admin), empresas(:secundaria), usuarios(:dueno) ] do
      assert alta.guardar, alta.errors.full_messages.to_sentence
    end
    refute alta.usuario_nuevo?
    refute alta.invitacion_enviada?
    assert_equal digest, usuarios(:admin).reload.password_digest
    assert_match "no se cambió", alta.aviso("se agregó a la empresa")

    alta = Admin::AltaMembresia.new(empresa: empresas(:secundaria), email: usuarios(:admin).email, rol: "cajero")
    refute alta.guardar
    assert alta.errors.key?(:email)

    refute Admin::AltaMembresia.new(empresa: empresas(:secundaria), email: "a@b.test", nombre: "A", rol: "gerente").guardar
  end

  test "políticas: el Scope de membresías no ve otras empresas y el admin no se toca a sí mismo" do
    admin = membresias(:admin)
    visibles = MembresiaPolicy::Scope.new(admin, Membresia).resolve
    assert_includes visibles, membresias(:cajero)
    assert visibles.all? { |m| m.empresa_id == empresas(:principal).id }
    assert_empty visibles.where(id: membresias(:cajero_segunda).id)

    refute MembresiaPolicy.new(admin, membresias(:cajero_segunda)).update?
    refute MembresiaPolicy.new(admin, admin).update?
    assert MembresiaPolicy.new(admin, membresias(:cajero)).update?
    refute MembresiaPolicy.new(membresias(:supervisor), membresias(:cajero)).update?

    refute EmpresaPolicy.new(admin, empresas(:secundaria)).update?
    assert EmpresaPolicy.new(admin, empresas(:principal)).update?
  end

  test "políticas: cada rol frente a la administración y la plataforma" do
    con_tenant(empresas(:principal)) do
      %i[supervisor cajero bodeguero].each do |rol|
        m = membresias(rol)
        [ MembresiaPolicy.new(m, Membresia), TiendaPolicy.new(m, Tienda), CajaPolicy.new(m, Caja), CaiRangoPolicy.new(m, CaiRango) ].each do |politica|
          refute politica.index?, "#{rol} / #{politica.class}"
          refute politica.create?, "#{rol} / #{politica.class}"
        end
        refute EmpresaPolicy.new(m, empresas(:principal)).show?
      end
      assert TiendaPolicy.new(membresias(:admin), Tienda).create?
    end
  end

  test "aislamiento: los modelos que administra el frente no ven otra empresa" do
    assert_aislado(Tienda, propia: empresas(:principal), ajena: empresas(:secundaria))
    assert_aislado(Caja, propia: empresas(:principal), ajena: empresas(:secundaria))
    assert_aislado(CaiRango, propia: empresas(:principal), ajena: empresas(:secundaria))
  end
end
