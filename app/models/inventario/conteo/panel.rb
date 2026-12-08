# Tarjeta "Último conteo por bodega" del Panel (auditoría semanal acordada con la llantera): por cada bodega activa
# que la membresía puede ver, cuándo se cerró su último conteo (cerrado o aplicado; un cancelado no cuenta) y si hay
# uno abierto. Avisa si pasaron más de 7 días o si nunca se contó. Tres consultas, sin N+1.
#
#   panel = Inventario::Conteo::Panel.new(bodegas: policy_scope(Bodega))
#   panel.filas.each { |fila| fila.bodega; fila.ultimo_at; fila.abierto; panel.aviso?(fila) }
module Inventario
  module Conteo
    class Panel
      DIAS_AVISO = 7

      Fila = Data.define(:bodega, :ultimo_at, :abierto)

      attr_reader :ahora

      def initialize(bodegas:, ahora: Time.current)
        @bodegas = bodegas
        @ahora = ahora
      end

      def filas
        @filas ||= begin
          bodegas = @bodegas.activas.includes(:tienda).ordenadas.to_a
          ids = bodegas.map(&:id)
          ultimos = ConteoInventario.where(bodega_id: ids, estado: %w[cerrado aplicado]).group(:bodega_id).maximum(:cerrado_at)
          abiertos = ConteoInventario.estado_abierto.where(bodega_id: ids).order(:id).index_by(&:bodega_id)
          bodegas.map { |bodega| Fila.new(bodega: bodega, ultimo_at: ultimos[bodega.id], abierto: abiertos[bodega.id]) }
        end
      end

      def aviso?(fila) = fila.ultimo_at.nil? || fila.ultimo_at < ahora - DIAS_AVISO.days
      def avisos = filas.count { |fila| aviso?(fila) }
      def dias_desde(fila) = fila.ultimo_at && ((ahora - fila.ultimo_at) / 1.day).floor
    end
  end
end
