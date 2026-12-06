# Usuario + empresa + rol (+ tienda opcional). No es tenant: la pantalla de escoger
# empresa la lee sin empresa fijada. Un rol por usuario en cada empresa.
class Membresia < ApplicationRecord
  include Membresia::Administracion

  ROLES = %w[admin supervisor cajero bodeguero].freeze

  belongs_to :usuario
  belongs_to :empresa
  belongs_to :tienda, optional: true # nil = todas las tiendas de la empresa

  enum :rol, ROLES.index_by(&:itself), validate: true

  validates :usuario_id, uniqueness: { scope: :empresa_id }
  valida_booleano :activa
  validate :tienda_de_la_misma_empresa

  scope :activas, -> { where(activa: true) }

  def todas_las_tiendas? = tienda_id.nil?

  # Ids de las tiendas activas que la membresía ve y que tienen el módulo (tiendas.modulos, docs/DECISIONES.md:
  # planes modulares por tienda). Memoizado: Current.membresia es el mismo objeto todo el request.
  def tiendas_con_modulo(modulo)
    return [] if empresa.nil?

    @tiendas_con_modulo ||= {}
    @tiendas_con_modulo[modulo.to_s] ||= ActsAsTenant.with_tenant(empresa) do
      tiendas = tienda_id ? Tienda.where(id: tienda_id) : Tienda.all
      tiendas.activas.select { |tienda| tienda.modulo?(modulo) }.map(&:id)
    end
  end

  def reload(*)
    @tiendas_con_modulo = nil
    super
  end

  private
    def tienda_de_la_misma_empresa
      return if tienda_id.nil?

      empresa_de_tienda = ActsAsTenant.without_tenant { Tienda.where(id: tienda_id).pick(:empresa_id) } # sin_tenant: solo el empresa_id, para compararlo
      errors.add(:tienda_id, :invalid) unless empresa_de_tienda == empresa_id # no :tienda: cargarla exige tenant
    end
end
