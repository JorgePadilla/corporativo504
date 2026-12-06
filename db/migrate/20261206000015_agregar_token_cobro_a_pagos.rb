# Idempotencia del cobro en la base: la pantalla de venta manda un token por carga (pagos.token_cobro) y un
# segundo envío con el mismo token devuelve la misma factura (Ventas::Cobrar). El índice único parcial es el
# respaldo si dos envíos llegaran a insertar a la vez. Solo agrega (columna nullable + índice): compatible con la
# versión anterior, que no lo escribe.
class AgregarTokenCobroAPagos < ActiveRecord::Migration[8.1]
  def change
    add_column :pagos, :token_cobro, :string
    add_index :pagos, %i[empresa_id token_cobro], unique: true, where: "token_cobro IS NOT NULL",
                                                   name: "idx_pagos_token_cobro"
  end
end
