import { Controller } from "@hotwired/stimulus"

// Filas dinámicas de un formulario con varias líneas (compras, órdenes de consumo, recetas).
//
//   <div data-controller="inventario--lineas">
//     <div data-inventario--lineas-target="lista">
//       <div data-inventario--lineas-target="fila"> …campos lineas[0][…]… <button data-action="inventario--lineas#quitar">Quitar</button></div>
//     </div>
//     <template data-inventario--lineas-target="plantilla"> …campos lineas[NUEVA][…]… </template>
//     <button type="button" data-action="inventario--lineas#agregar">Agregar línea</button>
//   </div>
//
// La plantilla usa NUEVA donde va el índice; agregar la reemplaza por un número que no choca con las filas que ya
// vinieron del servidor. Quitar nunca deja el formulario sin filas: vacía los campos de la última.
export default class extends Controller {
  static targets = ["lista", "fila", "plantilla"]

  agregar(event) {
    event?.preventDefault()
    const indice = `${Date.now()}${this.filaTargets.length}`
    const html = this.plantillaTarget.innerHTML.replaceAll("NUEVA", indice)
    this.listaTarget.insertAdjacentHTML("beforeend", html)
    const nueva = this.filaTargets[this.filaTargets.length - 1]
    nueva?.querySelector("input:not([type=hidden]), select")?.focus()
  }

  quitar(event) {
    event.preventDefault()
    const fila = event.target.closest("[data-inventario--lineas-target='fila']")
    if (!fila) return

    if (this.filaTargets.length > 1) {
      fila.remove()
    } else {
      fila.querySelectorAll("input:not([type=hidden]), select").forEach((campo) => { campo.value = "" })
    }
  }
}
