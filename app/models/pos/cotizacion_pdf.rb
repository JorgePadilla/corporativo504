require "prawn"
require "prawn/table"

# PDF tamaño carta de una Cotización / Proforma (frente pos), listo para enviar por correo o WhatsApp a clientes
# mayoristas. Usa Helvetica integrada con sanitización WinAnsi (`Reportes::Pdf::Documento.winansi`) para que acentos
# del español salgan bien y caracteres fuera de tabla nunca tumben el renderizado.
class Pos::CotizacionPdf
  PRIMARIO = "4F46E5".freeze
  TENUE = "5B6782".freeze
  BORDE = "D5DCEB".freeze
  FONDO = "EEF2F9".freeze
  AVISO_FONDO = "FEF3C7".freeze
  AVISO_TEXTO = "92400E".freeze

  ISV_ETIQUETAS = { "exento" => "Exento", "g15" => "15 %", "g18" => "18 %" }.freeze
  ESTADOS = {
    "abierta" => "Vigente",
    "vencida" => "Vencida",
    "facturada" => "Facturada",
    "cancelada" => "Cancelada"
  }.freeze

  attr_reader :cotizacion

  def initialize(cotizacion)
    @cotizacion = cotizacion
  end

  def nombre_archivo = "#{cotizacion.referencia}.pdf"

  def render
    Prawn::Fonts::AFM.hide_m17n_warning = true
    pdf = Prawn::Document.new(
      page_size: "LETTER",
      margin: 40,
      info: {
        Title: texto("Cotización #{cotizacion.referencia}"),
        Creator: texto(Rails.configuration.x.app_name)
      }
    )
    encabezado(pdf)
    cintillo_no_fiscal(pdf)
    datos_cliente_y_vigencia(pdf)
    tabla_lineas(pdf)
    resumen_totales(pdf)
    bloque_notas(pdf) if cotizacion.notas.present?
    pie_legal(pdf)
    numerar_paginas(pdf)
    pdf.render
  end

  private
    def empresa = cotizacion.empresa
    def tienda = cotizacion.tienda

    def texto(valor) = Reportes::Pdf::Documento.winansi(valor)
    def parrafo(pdf, valor, **opciones) = pdf.text(texto(valor), **opciones)
    def dinero(centavos) = Dinero.lempiras(centavos)

    def encabezado(pdf)
      fecha_emision = cotizacion.created_at.in_time_zone(Reportes::Periodo::ZONA)
      estado_texto = ESTADOS.fetch(cotizacion.estado_visible, cotizacion.estado)

      pdf.bounding_box([ 0, pdf.cursor ], width: pdf.bounds.width) do
        parrafo pdf, empresa.nombre_visible, size: 17, style: :bold
        if empresa.rtn.present?
          parrafo pdf, "#{empresa.razon_social} · RTN #{empresa.rtn}", size: 9, color: TENUE
        else
          parrafo pdf, empresa.razon_social, size: 9, color: TENUE
        end
        direccion = tienda.direccion.presence || empresa.direccion.presence
        telefono = tienda.telefono.presence || empresa.telefono.presence
        contacto = [ tienda.nombre, direccion, ("Tel. #{telefono}" if telefono), empresa.email.presence ].compact.join(" · ")
        parrafo pdf, contacto, size: 8.5, color: TENUE if contacto.present?

        pdf.move_down 10
        parrafo pdf, "COTIZACIÓN / PROFORMA  #{cotizacion.referencia}", size: 14, style: :bold, color: PRIMARIO
        parrafo pdf,
                "Emitida: #{fecha_emision.strftime("%d/%m/%Y %H:%M")} · Válida hasta: #{cotizacion.vence_el.strftime("%d/%m/%Y")} · Estado: #{estado_texto}",
                size: 9.5, color: TENUE
      end
      pdf.move_down 8
    end

    def cintillo_no_fiscal(pdf)
      celdas = [ [ texto("COTIZACIÓN / PROFORMA — DOCUMENTO INFORMATIVO SIN VALIDEZ FISCAL (NO ES FACTURA)") ] ]
      pdf.table(celdas, width: pdf.bounds.width,
                cell_style: { size: 8.5, font_style: :bold, align: :center, background_color: AVISO_FONDO,
                              text_color: AVISO_TEXTO, border_color: AVISO_TEXTO, padding: [ 5, 8 ] })
      pdf.move_down 10
    end

    def datos_cliente_y_vigencia(pdf)
      documento_cliente =
        if cotizacion.cliente_rtn.present?
          "RTN: #{cotizacion.cliente_rtn}"
        elsif cotizacion.cliente_identidad.present?
          "Identidad: #{cotizacion.cliente_identidad}"
        else
          "Sin RTN (Consumidor Final)"
        end

      filas = [
        [ texto("Cliente:"), texto(cotizacion.cliente_nombre), texto("Atendió:"), texto(cotizacion.usuario.nombre) ],
        [ texto("Documento:"), texto(documento_cliente), texto("Sucursal:"), texto(tienda.nombre) ]
      ]
      if cotizacion.estado_facturada? && cotizacion.factura
        filas << [ texto("Factura emitida:"), texto(cotizacion.factura.numero), texto("Fecha factura:"),
                   texto(cotizacion.facturada_at.in_time_zone(Reportes::Periodo::ZONA).strftime("%d/%m/%Y %H:%M")) ]
      end

      pdf.table(filas, width: pdf.bounds.width,
                cell_style: { size: 9, border_color: BORDE, padding: [ 4, 6 ] }) do |t|
        t.column(0).font_style = :bold
        t.column(0).background_color = FONDO
        t.column(0).width = 90
        t.column(2).font_style = :bold
        t.column(2).background_color = FONDO
        t.column(2).width = 90
      end
      pdf.move_down 12
    end

    def tabla_lineas(pdf)
      encabezados = [ "Código / Descripción", "Cant.", "Precio unit.", "Descuento", "ISV", "Total" ]
      filas = cotizacion.items.includes(:producto).order(:id).map do |item|
        codigo = item.producto&.codigo
        etiqueta = codigo.present? ? "[#{codigo}] #{item.descripcion}" : item.descripcion
        [
          etiqueta,
          Cantidad.formatear(item.cantidad_milesimas, unidad: item.unidad),
          dinero(item.precio_unit_centavos),
          item.descuento_centavos.positive? ? "-#{dinero(item.descuento_centavos)}" : dinero(0),
          ISV_ETIQUETAS.fetch(item.tipo_isv, item.tipo_isv),
          dinero(item.total_centavos)
        ]
      end

      celdas = [ encabezados, *filas ].map { |fila| fila.map { |celda| texto(celda) } }
      pdf.table(celdas, header: true, width: pdf.bounds.width,
                cell_style: { size: 9, border_color: BORDE, padding: [ 5, 6 ] }) do |t|
        t.row(0).font_style = :bold
        t.row(0).background_color = FONDO
        [ 1, 2, 3, 4, 5 ].each { |col| t.column(col).align = :right }
        t.column(1).width = 68
        t.column(2).width = 76
        t.column(3).width = 72
        t.column(4).width = 48
        t.column(5).width = 82
      end
      pdf.move_down 10
    end

    def resumen_totales(pdf)
      filas = [
        [ "Importe exento", dinero(cotizacion.subtotal_exento_centavos) ],
        [ "Importe gravado 15 %", dinero(cotizacion.subtotal_g15_centavos) ],
        [ "ISV 15 %", dinero(cotizacion.isv15_centavos) ],
        [ "Importe gravado 18 %", dinero(cotizacion.subtotal_g18_centavos) ],
        [ "ISV 18 %", dinero(cotizacion.isv18_centavos) ],
        [ "Descuentos y rebajas", dinero(cotizacion.descuento_centavos) ],
        [ "TOTAL COTIZADO (ISV INCLUIDO)", dinero(cotizacion.total_centavos) ]
      ].map { |par| par.map { |celda| texto(celda) } }

      ancho = 250
      pdf.bounding_box([ pdf.bounds.width - ancho, pdf.cursor ], width: ancho) do
        pdf.table(filas, width: ancho,
                  cell_style: { size: 9, border_color: BORDE, padding: [ 4, 6 ] }) do |t|
          t.column(1).align = :right
          t.row(-1).font_style = :bold
          t.row(-1).background_color = FONDO
          t.row(-1).size = 10
        end
      end
      pdf.move_down 10
    end

    def bloque_notas(pdf)
      parrafo pdf, "Observaciones:", size: 9.5, style: :bold
      pdf.move_down 2
      parrafo pdf, cotizacion.notas, size: 9, color: TENUE
      pdf.move_down 10
    end

    def pie_legal(pdf)
      pdf.move_down 8
      parrafo pdf,
              "Precios en lempiras con ISV incluido, sujetos a disponibilidad de inventario y vigentes hasta el #{cotizacion.vence_el.strftime("%d/%m/%Y")}. " \
              "Al confirmar la compra se emitirá la Factura fiscal correspondiente con CAI autorizado por el SAR.",
              size: 8, color: TENUE
    end

    def numerar_paginas(pdf)
      pdf.number_pages texto("Página <page> de <total>"),
                       at: [ pdf.bounds.right - 150, -10 ], width: 150, align: :right, size: 8, color: TENUE
    end
end
