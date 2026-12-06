# Alta de un usuario en una empresa (frente admin). La usan la administración de la empresa y la consola
# plataforma ("primer admin").
#
#   alta = Admin::AltaMembresia.new(empresa:, email:, nombre:, password:, rol: "cajero", tienda_id: nil)
#   alta.guardar  # => true / false (alta.errors)
#
# - Correo nuevo: crea el Usuario (nombre y contraseña obligatorios) y su membresía.
# - Correo que ya existe: solo agrega la membresía. El usuario es global (puede estar en otras empresas):
#   aquí nunca se cambia su nombre, su contraseña ni si está activo.
class Admin::AltaMembresia
  include ActiveModel::Model
  include ActiveModel::Attributes

  attribute :email, :string
  attribute :nombre, :string
  attribute :password, :string
  attribute :rol, :string
  attribute :tienda_id, :integer

  attr_reader :empresa, :usuario, :membresia

  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
  validates :rol, inclusion: { in: Membresia::ROLES }

  def initialize(empresa:, **atributos)
    @empresa = empresa
    super(**atributos)
  end

  def self.model_name = ActiveModel::Name.new(self, nil, "Membresia")
  def self.human_attribute_name(atributo, opciones = {})
    case atributo.to_s
    when "rol" then Membresia.human_attribute_name(:rol, opciones)
    when "tienda_id" then Membresia.human_attribute_name(:tienda, opciones)
    else Usuario.human_attribute_name(atributo, opciones)
    end
  end

  def email=(valor)
    super(valor.to_s.strip.downcase.presence)
  end

  # true si guardar creó la cuenta (el correo no existía).
  def usuario_nuevo? = @usuario_nuevo == true

  def guardar
    return false unless valid?

    Membresia.transaction do
      existente = Usuario.find_by(email: email)
      @usuario_nuevo = existente.nil?
      @usuario = existente || crear_usuario
      raise ActiveRecord::Rollback if @usuario.nil?

      if Membresia.exists?(usuario_id: @usuario.id, empresa_id: empresa.id)
        errors.add(:email, "ya tiene una membresía en esta empresa (edítela en la lista)")
        raise ActiveRecord::Rollback
      end

      @membresia = Membresia.new(usuario: @usuario, empresa: empresa, rol: rol, tienda_id: tienda_id)
      unless @membresia.save
        @membresia.errors.each { |error| errors.add(error.attribute == :tienda_id ? :tienda_id : :base, error.message) }
        raise ActiveRecord::Rollback
      end
    end
    errors.empty? && @membresia&.persisted?
  rescue ActiveRecord::RecordNotUnique
    errors.add(:email, "ya está registrado; intente de nuevo")
    false
  end

  private
    def crear_usuario
      nuevo = Usuario.new(email: email, nombre: nombre, password: password)
      return nuevo if nuevo.save

      nuevo.errors.each { |error| errors.add(error.attribute, error.message) unless error.attribute == :password_digest }
      nil
    end
end
