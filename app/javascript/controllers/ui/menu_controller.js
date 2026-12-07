import { Controller } from "@hotwired/stimulus"

// Menú lateral plegable (desde md). Plegado muestra solo los íconos y deja más ancho a las tablas; se abre encima del
// contenido al pasar el mouse (o al entrar con Tab) y se pliega al salir o al navegar. "Fijar menú" lo deja abierto
// y lo recuerda en la cookie menu_fijo (el layout la lee para pintarlo bien desde el primer cuadro, sin parpadeo).
// En el teléfono el menú es la barra de arriba y esto no cambia nada (el CSS de data-plegado es solo desde md).
//
//   <nav data-controller="ui--menu" data-ui--menu-fijo-value="false" data-plegado="true"
//        data-action="mousemove->ui--menu#mover mouseleave->ui--menu#cerrar focusin->ui--menu#abrir
//                     focusout->ui--menu#desenfocar click->ui--menu#navegar">
//     <button data-ui--menu-target="fijar" data-action="ui--menu#alternarFijo" aria-pressed="false">
export default class extends Controller {
  static targets = ["fijar"]
  static values = { fijo: Boolean }

  connect() {
    this.abierto = false
    this.nombrarEnlaces()
    this.pintar()
  }

  // Plegado, el texto de cada enlace se oculta: el nombre queda en aria-label (lectores de pantalla y pruebas).
  nombrarEnlaces() {
    this.element.querySelectorAll("a, button").forEach((elemento) => {
      if (elemento.hasAttribute("aria-label")) return
      const texto = elemento.textContent.replace(/\s+/g, " ").trim()
      if (texto) elemento.setAttribute("aria-label", texto)
    })
  }

  // Solo un movimiento real del mouse lo abre: el "movimiento" que el navegador simula cuando la página cambia bajo
  // un puntero quieto (movementX y movementY en 0) no, para que no se quede abierto encima del contenido al navegar.
  mover(evento) {
    if (this.abierto || this.fijoValue) return
    if (evento.movementX || evento.movementY) this.abrir()
  }

  abrir() {
    if (this.abierto) return
    this.abierto = true
    this.pintar()
  }

  cerrar() {
    if (!this.abierto) return
    this.abierto = false
    this.pintar()
  }

  desenfocar(evento) {
    if (!this.element.contains(evento.relatedTarget)) this.cerrar()
  }

  // Al escoger un enlace el menú se pliega: la página nueva no queda tapada.
  navegar(evento) {
    if (evento.target.closest("a")) this.cerrar()
  }

  alternarFijo() {
    this.fijoValue = !this.fijoValue
    document.cookie = `menu_fijo=${this.fijoValue ? "1" : "0"}; path=/; max-age=31536000; SameSite=Lax`
    this.abierto = !this.fijoValue // al soltarlo sigue abierto bajo el puntero hasta que el mouse salga
  }

  fijoValueChanged() {
    this.pintar()
  }

  pintar() {
    const plegado = !this.fijoValue && !this.abierto
    this.element.dataset.plegado = String(plegado)
    this.element.dataset.fijo = String(this.fijoValue)
    if (this.hasFijarTarget) {
      this.fijarTarget.setAttribute("aria-pressed", String(this.fijoValue))
      this.fijarTarget.setAttribute("aria-label", this.fijoValue ? "Soltar menú" : "Fijar menú")
      this.fijarTarget.title = this.fijoValue ? "Soltar menú (se pliega solo)" : "Fijar menú abierto"
    }
  }
}
