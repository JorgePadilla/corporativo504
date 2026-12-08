# Frente dueño: reportes (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a NotaCreditoDiaria,
# para no editar app/models/nota_credito_diaria.rb (que es de la fundación).
#
# Las notas de crédito se guardan positivas; quien reporta las resta de las ventas:
#   NotaCreditoDiaria.de_tiendas(tiendas).en_fechas(fechas).totales   # => Reportes::Totales (positivos)
module NotaCreditoDiaria::Reporte
  extend ActiveSupport::Concern

  included do
    scope :de_tiendas, ->(tiendas) { where(tienda_id: tiendas) }
    scope :en_fechas, ->(fechas) { where(fecha: fechas) }
  end

  class_methods do
    def totales = Reportes::Totales.new(*pick(*Reportes::Totales.sumas_de_vista(:num_notas)))

    def totales_por_fecha
      group(:fecha).pluck(:fecha, *Reportes::Totales.sumas_de_vista(:num_notas)).to_h do |fecha, *sumas|
        [ fecha.to_date, Reportes::Totales.new(*sumas) ]
      end
    end

    # Total en centavos por tienda y fecha, en una consulta: { [tienda_id, Date] => centavos }.
    def total_por_tienda_y_fecha
      group(:tienda_id, :fecha).pluck(:tienda_id, :fecha, Arel.sql("COALESCE(SUM(total), 0)"))
                               .to_h { |tienda_id, fecha, total| [ [ tienda_id, fecha.to_date ], total ] }
    end
  end
end
