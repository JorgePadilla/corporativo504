# Abrir un conteo físico: una bodega activa que la membresía puede ver, con una nota opcional. Solo un conteo abierto
# por bodega a la vez: se revisa dentro de la transacción (BEGIN IMMEDIATE en SQLite serializa las escrituras, así que
# dos aperturas a la vez no pasan las dos). La base no tiene un índice único parcial que lo respalde.
#
#   apertura = Inventario::Conteo::Apertura.new(bodegas: policy_scope(Bodega), usuario: Current.usuario, bodega_id: 1)
#   apertura.guardar   # => true (apertura.conteo) / false (apertura.errors; apertura.abierto: el que ya estaba)
module Inventario
  module Conteo
    class Apertura
      include ActiveModel::Model
      include ActiveModel::Attributes

      attribute :bodega_id, :integer
      attribute :nota, :string

      attr_reader :bodegas, :usuario, :conteo, :abierto

      validates :bodega_id, presence: true
      validates :nota, length: { maximum: 1_000 }
      validate :bodega_existe

      def initialize(bodegas:, usuario:, **atributos)
        @bodegas = bodegas.activas
        @usuario = usuario
        super(**atributos)
      end

      def bodega = @bodega ||= bodega_id.present? ? bodegas.find_by(id: bodega_id) : nil

      def guardar
        return false unless valid?

        ConteoInventario.transaction do
          @abierto = ConteoInventario.estado_abierto.find_by(bodega_id: bodega.id)
          if @abierto
            errors.add(:bodega_id, "ya tiene un conteo abierto (#{@abierto.referencia}): ciérrelo o cancélelo antes de empezar otro")
            raise ActiveRecord::Rollback
          end
          @conteo = ConteoInventario.create!(bodega: bodega, iniciado_por: usuario, nota: nota.to_s.strip.presence)
        end
        @conteo.present?
      end

      private
        def bodega_existe
          errors.add(:bodega_id, "no existe, está inactiva o no la puede usar") if bodega_id.present? && bodega.nil?
        end
    end
  end
end
