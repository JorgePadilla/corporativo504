import { Controller } from "@hotwired/stimulus"
import ApexCharts from "apexcharts"

// Gráfica de barras del panel (ventas netas de los últimos 7 días). Recibe centavos enteros:
//   data-controller="reportes--grafica"
//   data-reportes--grafica-serie-value='[{"etiqueta":"lun 30","centavos":1234500}, ...]'
// La división entre 100 es solo para mostrar. Respeta "reducir movimiento" del sistema.
export default class extends Controller {
  static values = { serie: Array }

  connect() {
    const datos = this.serieValue
    const reducir = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    const formato = new Intl.NumberFormat("es-HN", { minimumFractionDigits: 2, maximumFractionDigits: 2 })
    const lempiras = (centavos) => `L ${formato.format(centavos / 100)}`
    const ultimo = datos.length - 1

    this.element.replaceChildren() // Turbo puede traer la gráfica anterior en la copia de la página
    this.grafica = new ApexCharts(this.element, {
      chart: {
        type: "bar",
        height: 220,
        toolbar: { show: false },
        zoom: { enabled: false },
        fontFamily: "Inter, ui-sans-serif, system-ui, sans-serif",
        foreColor: "#5B6782",
        animations: { enabled: !reducir, speed: 280, animateGradually: { enabled: false } }
      },
      series: [ { name: "Neto", data: datos.map((d) => d.centavos) } ],
      xaxis: {
        categories: datos.map((d) => d.etiqueta),
        axisBorder: { show: false },
        axisTicks: { show: false }
      },
      yaxis: { labels: { formatter: (valor) => lempiras(valor) } },
      plotOptions: { bar: { distributed: true, borderRadius: 6, borderRadiusApplication: "end", columnWidth: "55%" } },
      colors: datos.map((_, i) => (i === ultimo ? "#4F46E5" : "#C7D2FE")),
      states: { hover: { filter: { type: "darken" } } },
      dataLabels: { enabled: false },
      legend: { show: false },
      grid: { borderColor: "#D5DCEB", strokeDashArray: 4 },
      tooltip: { y: { formatter: (valor) => lempiras(valor) } }
    })
    this.grafica.render()
  }

  disconnect() {
    this.grafica?.destroy()
    this.grafica = null
  }
}
