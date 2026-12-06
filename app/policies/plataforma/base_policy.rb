# Consola plataforma (frente admin): todo es solo para usuarios plataforma (usuarios.plataforma), sin importar
# la membresía. Se usa con authorize [:plataforma, registro].
class Plataforma::BasePolicy < ApplicationPolicy
  def index? = plataforma?
  def show? = plataforma?
  def create? = plataforma?
  def update? = plataforma?
end
