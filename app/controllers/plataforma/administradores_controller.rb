# Consola plataforma: crear el (primer) administrador de una empresa. Un correo nuevo recibe la invitación para
# crear su contraseña; si el correo ya existe, solo se le agrega la membresía de admin (Admin::AltaMembresia no toca su
# contraseña) y el aviso lo dice.
class Plataforma::AdministradoresController < Plataforma::BaseController
  around_action :con_tenant_de_la_empresa

  def new
    authorize [ :plataforma, Membresia ], :create?
    @alta = Admin::AltaMembresia.new(empresa: @empresa, rol: "admin")
  end

  def create
    authorize [ :plataforma, Membresia ], :create?
    @alta = Admin::AltaMembresia.new(empresa: @empresa, rol: "admin", invitado_por: Current.usuario, **params.expect(membresia: %i[email nombre]).to_h.symbolize_keys)

    if @alta.guardar
      redirect_to plataforma_empresa_path(@empresa), notice: @alta.aviso("es administrador de #{@empresa.nombre_visible}")
    else
      render :new, status: :unprocessable_content
    end
  end
end
