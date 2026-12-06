# Clínica dental (prospecto): compras con varias líneas y foto, órdenes de consumo interno, servicios sin stock
# y recetas (un servicio descuenta sus insumos al venderse). Solo agrega: compatible con la versión anterior.
class ClinicaComprasConsumoServicios < ActiveRecord::Migration[8.1]
  def change
    add_column :productos, :servicio, :boolean, null: false, default: false

    create_table :compras do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :bodega, null: false, foreign_key: true
      t.references :usuario, foreign_key: true
      t.string :proveedor, null: false
      t.string :referencia
      t.text :nota
      t.integer :total_centavos, null: false, default: 0
      t.timestamps
      t.check_constraint "total_centavos >= 0", name: "compras_total_no_negativo"
    end

    create_table :ordenes_consumo do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :bodega, null: false, foreign_key: true
      t.references :usuario, foreign_key: true
      t.integer :numero, null: false
      t.text :nota
      t.timestamps
      t.index %i[empresa_id numero], unique: true
    end

    create_table :receta_items do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :producto, null: false, foreign_key: true
      t.references :insumo, null: false, foreign_key: { to_table: :productos }
      t.integer :cantidad_milesimas, null: false
      t.timestamps
      t.index %i[producto_id insumo_id], unique: true
      t.check_constraint "cantidad_milesimas > 0", name: "receta_items_cantidad_positiva"
      t.check_constraint "producto_id <> insumo_id", name: "receta_items_no_se_contiene"
    end

    add_reference :movimientos_inventario, :compra, foreign_key: true
    add_reference :movimientos_inventario, :orden_consumo, foreign_key: { to_table: :ordenes_consumo }

    # Nuevo tipo de kardex `consumo` (salida: insumos usados en la clínica, por orden de consumo o por la receta de un
    # servicio vendido). SQLite no altera CHECKs: Rails copia la tabla (ninguna vista la usa).
    reversible do |dir|
      dir.up { cambiar_checks_de_tipo(con_consumo: true) }
      dir.down { cambiar_checks_de_tipo(con_consumo: false) }
    end
  end

  private
    def cambiar_checks_de_tipo(con_consumo:)
      tipos = %w[compra venta ajuste traslado_salida traslado_entrada devolucion anulacion]
      salidas = %w[venta traslado_salida]
      if con_consumo
        tipos += %w[consumo]
        salidas += %w[consumo]
      end
      lista = ->(valores) { valores.map { |v| "'#{v}'" }.join(",") }

      remove_check_constraint :movimientos_inventario, name: "movimientos_inventario_tipo"
      remove_check_constraint :movimientos_inventario, name: "movimientos_inventario_signo"
      add_check_constraint :movimientos_inventario, "tipo IN (#{lista.(tipos)})", name: "movimientos_inventario_tipo"
      add_check_constraint :movimientos_inventario, <<~SQL.squish, name: "movimientos_inventario_signo"
        (tipo IN ('compra','traslado_entrada','devolucion') AND cantidad_milesimas > 0)
        OR (tipo IN (#{lista.(salidas)}) AND cantidad_milesimas < 0)
        OR (tipo IN ('ajuste','anulacion') AND cantidad_milesimas <> 0)
      SQL
    end
end
