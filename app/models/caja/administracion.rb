# Frente dueño: admin (docs/CONTRATOS.md). Lo que ese frente agrega a Caja, para no editar app/models/caja.rb.
#
# Las validaciones con on: :administracion corren al guardar desde la pantalla de administración
# (caja.save(context: :administracion)); las del modelo corren siempre.
module Caja::Administracion
  extend ActiveSupport::Concern

  included do
    validate :bodega_de_la_misma_tienda, on: :administracion
    validate :bodega_activa, on: :administracion
    validate :identificador_fijo_con_cai, on: :administracion
  end

  # "Caja 1 · 000-001" para listas y selectores.
  def nombre_con_punto = "#{nombre} · #{tienda.establecimiento}-#{punto_emision}"

  private
    # La venta descuenta de la bodega de la caja: debe estar en la misma tienda.
    def bodega_de_la_misma_tienda
      return if bodega.nil? || tienda.nil?

      errors.add(:bodega, "debe ser de la misma tienda") unless bodega.tienda_id == tienda_id
    end

    # La venta descuenta de la bodega de la caja y el kardex no acepta una bodega inactiva.
    def bodega_activa
      errors.add(:bodega, "está inactiva: escoja una bodega activa") if bodega && !bodega.activa?
    end

    # El CAI se autoriza para un identificador (establecimiento-punto-tipo): con rangos CAI, la caja
    # no cambia de punto de emisión ni de tienda.
    def identificador_fijo_con_cai
      return unless persisted? && (will_save_change_to_punto_emision? || will_save_change_to_tienda_id?)
      return unless cai_rangos.exists?

      errors.add(:punto_emision, "no se puede cambiar: la caja ya tiene rangos CAI autorizados con este punto de emisión")
    end
end
