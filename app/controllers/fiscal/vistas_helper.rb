# Ayudantes de las vistas del frente fiscal. Vive en app/controllers/fiscal/ (carpeta del frente, docs/CONTRATOS.md)
# y cada controlador de Fiscal:: lo incluye con `helper Fiscal::VistasHelper`.
module Fiscal::VistasHelper
  TONOS_SALUD_CAI = { vigente: :exito, por_vencer: :aviso, vencido: :error, agotado: :error, fuera_de_rango: :error,
                      sin_cai: :error }.freeze
  TEXTOS_SALUD_CAI = { vigente: "Vigente", por_vencer: "Por vencer", vencido: "Vencido", agotado: "Agotado",
                       fuera_de_rango: "Fuera de rango", sin_cai: "Sin CAI" }.freeze

  def tipo_documento_fiscal(factura) = factura.nota_credito? ? "Nota de crédito" : "Factura"

  def badge_estado_factura(factura)
    if factura.anulada?
      render BadgeComponent.new(tono: :error, punto: true).with_content("Anulada")
    else
      render BadgeComponent.new(tono: :exito, punto: true).with_content("Emitida")
    end
  end

  def badge_tipo_documento(factura)
    if factura.nota_credito?
      render BadgeComponent.new(tono: :acento).with_content("Nota de crédito")
    else
      render BadgeComponent.new(tono: :primario).with_content("Factura")
    end
  end

  def badge_salud_cai(salud)
    render BadgeComponent.new(tono: TONOS_SALUD_CAI.fetch(salud.estado), punto: true)
             .with_content(TEXTOS_SALUD_CAI.fetch(salud.estado))
  end

  # Fecha y hora en Honduras ("05/12/2026 14:32").
  def fecha_hora_fiscal(momento) = momento&.in_time_zone&.strftime("%d/%m/%Y %H:%M")
end
