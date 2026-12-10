import { Controller } from "@hotwired/stimulus"

// Pantalla de venta (pos--venta): carrito, búsqueda/escaneo, selector Consumidor Final vs. Con RTN, forma de pago,
// efectivo/vuelto, COBRAR (Factura 01 con CAI) y Guardar cotización (proforma sin CAI).
// Todo en enteros: centavos y milésimas (nunca parseFloat). Lo que se ve aquí es una ayuda para el cajero; al
// cobrar o cotizar, el servidor toma los precios del catálogo y los montos los calcula invoicehn.
//
// Línea del carrito: { id, nombre, codigo, precio (centavos), unidad, isv, mil (milésimas), desc (centavos),
//                      cantidadTexto, descuentoTexto, error }
const ESCALA = 1000
const CANTIDAD = /^(-)?([1-9]\d{0,2}(?:,\d{3})+|\d+|)(?:\.(\d{1,3}))?$/
const ISV = { exento: "Exento", g15: "ISV 15%", g18: "ISV 18%" }

// Igual que Cantidad.parse (app/lib/cantidad.rb): "1.5" → 1500, "1,234.25" → 1234250. null si no es válido.
export function milesimas(texto) {
  const limpio = String(texto ?? "").trim()
  const m = CANTIDAD.exec(limpio)
  if (!limpio || !m || !/\d/.test(limpio)) return null
  const valor = Number((m[2] || "0").replaceAll(",", "")) * ESCALA + Number((m[3] || "").padEnd(3, "0") || 0)
  return m[1] ? -valor : valor
}

// Como Pos::Monto.centavos: "1,250.50" → 125050, "L 85.5" → 8550. null si está vacío o no es válido.
export function centavos(texto) {
  const valor = milesimas(String(texto ?? "").trim().replace(/^L\.?\s*/i, ""))
  if (valor === null || valor < 0 || valor % 10 !== 0) return null
  return valor / 10
}

export function lempiras(c) {
  const signo = c < 0 ? "-" : ""
  const abs = Math.abs(c)
  const enteros = Math.floor(abs / 100).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",")
  return `${signo}L ${enteros}.${String(abs % 100).padStart(2, "0")}`
}

export function formatearCantidad(mil) {
  const enteros = Math.floor(mil / ESCALA)
  const fraccion = String(mil % ESCALA).padStart(3, "0").replace(/0+$/, "")
  return fraccion ? `${enteros}.${fraccion}` : String(enteros)
}

// Valor de la línea antes del descuento, redondeado como invoicehn (medio centavo hacia arriba).
export function valorLinea(precio, mil) {
  return Math.floor((precio * mil + ESCALA / 2) / ESCALA)
}

export default class extends Controller {
  static targets = [ "busqueda", "busquedaForm", "frame", "lineas", "plantilla", "vacio", "total", "totalBoton",
                     "articulos", "descuentos", "forma", "panelEfectivo", "panelReferencia", "recibido", "vuelto",
                     "cobrar", "cotizar", "formulario", "tipoCliente", "clienteDocumento", "clienteNombre",
                     "clienteAviso", "ventaLista", "cotizacionLista", "demoNumero", "demoCheck", "demoNumeracion" ]
  static values = { lineas: Array, umbralIdentidad: Number, bloqueado: Boolean, clientesUrl: String, productosUrl: String,
                    demoUrl: String, demoActivo: Boolean }

  connect() {
    this.carrito = this.lineasValue.map((l) => this.nuevaLinea(l, l.cantidad, l.descuento))
    this.enviando = false
    this.clienteRegistrado = null
    this.demoResuelto = false
    this.cambiarForma()
    this.pintar()
  }

  disconnect() {
    clearTimeout(this.temporizador)
  }

  // --- Productos -------------------------------------------------------------------------------------------

  nuevaLinea(p, cantidadTexto, descuentoTexto) {
    const linea = { id: Number(p.id), nombre: p.nombre, codigo: p.codigo, precio: Number(p.precio), unidad: p.unidad,
                    isv: p.isv, mil: 0, desc: 0, cantidadTexto: "", descuentoTexto: descuentoTexto || "", error: null }
    linea.mil = cantidadTexto === undefined || cantidadTexto === null ? this.paso(linea) : (milesimas(cantidadTexto) ?? 0)
    linea.cantidadTexto = cantidadTexto ?? formatearCantidad(linea.mil)
    linea.desc = centavos(linea.descuentoTexto) ?? 0
    this.validar(linea)
    return linea
  }

  porUnidad(linea) { return String(linea.unidad).toUpperCase() === "UND" }

  paso(linea) { return this.porUnidad(linea) ? ESCALA : ESCALA / 2 }

  agregar({ params, currentTarget }) {
    this.sumar(params, 1)
    this.pulsar(currentTarget)
  }

  sumar(producto, signo) {
    let linea = this.carrito.find((l) => l.id === Number(producto.id))
    if (!linea && signo > 0) {
      linea = this.nuevaLinea(producto)
      this.carrito.push(linea)
    } else if (linea) {
      linea.mil = Math.max(0, (linea.mil > 0 ? linea.mil : 0) + signo * this.paso(linea))
      linea.cantidadTexto = formatearCantidad(linea.mil)
      if (linea.mil === 0) this.carrito = this.carrito.filter((l) => l !== linea)
      this.validar(linea)
    }
    this.pintar()
  }

  pulsar(elemento) {
    if (!elemento) return
    elemento.classList.remove("animate-pulso")
    void elemento.offsetWidth
    elemento.classList.add("animate-pulso")
    setTimeout(() => elemento.classList.remove("animate-pulso"), 450)
  }

  // --- Búsqueda y escáner ----------------------------------------------------------------------------------

  buscar() {
    this.agregarExacto = false
    clearTimeout(this.temporizador)
    this.temporizador = setTimeout(() => this.busquedaFormTarget.requestSubmit(), 200)
  }

  // Enter en la búsqueda (el escáner termina el código con Enter): si el código es exacto, se agrega solo.
  escanear() {
    clearTimeout(this.temporizador)
    this.agregarExacto = true
  }

  productosCargados() {
    if (!this.agregarExacto) return
    this.agregarExacto = false
    const tarjeta = this.frameTarget.querySelector("[data-exacto]")
    if (!tarjeta) return
    tarjeta.click()
    this.busquedaTarget.value = ""
    this.busquedaTarget.focus()
    this.frameTarget.src = this.productosUrlValue
  }

  // --- Líneas ----------------------------------------------------------------------------------------------

  lineaDe(evento) {
    const fila = evento.target.closest("[data-linea]")
    return fila && this.carrito.find((l) => l.id === Number(fila.dataset.id))
  }

  mas(evento) { const l = this.lineaDe(evento); if (l) this.sumar(l, 1) }

  menos(evento) { const l = this.lineaDe(evento); if (l) this.sumar(l, -1) }

  cambiarCantidad(evento) {
    const linea = this.lineaDe(evento)
    if (!linea) return
    linea.cantidadTexto = evento.target.value.trim()
    const mil = milesimas(linea.cantidadTexto)
    linea.mil = mil ?? 0
    if (mil === 0) this.carrito = this.carrito.filter((l) => l !== linea)
    this.validar(linea)
    this.pintar()
  }

  confirmarCantidad(evento) {
    evento.preventDefault()
    evento.target.blur()
    this.busquedaTarget.focus()
  }

  mostrarDescuento(evento) {
    const fila = evento.target.closest("[data-linea]")
    const caja = fila.querySelector("[data-campo=descuento_caja]")
    caja.classList.remove("hidden")
    caja.classList.add("flex")
    caja.querySelector("input").focus()
  }

  cambiarDescuento(evento) {
    const linea = this.lineaDe(evento)
    if (!linea) return
    linea.descuentoTexto = evento.target.value.trim()
    linea.desc = centavos(linea.descuentoTexto) ?? 0
    this.validar(linea)
    this.pintar()
  }

  validar(linea) {
    const valor = valorLinea(linea.precio, Math.max(linea.mil, 0))
    if (milesimas(linea.cantidadTexto) === null || linea.mil <= 0) {
      linea.error = "Cantidad no válida: use punto para decimales (1.5)"
    } else if (this.porUnidad(linea) && linea.mil % ESCALA !== 0) {
      linea.error = "Se vende por unidad: cantidad entera"
    } else if (linea.descuentoTexto && centavos(linea.descuentoTexto) === null) {
      linea.error = "Descuento no válido (ej. 5.50)"
    } else if (linea.desc > valor) {
      linea.error = `El descuento no puede pasar de ${lempiras(valor)}`
    } else {
      linea.error = null
    }
  }

  // --- Cliente y pago --------------------------------------------------------------------------------------

  get tipoCliente() {
    return this.tipoClienteTargets.find((r) => r.checked)?.value || "consumidor_final"
  }

  cambiarTipoCliente() {
    const modoRtn = this.tipoCliente === "rtn"
    this.clienteDocumentoTarget.placeholder = modoRtn ? "08019005123499" : "CONSUMIDOR FINAL"
    this.clienteNombreTarget.placeholder = modoRtn ? "Razón social obligatoria" : "Opcional"
    const digitos = this.clienteDocumentoTarget.value.replace(/[\s-]/g, "")
    if (!modoRtn && /^\d{14}$/.test(digitos)) {
      this.clienteDocumentoTarget.value = ""
      this.clienteNombreTarget.value = ""
      this.clienteRegistrado = null
    } else if (modoRtn && !digitos) {
      this.clienteDocumentoTarget.focus()
    }
    this.actualizar()
  }

  async buscarCliente() {
    const digitos = this.clienteDocumentoTarget.value.replace(/[\s-]/g, "")
    this.clienteRegistrado = null
    if (!/^\d{14}$/.test(digitos)) {
      this.actualizar()
      return
    }
    try {
      const url = `${this.clientesUrlValue}?documento=${encodeURIComponent(digitos)}`
      const respuesta = await fetch(url, { headers: { Accept: "application/json" } })
      if (!respuesta.ok) {
        this.actualizar()
        return
      }
      const cliente = await respuesta.json()
      if (cliente.encontrado) {
        if (!this.clienteNombreTarget.value.trim()) this.clienteNombreTarget.value = cliente.nombre
        this.clienteRegistrado = `Cliente registrado: ${cliente.nombre}`
      } else {
        this.clienteRegistrado = "RTN nuevo: escriba el nombre o razón social; se registra al emitir."
      }
    } catch (_error) {
      // Sin red: el servidor decide al cobrar o cotizar.
    }
    this.actualizar()
  }

  get forma() { return this.formaTargets.find((r) => r.checked)?.value || "efectivo" }

  cambiarForma() {
    const efectivo = this.forma === "efectivo"
    this.panelEfectivoTarget.classList.toggle("hidden", !efectivo)
    this.panelReferenciaTarget.classList.toggle("hidden", efectivo)
    this.panelReferenciaTarget.classList.toggle("flex", !efectivo)
    this.actualizar()
  }

  billete({ params }) {
    this.recibidoTarget.value = formatearCantidad(Number(params.centavos) * 10).replace(/^(\d+)$/, "$1.00")
    this.actualizar()
  }

  exacto() {
    this.recibidoTarget.value = ""
    this.actualizar()
  }

  // --- Pintar ----------------------------------------------------------------------------------------------

  get total() {
    return this.carrito.reduce((suma, l) => suma + Math.max(valorLinea(l.precio, Math.max(l.mil, 0)) - l.desc, 0), 0)
  }

  pintar() {
    const filas = new Map([ ...this.lineasTarget.querySelectorAll("[data-linea]") ].map((f) => [ Number(f.dataset.id), f ]))
    this.carrito.forEach((linea) => {
      let fila = filas.get(linea.id)
      if (!fila) {
        fila = this.plantillaTarget.content.firstElementChild.cloneNode(true)
        fila.dataset.id = linea.id
        this.lineasTarget.append(fila)
      }
      filas.delete(linea.id)
      this.pintarLinea(fila, linea)
    })
    filas.forEach((fila) => fila.remove())
    this.vacioTarget.classList.toggle("hidden", this.carrito.length > 0)
    this.actualizar()
  }

  pintarLinea(fila, linea) {
    const campo = (nombre) => fila.querySelector(`[data-campo=${nombre}]`)
    const porLibra = !this.porUnidad(linea)
    const unidad = porLibra ? ` ${String(linea.unidad).toLowerCase()}` : ""
    campo("producto_id").value = linea.id
    campo("nombre").textContent = linea.nombre
    campo("detalle").textContent =
      `${formatearCantidad(Math.max(linea.mil, 0))}${unidad} × ${lempiras(linea.precio)}${porLibra ? ` /${unidad.trim()}` : ""} · ${ISV[linea.isv] || ""}`
    const cantidad = campo("cantidad")
    if (document.activeElement !== cantidad) cantidad.value = linea.cantidadTexto
    cantidad.setAttribute("aria-label", `Cantidad de ${linea.nombre}`)
    const paso = porLibra ? "media libra" : "una unidad"
    campo("menos").setAttribute("aria-label", `Quitar ${paso} de ${linea.nombre}`)
    campo("mas").setAttribute("aria-label", `Agregar ${paso} de ${linea.nombre}`)
    const descuento = campo("descuento")
    if (document.activeElement !== descuento) descuento.value = linea.descuentoTexto
    descuento.setAttribute("aria-label", `Descuento de ${linea.nombre}`)
    if (linea.descuentoTexto) {
      campo("descuento_caja").classList.remove("hidden")
      campo("descuento_caja").classList.add("flex")
    }
    campo("descuento_texto").textContent = linea.desc > 0 ? `Descuento −${lempiras(linea.desc)}` : ""
    campo("descuento_texto").classList.toggle("hidden", linea.desc <= 0)
    campo("valor").textContent = lempiras(Math.max(valorLinea(linea.precio, Math.max(linea.mil, 0)) - linea.desc, 0))
    campo("error").textContent = linea.error || ""
    campo("error").classList.toggle("hidden", !linea.error)
    cantidad.classList.toggle("border-error", Boolean(linea.error))
  }

  actualizar() {
    const total = this.total
    const descuentos = this.carrito.reduce((suma, l) => suma + l.desc, 0)
    this.totalTarget.textContent = lempiras(total)
    this.totalBotonTarget.textContent = lempiras(total)
    this.descuentosTarget.textContent = lempiras(descuentos)
    this.articulosTarget.textContent = String(this.carrito.length)

    const efectivo = this.forma === "efectivo"
    const textoRecibido = this.recibidoTarget.value.trim()
    const recibido = textoRecibido ? centavos(textoRecibido) : total
    const vuelto = recibido === null ? null : recibido - total
    this.vueltoTarget.textContent = vuelto === null ? "Monto no válido" : lempiras(Math.max(vuelto, 0))
    this.vueltoTarget.classList.toggle("text-error", vuelto === null || vuelto < 0)
    this.vueltoTarget.classList.toggle("text-exito", vuelto !== null && vuelto >= 0)

    const modoRtn = this.tipoCliente === "rtn"
    const digitosDoc = this.clienteDocumentoTarget.value.replace(/[\s-]/g, "")
    const nombreCliente = this.clienteNombreTarget.value.trim()
    const rtnValido = /^\d{14}$/.test(digitosDoc)
    const rtnIncompleto = modoRtn && (!rtnValido || !nombreCliente)
    const grande = !modoRtn && total > this.umbralIdentidadValue

    this.clienteAvisoTarget.classList.toggle("text-aviso", grande || rtnIncompleto)
    this.clienteAvisoTarget.classList.toggle("font-medium", grande || rtnIncompleto)
    if (modoRtn) {
      if (!rtnValido) {
        this.clienteAvisoTarget.textContent = "Con RTN: ingrese un RTN válido de 14 dígitos."
      } else if (!nombreCliente) {
        this.clienteAvisoTarget.textContent = this.clienteRegistrado || "Con RTN: escriba el nombre o razón social del cliente."
      } else {
        this.clienteAvisoTarget.textContent = this.clienteRegistrado || "Documento con RTN listo para emitir."
      }
    } else if (grande) {
      this.clienteAvisoTarget.textContent = "Venta mayor de L 10,000.00: el nombre y la identidad (o el RTN) son obligatorios."
    } else if (this.clienteRegistrado && rtnValido) {
      this.clienteAvisoTarget.textContent = this.clienteRegistrado
    } else {
      this.clienteAvisoTarget.textContent = "RTN (14 dígitos) o identidad (13). Opcional hasta L 10,000.00."
    }

    const conErrores = this.carrito.some((l) => l.error)
    const noAlcanza = efectivo && (vuelto === null || vuelto < 0)
    const baseInvalida = this.enviando || this.carrito.length === 0 || total <= 0 || conErrores || rtnIncompleto
    this.cobrarTarget.disabled = this.bloqueadoValue || baseInvalida || noAlcanza
    if (this.hasCotizarTarget) {
      this.cotizarTarget.disabled = baseInvalida
    }
  }

  // --- Cobrar o cotizar ------------------------------------------------------------------------------------

  // Un solo envío: revisa el botón que disparó el submit (`COBRAR` o `Guardar cotización`).
  cobrar(evento) {
    const boton = evento.submitter || this.cobrarTarget
    if (this.enviando || boton.disabled) {
      evento.preventDefault()
      return
    }
    // Demo activo: solo COBRAR pregunta primero (sin marcar enviando). "Guardar cotización" trae su propio
    // submitter y sigue su submit normal sin modal; cobrarReal() deja pasar el siguiente submit de COBRAR.
    if (this.demoActivoValue && !this.demoResuelto && boton === this.cobrarTarget) {
      evento.preventDefault()
      this.abrirModalDemo()
      return
    }
    this.enviando = true
    requestAnimationFrame(() => {
      this.cobrarTarget.disabled = true
      if (this.hasCotizarTarget) this.cotizarTarget.disabled = true
    })
  }

  // La respuesta llegó (o falló la red): se puede volver a intentar.
  terminado() {
    this.enviando = false
    this.demoResuelto = false
    this.actualizar()
  }

  // --- Demo (entrenamiento) --------------------------------------------------------------------------------

  // El usuario eligió el cobro real: la próxima vez que entre a cobrar() pasa de largo y empieza el envío.
  cobrarReal() {
    this.demoResuelto = true
    this.cerrarModalDemo()
    this.formularioTarget.requestSubmit()
  }

  // El modal lo maneja Flowbite, pero COBRAR ya no lleva data-modal-target: initFlowbite (que corre en cada
  // turbo:frame-load) no puede recrear la instancia de #demo, así el modal abierto conserva su backdrop y sus
  // cierres (Escape y clic fuera los cablea la propia instancia en show()). La instancia se crea aquí, perezosa,
  // la primera vez que se abre; initModals() deja cableado el botón data-modal-hide (la X) a esa instancia.
  abrirModalDemo() {
    const elemento = document.getElementById("demo")
    if (!elemento) return
    if (!this.modalDemo) {
      this.modalDemo = new window.Modal(elemento)
      window.initModals()
    }
    // Cada apertura arranca limpia: checkbox sin marcar, numeración oculta y el número del servidor.
    this.demoCheckTarget.checked = false
    this.demoNumeracionTarget.classList.add("hidden")
    this.demoNumeracionTarget.classList.remove("flex")
    this.demoNumeroTarget.value = this.demoNumeroTarget.defaultValue
    this.modalDemo.show()
    this.demoCheckTarget.focus()
  }

  cerrarModalDemo() {
    this.modalDemo?.hide()
  }

  // Checkbox "Es demo (entrenamiento)": muestra la numeración solo cuando está marcado y enfoca el campo.
  cambiarDemoCheck() {
    const marcado = this.demoCheckTarget.checked
    this.demoNumeracionTarget.classList.toggle("hidden", !marcado)
    this.demoNumeracionTarget.classList.toggle("flex", marcado)
    if (marcado) this.demoNumeroTarget.focus()
  }

  // Botón único "Imprimir": marcado → ticket demo de entrenamiento; sin marcar → cobro real (factura 01).
  imprimir() {
    if (this.demoCheckTarget.checked) {
      this.imprimirDemo()
    } else {
      this.cobrarReal()
    }
  }

  imprimirDemo() {
    const numero = this.demoNumeroTarget.value.trim()
    if (!numero) {
      this.demoNumeroTarget.focus()
      return
    }
    const datos = new FormData(this.formularioTarget)
    const params = new URLSearchParams({ numero_demo: numero })
    datos.forEach((valor, clave) => {
      if (clave.startsWith("lineas[")) params.append(clave, valor)
    })
    this.cerrarModalDemo()
    window.open(`${this.demoUrlValue}?${params.toString()}`, "_blank")
  }

  nuevaVenta() {
    if (this.hasVentaListaTarget) this.ventaListaTarget.remove()
    if (this.hasCotizacionListaTarget) this.cotizacionListaTarget.remove()
    const url = new URL(window.location.href)
    url.searchParams.delete("venta")
    url.searchParams.delete("cotizacion_lista")
    url.searchParams.delete("cotizacion")
    window.history.replaceState(window.history.state, "", url)
    this.busquedaTarget.focus()
  }
}
