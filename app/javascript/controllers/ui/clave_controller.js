import { Controller } from "@hotwired/stimulus"

// Mostrar u ocultar la contraseña (login y cambio de contraseña).
//   <div data-controller="ui--clave">
//     <input data-ui--clave-target="campo" type="password">
//     <button type="button" data-action="ui--clave#alternar" data-ui--clave-target="boton" aria-pressed="false">
export default class extends Controller {
  static targets = ["campo", "boton", "abierto", "cerrado"]

  alternar() {
    const visible = this.campoTarget.type === "password"
    this.campoTarget.type = visible ? "text" : "password"
    this.botonTarget.setAttribute("aria-pressed", String(visible))
    this.botonTarget.setAttribute("aria-label", visible ? "Ocultar contraseña" : "Mostrar contraseña")
    if (this.hasAbiertoTarget) this.abiertoTarget.classList.toggle("hidden", !visible)
    if (this.hasCerradoTarget) this.cerradoTarget.classList.toggle("hidden", visible)
    this.campoTarget.focus()
  }
}
