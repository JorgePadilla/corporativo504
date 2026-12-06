import { Controller } from "@hotwired/stimulus"

// Conteo del efectivo por denominación (frente caja). Todo en centavos enteros, nunca decimales:
// cada fila trae data-valor (centavos de la denominación) y su input con la cantidad.
// Con esperado-value (solo quien ve el cuadre) pinta en vivo "Caja cuadrada", "Faltante" o "Sobrante".
// El servidor vuelve a calcular el contado al cerrar; esto es solo la vista previa.
export default class extends Controller {
  static targets = ["fila", "subtotal", "contado", "diferencia", "etiqueta", "monto"]
  static values = { esperado: Number }

  static TONOS = {
    cuadrada: ["border-emerald-200", "bg-exito-suave", "text-exito"],
    faltante: ["border-red-200", "bg-error-suave", "text-error"],
    sobrante: ["border-indigo-200", "bg-primario-suave", "text-primario"]
  }

  connect() {
    this.calcular()
  }

  calcular() {
    let contado = 0
    this.filaTargets.forEach((fila, i) => {
      const input = fila.querySelector("input")
      const cantidad = /^\d+$/.test(input.value.trim()) ? parseInt(input.value.trim(), 10) : 0
      const subtotal = cantidad * parseInt(fila.dataset.valor, 10)
      contado += subtotal
      if (this.subtotalTargets[i]) this.subtotalTargets[i].textContent = this.lempiras(subtotal)
    })
    if (this.hasContadoTarget) this.contadoTarget.textContent = this.lempiras(contado)
    if (this.hasDiferenciaTarget && this.hasEsperadoValue) this.pintarDiferencia(contado - this.esperadoValue)
  }

  pintarDiferencia(diferencia) {
    const estado = diferencia === 0 ? "cuadrada" : (diferencia < 0 ? "faltante" : "sobrante")
    const textos = { cuadrada: "Caja cuadrada", faltante: "Faltante", sobrante: "Sobrante" }
    const caja = this.diferenciaTarget
    Object.values(this.constructor.TONOS).flat().forEach((clase) => caja.classList.remove(clase))
    caja.classList.add(...this.constructor.TONOS[estado])
    caja.dataset.estado = estado
    this.etiquetaTarget.textContent = textos[estado]
    this.montoTarget.textContent = this.lempiras(diferencia)
  }

  // Mismo formato que Dinero.lempiras: "L 1,234.56" y "-L 12.00".
  lempiras(centavos) {
    const signo = centavos < 0 ? "-" : ""
    const absoluto = Math.abs(centavos)
    const enteros = Math.floor(absoluto / 100).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",")
    const fraccion = (absoluto % 100).toString().padStart(2, "0")
    return `${signo}L ${enteros}.${fraccion}`
  }
}
