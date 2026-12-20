# Lo común de las cuentas demo de producción (docs/DECISIONES.md, "Cuentas demo en producción"): un solo admin con la
# contraseña que escribe quien corre la tarea, sin correos, y un CAI que dice a simple vista que no vale.
#
#   class Demo::Llantera
#     include Demo::CuentaDePrueba
#     def self.cuenta_de_prueba!(email:, nombre:, clave:)
#       admin_de_prueba!(email:, nombre:, clave:, rtn: RTN_PRUEBA) { |usuario| new(...).cargar! }
#     end
#   end
#
# El correo no se toma si es de un usuario plataforma o si ya tiene membresía en otra empresa (CorreoOcupado). Todo va
# en una transacción: una contraseña corta o un error al cargar no deja ni el usuario ni la empresa a medias.
module Demo::CuentaDePrueba
  CAI_PRUEBA = "DEMO-SIN-VALOR-FISCAL"
  DIRECCION_PRUEBA = "Dirección de demostración, Honduras"
  TELEFONO_PRUEBA = "0000-0000"

  class CorreoOcupado < StandardError; end

  def self.included(base) = base.extend(ClassMethods)

  module ClassMethods
    def admin_de_prueba!(email:, nombre:, clave:, rtn:)
      Usuario.transaction do
        usuario = Usuario.find_or_initialize_by(email: email.to_s.strip.downcase)
        revisar_correo!(usuario, rtn)
        usuario.update!(nombre: nombre, activo: true, password: clave)
        yield usuario
      end
    end

    private
      def revisar_correo!(usuario, rtn)
        return if usuario.new_record?
        raise CorreoOcupado, "#{usuario.email} es un usuario plataforma." if usuario.plataforma?

        otras = usuario.membresias.joins(:empresa).where.not(empresas: { rtn: rtn })
        raise CorreoOcupado, "#{usuario.email} ya pertenece a otra empresa." if otras.exists?
      end
  end
end
