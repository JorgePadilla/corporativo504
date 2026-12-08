# Llantera (cliente 2, reunión del 7 de diciembre de 2026): proveedores con código, medida y condición de producto,
# conteo físico de inventario con pistola, caja chica por tienda y la clave para imprimir el costo cifrado en la etiqueta.
# Solo agrega tablas y columnas opcionales: compatible con la versión anterior (compras.proveedor sigue siendo el texto).
class LlanteraProveedoresConteosCajaChica < ActiveRecord::Migration[8.1]
  def change
    create_table :proveedores do |t|
      t.references :empresa, null: false, foreign_key: true
      t.string :codigo, null: false     # A–Z y 0–9 en mayúsculas: va impreso en la etiqueta junto al QR
      t.string :nombre, null: false
      t.string :rtn
      t.string :telefono
      t.string :contacto
      t.text :notas
      t.boolean :activo, null: false, default: true
      t.timestamps
      t.index %i[empresa_id codigo], unique: true
      t.index %i[empresa_id nombre]
    end

    add_reference :compras, :proveedor, foreign_key: { to_table: :proveedores }

    add_column :productos, :medida, :string        # "205/55R16" en llantas; talla o presentación en otros giros
    add_column :productos, :condicion, :string     # nueva | usada (opcional)
    add_check_constraint :productos, "condicion IS NULL OR condicion IN ('nueva','usada')", name: "productos_condicion"
    add_index :productos, %i[empresa_id medida]

    # Clave de 10 letras para imprimir el costo cifrado en la etiqueta (dígitos 1..9,0 → letra). Nula: no se ofrece.
    add_column :empresas, :clave_costo, :string

    create_table :conteos_inventario do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :bodega, null: false, foreign_key: true
      t.string :estado, null: false, default: "abierto"
      t.references :iniciado_por, null: false, foreign_key: { to_table: :usuarios }
      t.datetime :cerrado_at
      t.references :aplicado_por, foreign_key: { to_table: :usuarios }
      t.datetime :aplicado_at
      t.text :nota
      t.timestamps
      t.index %i[empresa_id bodega_id estado]
      t.check_constraint "estado IN ('abierto','cerrado','aplicado','cancelado')", name: "conteos_inventario_estado"
      t.check_constraint "estado IN ('abierto','cancelado') OR cerrado_at IS NOT NULL", name: "conteos_inventario_cerrado"
      t.check_constraint "estado <> 'aplicado' OR (aplicado_at IS NOT NULL AND aplicado_por_id IS NOT NULL)",
                         name: "conteos_inventario_aplicado"
    end

    create_table :conteo_lineas do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :conteo_inventario, null: false, foreign_key: { to_table: :conteos_inventario }
      t.references :producto, null: false, foreign_key: true
      t.integer :contado_milesimas, null: false, default: 0
      t.integer :sistema_milesimas                   # existencia del sistema al cerrar el conteo
      t.timestamps
      t.index %i[conteo_inventario_id producto_id], unique: true
      t.check_constraint "contado_milesimas >= 0", name: "conteo_lineas_contado_no_negativo"
    end

    create_table :cajas_chicas do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :tienda, null: false, foreign_key: true, index: { unique: true }
      t.integer :fondo_centavos, null: false
      t.boolean :activa, null: false, default: true
      t.timestamps
      t.check_constraint "fondo_centavos > 0", name: "cajas_chicas_fondo_positivo"
    end

    create_table :movimientos_caja_chica do |t|
      t.references :empresa, null: false, foreign_key: true
      t.references :caja_chica, null: false, foreign_key: { to_table: :cajas_chicas }
      t.references :usuario, null: false, foreign_key: true
      t.references :movimiento_caja, foreign_key: { to_table: :movimientos_caja }  # reposición sacada de la caja de ventas
      t.string :tipo, null: false
      t.string :categoria
      t.integer :monto_centavos, null: false   # siempre positivo; el signo lo da el tipo (ajuste lleva signo)
      t.string :descripcion, null: false
      t.timestamps
      t.index %i[caja_chica_id created_at]
      t.check_constraint "tipo IN ('gasto','reposicion','ajuste')", name: "movimientos_caja_chica_tipo"
      t.check_constraint "(tipo IN ('gasto','reposicion') AND monto_centavos > 0) OR (tipo = 'ajuste' AND monto_centavos <> 0)",
                         name: "movimientos_caja_chica_monto"
      t.check_constraint "tipo <> 'gasto' OR categoria IS NOT NULL", name: "movimientos_caja_chica_categoria"
    end
  end
end
