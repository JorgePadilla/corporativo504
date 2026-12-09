require "application_system_test_case"

# Consola plataforma, editar tienda (frente plataforma-panel): al escoger el plan se marcan solos sus módulos
# (Stimulus plataforma--modulos-plan, MODULOS_POR_PLAN) y se pueden ajustar a mano antes de guardar.
class Plataforma::ModulosPlanTest < ApplicationSystemTestCase
  test "el plan marca sus módulos y se ajustan a mano" do
    iniciar_sesion(usuarios(:plataforma))
    visit edit_plataforma_empresa_tienda_path(empresas(:principal), tiendas(:norte))

    select "Total", from: "Plan"
    assert_checked_field "tienda_modulo_inventario"
    assert_checked_field "tienda_modulo_reportes"

    select "Básico", from: "Plan"
    assert_no_checked_field "tienda_modulo_inventario"
    assert_no_checked_field "tienda_modulo_reportes"

    select "Pro", from: "Plan"
    assert_checked_field "tienda_modulo_inventario"
    assert_no_checked_field "tienda_modulo_reportes"

    check "tienda_modulo_reportes" # a mano, fuera de lo sugerido
    click_on "Guardar tienda"
    assert_text "Tienda Tienda Norte actualizada."
    assert_equal [ "pro", %w[inventario reportes] ], sin_tenant { [ tiendas(:norte).reload.plan, tiendas(:norte).modulos_activos ] }
  end
end
