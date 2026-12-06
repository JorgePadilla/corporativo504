require "test_helper"

# CLAUDE.md / DECISIONES: "Estados vacíos ... usan las ilustraciones de Flowbite". TablaComponent pinta `vacio:` como
# una fila de texto gris sin ilustración, y lo usan los estados de primer uso: "Todavía no hay cierres." (/caja),
# "Todavía no hay rangos CAI" (/admin/cai), "No hay turnos cerrados" (reportes), etc.
class QaProductoEstadoVacioTablasTest < ActionDispatch::IntegrationTest
  test "caja sin cierres muestra el estado vacío con ilustración" do
    iniciar_sesion(usuarios(:cajero))
    get caja_root_path
    assert_response :success
    assert_match "Todavía no hay cierres", response.body
    assert_select "#cierres img[data-ilustracion]", { minimum: 1 }, "'Todavía no hay cierres.' es solo texto, sin ilustración"
  end
end
