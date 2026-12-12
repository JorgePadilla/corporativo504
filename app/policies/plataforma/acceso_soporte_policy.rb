# "Entrar como soporte" y "Salir de soporte": solo usuarios plataforma.
class Plataforma::AccesoSoportePolicy < Plataforma::BasePolicy
  def destroy? = plataforma?
end
