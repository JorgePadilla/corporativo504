import { Controller } from "@hotwired/stimulus"

// Filtros de las listas de inventario: envía el formulario GET mientras se escribe (con una pausa corta)
// o al cambiar un filtro. Sin JavaScript el botón "Buscar" hace lo mismo.
//   <form data-controller="inventario--filtros">
//     <input data-action="input->inventario--filtros#escribir">
//     <select data-action="change->inventario--filtros#enviar">
export default class extends Controller {
  static values = { espera: { type: Number, default: 250 } }

  escribir() {
    clearTimeout(this.reloj)
    this.reloj = setTimeout(() => this.enviar(), this.esperaValue)
  }

  enviar() {
    clearTimeout(this.reloj)
    this.element.requestSubmit()
  }

  disconnect() {
    clearTimeout(this.reloj)
  }
}
