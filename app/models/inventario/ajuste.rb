# Ajuste de inventario (conteo físico, merma, producto dañado...). Siempre con nota que explique el motivo.
# sentido "sumar" registra +cantidad y "restar" -cantidad, al costo promedio actual.
# Puede dejar la existencia en negativo (igual que vender sin stock): la pantalla avisa.
module Inventario
  class Ajuste < Formulario
    SENTIDOS = %w[sumar restar].freeze

    attribute :bodega_id, :integer
    attribute :sentido, :string

    attr_reader :resultado

    validates :bodega_id, :nota, presence: true
    validates :sentido, inclusion: { in: SENTIDOS }
    validates :nota, length: { maximum: 500 }
    validate :bodega_existe

    def bodega = @bodega ||= bodega_permitida(bodega_id)

    private
      def registrar!
        cantidad_con_signo = sentido == "restar" ? -cantidad_milesimas : cantidad_milesimas
        @resultado = kardex!(bodega: bodega, tipo: :ajuste, cantidad_milesimas: cantidad_con_signo,
                             referencia: nil, nota: nota.strip)
      end

      def bodega_existe
        errors.add(:bodega_id, "no existe o no la puede usar") if bodega_id.present? && bodega.nil?
      end
  end
end
