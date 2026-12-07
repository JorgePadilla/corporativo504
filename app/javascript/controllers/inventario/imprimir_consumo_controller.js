import { Controller } from "@hotwired/stimulus"

// Botón "Imprimir" del detalle de una orden de consumo: abre el diálogo del navegador con el layout normal
// (la vista esconde el menú al imprimir). La CSP no deja onclick en línea.
//   <button data-controller="inventario--imprimir-consumo" data-action="inventario--imprimir-consumo#imprimir">
export default class extends Controller {
  imprimir(event) {
    event.preventDefault()
    window.print()
  }
}
