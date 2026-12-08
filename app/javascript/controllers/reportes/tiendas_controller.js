import { Controller } from "@hotwired/stimulus"

// Casilla "Todas" del filtro de tiendas de los reportes: marca o desmarca todas las tiendas, y se marca sola
// cuando todas lo están. Sin JavaScript el filtro sigue sirviendo: ninguna casilla marcada = todas las tiendas.
//   data-controller="reportes--tiendas"
//   data-reportes--tiendas-target="todas" / "tienda"
export default class extends Controller {
  static targets = ["todas", "tienda"]

  marcarTodas() {
    this.tiendaTargets.forEach((casilla) => { casilla.checked = this.todasTarget.checked })
  }

  revisar() {
    this.todasTarget.checked = this.tiendaTargets.every((casilla) => casilla.checked)
  }
}
