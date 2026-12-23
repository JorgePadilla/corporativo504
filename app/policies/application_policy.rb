# Base de las políticas. pundit_user = Current.membresia (nil fuera de una empresa, p. ej. plataforma).
# Todo se niega por defecto; las políticas de cada frente abren con permite?(:accion).
class ApplicationPolicy
  attr_reader :membresia, :record

  def initialize(membresia, record)
    @membresia = membresia
    @record = record
  end

  def index? = false
  def show? = false
  def create? = false
  def new? = create?
  def update? = false
  def edit? = update?
  def destroy? = false

  private
    def rol = membresia&.rol
    def usuario = membresia&.usuario || Current.usuario
    def plataforma? = Current.usuario&.plataforma? == true
    def permite?(accion) = Permisos.permite?(rol, accion)

    # La membresía está limitada a una tienda (tienda_id) o ve todas (nil).
    def tienda_permitida?(tienda_id) = membresia.present? && (membresia.tienda_id.nil? || membresia.tienda_id == tienda_id)

    # Módulos por tienda (tiendas.modulos): venta, caja y facturación van en todos los planes; inventario y reportes
    # solo si alguna de las tiendas que la membresía ve tiene el módulo activo.
    def modulo?(nombre) = membresia.present? && membresia.tiendas_con_modulo(nombre).any?

    # Contabilidad es un módulo de la EMPRESA (Empresa::Contabilidad), no de la tienda. contabilidad? = los libros se
    # ven (activo o pausado); contabilidad_activa? = además se puede registrar (pausado = solo lectura).
    def contabilidad? = membresia&.empresa&.contabilidad_visible? == true
    def contabilidad_activa? = membresia&.empresa&.contabilidad_activa? == true

  public

  # El aislamiento entre empresas lo hace acts_as_tenant; el Scope solo restringe dentro de la empresa.
  class Scope
    def initialize(membresia, scope)
      @membresia = membresia
      @scope = scope
    end

    def resolve
      raise NoMethodError, "Defina #resolve en #{self.class}"
    end

    private
      attr_reader :membresia, :scope
  end
end
