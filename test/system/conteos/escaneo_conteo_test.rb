require "application_system_test_case"

# Conteo físico con la pistola (llantera): cada lectura teclea el código y Enter; se guarda en el servidor al instante.
class EscaneoConteoSistemaTest < ApplicationSystemTestCase
  include InventarioPruebasHelper

  setup do
    kardex!(bodegas(:centro), productos(:arroz), :compra, 2_000, costo_unit_centavos: 1_700)
    kardex!(bodegas(:centro), productos(:cerveza), :compra, 4_000, costo_unit_centavos: 2_200)
  end

  test "abrir, escanear (también por libra), corregir, cerrar y ver las diferencias" do
    iniciar_sesion(usuarios(:bodeguero))
    visit inventario_conteos_path
    click_on "+ Nuevo conteo", match: :first
    select "Bodega Centro · Tienda Centro", from: "Bodega"
    click_on "Abrir conteo"
    assert_text "Empiece a escanear"
    assert_equal "escanear", page.evaluate_script("document.activeElement.id")

    escanear "7421000000017"
    assert_selector "#mensaje-escaner", text: "Arroz Progreso 1 lb: +1 UND (van 1 UND)"
    escanear "7421000000017"
    escanear "7421000000017"
    assert_selector "#mensaje-escaner", text: "(van 3 UND)"
    assert_selector "#lineas-conteo tr:first-child", text: "Arroz Progreso 1 lb"
    within("#lineas-conteo tr:first-child") { assert_selector "[data-campo=contado]", text: "3 UND" }
    assert_selector "#total-lineas", text: "1"
    assert_no_selector "#sin-lineas"

    # Producto por libra: la cantidad se escribe antes de escanear y el campo se vacía
    fill_in "Cantidad (opcional)", with: "2.5"
    escanear "FRIJOL-LB"
    assert_selector "#mensaje-escaner", text: "Frijol rojo (libra): +2.5 LB"
    assert_field "Cantidad (opcional)", with: ""
    assert_selector "#total-lineas", text: "2"
    assert_equal "escanear", page.evaluate_script("document.activeElement.id")

    # Lo escaneado ya está en el servidor (una tableta que se cae no pierde nada)
    conteo = sin_tenant { ConteoInventario.order(:id).last }
    lineas = sin_tenant { ConteoLinea.where(conteo_inventario_id: conteo.id).to_h { |l| [ l.producto_id, l.contado_milesimas ] } }
    assert_equal({ productos(:arroz).id => 3_000, productos(:frijol).id => 2_500 }, lineas)

    # Corrección manual
    fill_in "Cantidad contada de Arroz Progreso 1 lb", with: "2"
    click_on "Corregir Arroz Progreso 1 lb"
    assert_text "Arroz Progreso 1 lb: corregido a 2 UND"

    accept_confirm { click_on "Cerrar conteo" }
    assert_text "Conteo cerrado"
    within("#diferencias-conteo") do
      assert_text "Cerveza Salva Vida 355 ml" # no se contó: 0 contra 4 del sistema
      assert_text "-4 UND"
      assert_text "+2.5 LB"
    end
    assert_selector "#resumen-conteo", text: "-L 88.00"
    assert_empty errores_de_consola_del_navegador
  end

  test "código desconocido o de un servicio: aviso en rojo, no se agrega nada y se puede seguir escaneando" do
    con_tenant(empresas(:principal)) do
      Producto.create!(codigo: "SVMONTAJE", nombre: "Montaje y balanceo", precio_centavos: 15_000, servicio: true)
      ConteoInventario.create!(bodega: bodegas(:centro), iniciado_por: usuarios(:bodeguero))
    end
    conteo = sin_tenant { ConteoInventario.last }
    iniciar_sesion(usuarios(:bodeguero))
    visit inventario_conteo_path(conteo)

    escanear "LL2055516MI"
    assert_selector "#mensaje-escaner[data-tono=error]", text: "No hay un producto con el código LL2055516MI."
    assert_selector "#escaner.ring-error"
    escanear "SVMONTAJE"
    assert_selector "#mensaje-escaner[data-tono=error]", text: "es un servicio"
    assert_selector "#sin-lineas"

    escanear "7421000000024"
    assert_selector "#mensaje-escaner[data-tono=exito]", text: "Cerveza Salva Vida 355 ml: +1 UND"
    assert_selector "#lineas-conteo tr[id^=linea-conteo]", count: 1
  end

  test "con la protección CSRF encendida (como en producción) la lectura manda el token y se guarda" do
    conteo = con_tenant(empresas(:principal)) { ConteoInventario.create!(bodega: bodegas(:centro), iniciado_por: usuarios(:bodeguero)) }
    anterior = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    iniciar_sesion(usuarios(:bodeguero))
    visit inventario_conteo_path(conteo)
    escanear "7421000000017"
    assert_selector "#mensaje-escaner[data-tono=exito]", text: "Arroz Progreso 1 lb: +1 UND"
    assert_equal 1_000, sin_tenant { ConteoLinea.find_by!(conteo_inventario_id: conteo.id).contado_milesimas }
  ensure
    ActionController::Base.allow_forgery_protection = anterior
  end

  private
    # La pistola teclea rápido y manda Enter al campo que tiene el foco. Lo que responde el servidor lo revisa cada prueba.
    def escanear(codigo)
      find_field("Escanear").send_keys(codigo, :enter)
      assert_field "Escanear", with: ""
    end
end
