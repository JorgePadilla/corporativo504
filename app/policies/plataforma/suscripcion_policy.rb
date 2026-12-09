# Suscripción de una empresa y sus pagos en la consola plataforma (frente plataforma-suscripciones). Suspender y
# reactivar solo marcan suspendida_manual: antes del 13 de diciembre de 2026 nada se bloquea.
class Plataforma::SuscripcionPolicy < Plataforma::BasePolicy
  def suspender? = plataforma?
  def reactivar? = plataforma?
  def registrar_pago? = plataforma?
end
