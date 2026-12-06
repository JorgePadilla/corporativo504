# Página "CAI" de fiscal (salud del CAI por caja, solo lectura): authorize [:fiscal, :cai], :index?
# La ven quienes ven las facturas (admin y supervisor). Registrar un CAI nuevo es de admin (frente admin).
class Fiscal::CaiPolicy < ApplicationPolicy
  def index? = permite?(:ver_facturas)
end
