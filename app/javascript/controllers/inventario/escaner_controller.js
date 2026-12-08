import { Controller } from "@hotwired/stimulus"

// Escaneo continuo en compras, consumos, ajustes y traslados (prospecto llantera). La pistola teclea el código de la
// etiqueta y manda Enter; cada lectura busca el producto (GET por_codigo, JSON) y:
//   modo "lineas" (compras, consumos): suma 1 a la fila del producto, o lo pone en la primera fila vacía, o agrega
//                                       una fila con el botón de inventario--lineas. En compras llena el costo promedio.
//   modo "una"    (ajustes, traslados): escoge el producto; leer otra vez el mismo suma 1 a la cantidad.
//   modo "conteo" (conteo físico): cada lectura se guarda en el servidor (POST a url-value, JSON) y suma 1, o lo
//                 escrito en el campo cantidad-target (productos por libra); la fila del producto se reemplaza o se
//                 agrega arriba de lista-target. Un código desconocido avisa en rojo y sacude caja-target.
//
//   <form data-controller="inventario--escaner" data-inventario--escaner-url-value="/inventario/productos/por_codigo"
//         data-inventario--escaner-modo-value="lineas" data-inventario--escaner-crear-url-value="/inventario/productos/new">
//     <input data-inventario--escaner-target="campo" data-action="keydown.enter->inventario--escaner#leer">
//     <p data-inventario--escaner-target="mensaje" aria-live="polite"></p>
//
// El campo de cantidad sigue rechazando un código escaneado por error (Inventario::Limites, en el servidor).
export default class extends Controller {
  static targets = ["campo", "mensaje", "cantidad", "lista", "total", "vacio", "caja"]
  static values = { url: String, modo: { type: String, default: "lineas" }, crearUrl: String }

  connect() {
    this.cache = new Map()
  }

  async leer(evento) {
    evento.preventDefault() // el Enter de la pistola no envía el formulario
    const codigo = this.campoTarget.value.trim()
    this.campoTarget.value = ""
    if (!codigo) return
    if (this.modoValue === "conteo") {
      this.contar(codigo)
      this.campoTarget.focus()
      return
    }

    let producto
    try {
      producto = await this.buscar(codigo)
    } catch {
      this.avisar(`No se pudo buscar el código ${codigo}. Revise la conexión e intente otra vez.`, "error")
      return
    }
    if (!producto.encontrado) {
      this.noExiste(codigo)
    } else {
      const cantidad = this.modoValue === "una" ? this.ponerEnUna(producto) : this.ponerEnLineas(producto)
      this.avisar(`${producto.nombre}: ${cantidad} ${producto.unidad}`, "exito")
    }
    this.campoTarget.focus()
  }

  async buscar(codigo) {
    const clave = codigo.toLowerCase()
    if (this.cache.has(clave)) return this.cache.get(clave)

    const url = new URL(this.urlValue, window.location.origin)
    url.searchParams.set("codigo", codigo)
    const respuesta = await fetch(url, { headers: { Accept: "application/json" }, credentials: "same-origin" })
    if (!respuesta.ok) throw new Error(`HTTP ${respuesta.status}`)
    const producto = await respuesta.json()
    if (producto.encontrado) this.cache.set(clave, producto)
    return producto
  }

  // --- Varias líneas ---------------------------------------------------------------------------------------------

  ponerEnLineas(producto) {
    let fila = this.filas().find((f) => this.selector(f)?.value === String(producto.id))
    if (fila) return this.sumar(fila, producto)

    fila = this.filas().find((f) => !this.selector(f)?.value && !this.campo(f, "cantidad")?.value.trim())
    if (!fila) {
      this.element.querySelector("[data-action~='inventario--lineas#agregar']")?.click()
      const filas = this.filas()
      fila = filas[filas.length - 1]
    }
    this.escoger(this.selector(fila), producto)
    this.campo(fila, "cantidad").value = "1"
    const costo = this.campo(fila, "costo")
    if (costo && !costo.value.trim() && producto.costo) costo.value = producto.costo
    this.resaltar(fila)
    return "1"
  }

  filas() {
    return Array.from(this.element.querySelectorAll("[data-inventario--lineas-target='fila']"))
  }

  // --- Una línea -------------------------------------------------------------------------------------------------

  ponerEnUna(producto) {
    const selector = this.selector(this.element)
    const cantidad = this.campo(this.element, "cantidad")
    if (selector.value === String(producto.id) && cantidad.value.trim()) return this.sumar(this.element, producto)

    this.escoger(selector, producto)
    cantidad.value = "1"
    this.resaltar(selector)
    return "1"
  }

  // --- Conteo físico ---------------------------------------------------------------------------------------------

  // La cantidad se toma y se borra al leer (no al responder), y las lecturas se mandan en fila, una tras otra: una
  // lectura rápida no se lleva la cantidad de la anterior y los mensajes llegan en orden.
  contar(codigo) {
    const cantidad = this.hasCantidadTarget ? this.cantidadTarget.value.trim() : ""
    if (this.hasCantidadTarget) this.cantidadTarget.value = ""
    this.cola = (this.cola || Promise.resolve()).then(() => this.enviar(codigo, cantidad))
    return this.cola
  }

  async enviar(codigo, cantidad) {
    const datos = new FormData()
    datos.append("codigo", codigo)
    if (cantidad) datos.append("cantidad", cantidad)

    let cuerpo
    try {
      const respuesta = await fetch(this.urlValue, {
        method: "POST", body: datos, credentials: "same-origin",
        headers: { Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content || "" }
      })
      cuerpo = await respuesta.json()
    } catch {
      this.fallar(`No se guardó la lectura de ${codigo}. Revise la conexión y escanee otra vez.`)
      return
    }
    if (!cuerpo.ok) {
      this.fallar(cuerpo.error || `No se pudo contar ${codigo}.`)
      return
    }

    this.ponerFila(cuerpo)
    this.avisar(cuerpo.mensaje, "exito")
  }

  // Reemplaza la fila del producto (o la agrega arriba). Si llega tarde la respuesta de una lectura anterior (con
  // menos contado que la fila que ya se ve), no la pisa.
  ponerFila(cuerpo) {
    if (!this.hasListaTarget) return
    const plantilla = document.createElement("template")
    plantilla.innerHTML = cuerpo.fila.trim()
    const nueva = plantilla.content.firstElementChild
    const actual = document.getElementById(nueva.id)
    if (actual) {
      if (Number(actual.dataset.contado) > cuerpo.contado) return
      actual.remove()
    }
    if (this.hasVacioTarget) this.vacioTarget.remove()
    this.listaTarget.prepend(nueva)
    if (this.hasTotalTarget) this.totalTarget.textContent = cuerpo.lineas
    this.resaltar(nueva)
  }

  // Aviso de error que se nota de lejos: texto rojo y la caja del escáner se sacude con un anillo rojo.
  fallar(texto) {
    this.avisar(texto, "error")
    if (!this.hasCajaTarget) return
    const caja = this.cajaTarget
    caja.classList.remove("animate-sacude", "ring-4", "ring-error")
    void caja.offsetWidth
    caja.classList.add("animate-sacude", "ring-4", "ring-error")
    clearTimeout(this.alertaPendiente)
    this.alertaPendiente = setTimeout(() => caja.classList.remove("animate-sacude", "ring-4", "ring-error"), 1500)
  }

  // --- Ayudantes -------------------------------------------------------------------------------------------------

  selector(contenedor) {
    return contenedor?.querySelector("select[name$='[producto_id]']")
  }

  campo(contenedor, nombre) {
    return contenedor?.querySelector(`input[name$='[${nombre}]']`)
  }

  // Escoge el producto; si el selector no lo trae (catálogo grande, lista recortada), agrega la opción.
  escoger(selector, producto) {
    const valor = String(producto.id)
    if (!Array.from(selector.options).some((opcion) => opcion.value === valor)) {
      selector.add(new Option(producto.opcion, valor))
    }
    selector.value = valor
    selector.dispatchEvent(new Event("change", { bubbles: true }))
  }

  sumar(contenedor, producto) {
    const campo = this.campo(contenedor, "cantidad")
    const actual = Number(campo.value.replace(/,/g, ""))
    const nueva = (Number.isFinite(actual) ? actual : 0) + 1
    campo.value = Number.isInteger(nueva) ? String(nueva) : nueva.toFixed(3).replace(/0+$/, "")
    this.resaltar(contenedor.matches?.("form") ? campo : contenedor)
    return campo.value
  }

  noExiste(codigo) {
    this.avisar(`No hay un producto con el código ${codigo}.`, "error")
    if (!this.hasCrearUrlValue) return

    const url = new URL(this.crearUrlValue, window.location.origin)
    url.searchParams.set("codigo", codigo)
    const enlace = document.createElement("a")
    enlace.href = url.pathname + url.search
    enlace.textContent = "Crear producto con este código"
    enlace.className = "ml-2 font-medium underline"
    enlace.target = "_blank" // no perder lo que ya se escaneó
    enlace.rel = "noopener"
    this.mensajeTarget.append(enlace)
  }

  avisar(texto, tono) {
    this.mensajeTarget.textContent = texto
    this.mensajeTarget.dataset.tono = tono
  }

  resaltar(elemento) {
    if (!elemento) return
    elemento.classList.remove("animate-pulso")
    void elemento.offsetWidth
    elemento.classList.add("animate-pulso")
    setTimeout(() => elemento.classList.remove("animate-pulso"), 450)
  }
}
