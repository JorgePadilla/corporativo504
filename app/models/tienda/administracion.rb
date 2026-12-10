# Frente dueño: admin (docs/CONTRATOS.md). Lo que ese frente agrega a Tienda
# (módulos por plan), para no editar app/models/tienda.rb.
module Tienda::Administracion
  extend ActiveSupport::Concern

  # Módulos que se activan por tienda en tiendas.modulos (venta, caja y facturación van en todos los planes).
  MODULOS = %w[inventario reportes demo].freeze
  # Sugerencia de módulos por plan (la consola plataforma puede ajustarlos a mano).
  # Demo no va en MODULOS_POR_PLAN: es un módulo de entrenamiento que solo activa la consola plataforma.
  MODULOS_POR_PLAN = { "basico" => [], "pro" => %w[inventario], "total" => %w[inventario reportes] }.freeze

  included do
    validate :establecimiento_fijo_con_cai, on: :administracion
  end

  def modulos_activos = MODULOS.select { |modulo| modulo?(modulo) }

  # Demo arranca ACTIVO POR DEFECTO (entrenamiento): la llave "demo" ausente de tiendas.modulos significa
  # ENCENDIDO. La consola plataforma lo apaga explícitamente ({"demo" => false}); los demás módulos siguen con
  # modulo? (ausente = apagado).
  def demo_activo? = modulos.to_h.fetch("demo", true)

  # Recibe la lista de módulos marcados (checkboxes) y los guarda como booleanos reales
  # (modulo? compara con true). Conserva las llaves que no son de MODULOS.
  def modulos_activos=(lista)
    marcados = Array(lista).map(&:to_s)
    self.modulos = modulos.to_h.merge(MODULOS.index_with { |modulo| marcados.include?(modulo) })
  end

  private
    # El CAI se autoriza para un identificador (establecimiento-punto-tipo): con rangos CAI, el código no cambia.
    def establecimiento_fijo_con_cai
      return unless persisted? && will_save_change_to_establecimiento?
      return unless CaiRango.joins(:caja).where(cajas: { tienda_id: id }).exists?

      errors.add(:establecimiento, "no se puede cambiar: sus cajas ya tienen rangos CAI autorizados con este código")
    end
end
