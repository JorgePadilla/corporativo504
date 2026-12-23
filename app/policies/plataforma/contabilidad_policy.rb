# Módulo de contabilidad de una empresa en la consola plataforma: solo usuarios plataforma lo activan, pausan y reanudan.
#   authorize [:plataforma, :contabilidad], :create?
class Plataforma::ContabilidadPolicy < Plataforma::BasePolicy
  def pausar? = plataforma?
  def reanudar? = plataforma?
end
