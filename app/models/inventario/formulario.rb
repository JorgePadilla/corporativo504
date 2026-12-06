# Base de los formularios de movimientos manuales (compra, traslado, ajuste). Cada uno valida lo que la
# persona escribió y registra con Inventario::Kardex.registrar! (único punto de escritura del inventario).
#
#   compra = Inventario::Compra.new(bodegas: policy_scope(Bodega), usuario: Current.usuario, **params)
#   compra.guardar   # => true / false (errores en compra.errors)
#
# bodegas: las bodegas que la membresía puede ver; solo se usan las activas. Un id de otra empresa o de una
# bodega no permitida no se encuentra (acts_as_tenant + el scope) y queda como error del formulario.
module Inventario
  class Formulario
    # Lo lanza registrar! cuando ya dejó el motivo en errors (p. ej. la existencia cambió mientras tanto).
    class Invalido < StandardError; end

    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :producto_id, :integer
    attribute :cantidad, :string
    attribute :nota, :string

    attr_reader :usuario, :bodegas

    validates :producto_id, presence: true
    validate :producto_existe, :cantidad_positiva

    def initialize(bodegas:, usuario:, **atributos)
      @bodegas = bodegas.activas
      @usuario = usuario
      super(**atributos)
    end

    # Un servicio no lleva inventario: no se encuentra ("no existe o está inactivo"), igual que en el selector.
    def producto = @producto ||= producto_id && Producto.activos.con_stock.find_by(id: producto_id)

    # Cantidad en milésimas (positiva); nil si no se pudo leer.
    def cantidad_milesimas
      Cantidad.parse(cantidad)
    rescue ArgumentError
      nil
    end

    def guardar
      return false unless valid?

      registrar!
      true
    rescue Invalido
      false
    rescue ActiveRecord::RecordInvalid, ArgumentError => error
      errors.add(:base, error.message)
      false
    rescue ActiveModel::RangeError
      # Respaldo: los topes de Inventario::Limites ya lo evitan al validar.
      errors.add(:base, "Un número es demasiado grande para guardarse")
      false
    end

    private
      def registrar! = raise(NotImplementedError)

      def bodega_permitida(id) = id.present? ? bodegas.find_by(id: id) : nil

      def producto_existe
        errors.add(:producto_id, "no existe o está inactivo") if producto_id.present? && producto.nil?
      end

      def cantidad_positiva
        if cantidad.to_s.strip.empty?
          errors.add(:cantidad, :blank)
        elsif cantidad_milesimas.nil?
          errors.add(:cantidad, "no es válida: use punto para los decimales (1.5), máximo 3 decimales")
        elsif !cantidad_milesimas.positive?
          errors.add(:cantidad, :greater_than, count: 0)
        elsif Inventario::Limites.cantidad_excedida?(cantidad_milesimas)
          errors.add(:cantidad, Inventario::Limites.mensaje_cantidad)
        end
      end

      def kardex!(**opciones)
        Inventario::Kardex.registrar!(producto: producto, usuario: usuario, **opciones)
      end
  end
end
