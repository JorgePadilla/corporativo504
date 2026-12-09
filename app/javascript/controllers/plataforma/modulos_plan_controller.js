import { Controller } from "@hotwired/stimulus"

// Consola plataforma, editar tienda: al escoger el plan se marcan solos sus módulos sugeridos
// (Tienda::Administracion::MODULOS_POR_PLAN) y se pueden ajustar a mano después. Envuelve el formulario
// compartido admin/tiendas/_form (no lo edita): escucha el "change" que sube del select del plan.
// Sin JavaScript no pasa nada: se guarda lo que esté marcado.
//   <div data-controller="plataforma--modulos-plan"
//        data-plataforma--modulos-plan-modulos-value='{"basico":[],"pro":["inventario"]}'
//        data-action="change->plataforma--modulos-plan#cambiar">
export default class extends Controller {
  static values = { modulos: Object }

  cambiar(evento) {
    const select = evento.target
    if (select.name !== "tienda[plan]") return

    const sugeridos = this.modulosValue[select.value] || []
    this.element.querySelectorAll("input[type=checkbox][name='tienda[modulos_activos][]']").forEach((casilla) => {
      casilla.checked = sugeridos.includes(casilla.value)
    })
  }
}
