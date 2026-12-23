# Módulo de contabilidad, fase 1: libro mayor de partida doble (docs/DECISIONES.md, 23 de diciembre de 2026).
# Todas las tablas son de la empresa (acts_as_tenant :empresa).
#
# - cuentas_contables: catálogo en árbol (código por niveles: 1, 11, 1101, 110101...). Solo las de movimiento
#   (acepta_movimiento) llevan líneas; las de grupo suman a sus hijas. sistema: la crea la plantilla y la usan las
#   partidas automáticas (no se borra ni cambia de código).
# - periodos_contables: un mes de la empresa, abierto o cerrado. Nada se contabiliza en un mes cerrado.
# - partidas / partida_lineas: el asiento y sus líneas (debe o haber, nunca los dos). La partida nace en borrador y se
#   contabiliza una vez; contabilizada no cambia ni se borra (Código de Comercio Art. 434: se corrige con una partida de
#   reversión). numero: correlativo por empresa y ejercicio, se asigna al cerrar el mes (NULL hasta entonces).
#   origen + evento: el documento del POS que generó la partida automática (único: no se contabiliza dos veces).
# - cuentas_enlace: qué cuenta usa cada partida automática (clave "caja", "ventas_15", ...), general o por tienda.
# - categorias_gasto: categorías de gasto (caja chica, agua, luz, alquiler...) con su cuenta.
# - errores_contabilizacion: origen que no se pudo contabilizar (se reintenta; no deja cerrar el mes).
#
# Triggers (los primeros del repositorio): la base garantiza que una partida contabilizada cuadra (debe = haber > 0,
# al menos dos líneas, cuentas de movimiento de la empresa, mes abierto) y que no se modifica después.
class CreateLibroMayor < ActiveRecord::Migration[8.1]
  TIPOS_CUENTA = %w[activo pasivo patrimonio ingreso costo gasto].freeze
  TIPOS_PARTIDA = %w[automatica manual apertura ajuste cierre reversion].freeze

  def up
    create_table :cuentas_contables do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.string :codigo, null: false
      t.string :nombre, null: false
      t.string :tipo, null: false
      t.string :naturaleza, null: false
      t.references :padre, foreign_key: { to_table: :cuentas_contables }
      t.integer :nivel, null: false, default: 1
      t.boolean :acepta_movimiento, null: false, default: true
      t.boolean :activa, null: false, default: true
      t.boolean :sistema, null: false, default: false
      t.timestamps

      t.index %i[empresa_id codigo], unique: true
      t.check_constraint "tipo IN (#{lista(TIPOS_CUENTA)})", name: "cuentas_contables_tipo"
      t.check_constraint "naturaleza IN ('deudora','acreedora')", name: "cuentas_contables_naturaleza"
      t.check_constraint "length(codigo) BETWEEN 1 AND 20 AND codigo NOT GLOB '*[^0-9]*'", name: "cuentas_contables_codigo"
      t.check_constraint "nivel BETWEEN 1 AND 8", name: "cuentas_contables_nivel"
      t.check_constraint "acepta_movimiento IN (0,1) AND activa IN (0,1) AND sistema IN (0,1)", name: "cuentas_contables_bool"
    end

    create_table :periodos_contables do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.integer :anio, null: false
      t.integer :mes, null: false
      t.date :fecha_inicio, null: false
      t.date :fecha_fin, null: false
      t.string :estado, null: false, default: "abierto"
      t.datetime :cerrado_at
      t.references :cerrado_por, foreign_key: { to_table: :usuarios }
      t.json :conciliacion, null: false, default: {}
      t.timestamps

      t.index %i[empresa_id anio mes], unique: true
      t.index %i[empresa_id fecha_inicio fecha_fin]
      t.check_constraint "estado IN ('abierto','cerrado')", name: "periodos_contables_estado"
      t.check_constraint "mes BETWEEN 1 AND 12", name: "periodos_contables_mes"
      t.check_constraint "fecha_fin >= fecha_inicio", name: "periodos_contables_rango"
      t.check_constraint "json_valid(conciliacion)", name: "periodos_contables_conciliacion_json"
    end

    create_table :partidas do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.integer :ejercicio, null: false
      t.integer :numero
      t.date :fecha, null: false
      t.date :fecha_origen # fecha real del hecho, si se contabilizó en el mes siguiente (el suyo ya estaba cerrado)
      t.string :concepto, null: false
      t.string :tipo, null: false, default: "manual"
      t.string :estado, null: false, default: "borrador"
      t.string :origen_type
      t.integer :origen_id
      t.string :evento
      t.references :tienda, foreign_key: true
      t.references :sesion_caja, foreign_key: { to_table: :sesiones_caja }
      t.references :revierte_partida, foreign_key: { to_table: :partidas }, index: { unique: true }
      t.references :usuario, foreign_key: true
      t.datetime :contabilizada_at
      t.string :huella
      t.timestamps

      t.index %i[empresa_id fecha]
      t.index %i[empresa_id origen_type origen_id evento], unique: true, where: "origen_type IS NOT NULL",
                                                           name: "idx_partidas_origen"
      t.index %i[empresa_id ejercicio numero], unique: true, where: "numero IS NOT NULL", name: "idx_partidas_numero"
      t.check_constraint "tipo IN (#{lista(TIPOS_PARTIDA)})", name: "partidas_tipo"
      t.check_constraint "estado IN ('borrador','contabilizada')", name: "partidas_estado"
      t.check_constraint "(origen_type IS NULL) = (origen_id IS NULL) AND (origen_type IS NULL) = (evento IS NULL)",
                         name: "partidas_origen_completo"
      t.check_constraint "(estado = 'contabilizada') = (contabilizada_at IS NOT NULL)", name: "partidas_contabilizada_at"
      t.check_constraint "numero IS NULL OR (estado = 'contabilizada' AND numero > 0)", name: "partidas_numero"
      t.check_constraint "length(concepto) BETWEEN 1 AND 500", name: "partidas_concepto"
    end

    create_table :partida_lineas do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.references :partida, null: false, foreign_key: true
      t.references :cuenta_contable, null: false, foreign_key: { to_table: :cuentas_contables }, index: false
      t.integer :debe_centavos, null: false, default: 0
      t.integer :haber_centavos, null: false, default: 0
      t.references :tienda, foreign_key: true # centro de costo
      t.references :cliente, foreign_key: true
      t.references :proveedor, foreign_key: true
      t.string :descripcion
      t.timestamps

      t.index %i[empresa_id cuenta_contable_id partida_id], name: "idx_partida_lineas_cuenta"
      t.check_constraint "debe_centavos >= 0 AND haber_centavos >= 0 AND ((debe_centavos = 0) <> (haber_centavos = 0))",
                         name: "partida_lineas_debe_o_haber"
    end

    create_table :cuentas_enlace do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.string :clave, null: false
      t.references :tienda, foreign_key: true
      t.references :cuenta_contable, null: false, foreign_key: { to_table: :cuentas_contables }
      t.timestamps
    end
    execute "CREATE UNIQUE INDEX idx_cuentas_enlace_clave ON cuentas_enlace (empresa_id, clave, IFNULL(tienda_id, 0))"

    create_table :categorias_gasto do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.string :codigo, null: false
      t.string :nombre, null: false
      t.references :cuenta_contable, null: false, foreign_key: { to_table: :cuentas_contables }
      t.boolean :activa, null: false, default: true
      t.timestamps

      t.index %i[empresa_id codigo], unique: true
      t.check_constraint "activa IN (0,1)", name: "categorias_gasto_activa_bool"
    end

    create_table :errores_contabilizacion do |t|
      t.references :empresa, null: false, foreign_key: true, index: false
      t.string :origen_type, null: false
      t.integer :origen_id, null: false
      t.string :evento, null: false
      t.string :mensaje, null: false
      t.integer :intentos, null: false, default: 1
      t.datetime :resuelto_at
      t.timestamps

      t.index %i[empresa_id origen_type origen_id evento], unique: true, name: "idx_errores_contabilizacion_origen"
      t.check_constraint "intentos > 0", name: "errores_contabilizacion_intentos"
    end

    TRIGGERS.each_value { |sql| execute sql }
  end

  def down
    TRIGGERS.each_key { |nombre| execute "DROP TRIGGER IF EXISTS #{nombre}" }
    drop_table :errores_contabilizacion
    drop_table :categorias_gasto
    drop_table :cuentas_enlace
    drop_table :partida_lineas
    drop_table :partidas
    drop_table :periodos_contables
    drop_table :cuentas_contables
  end

  TRIGGERS = {
    # Una partida nace en borrador: contabilizarla es un paso aparte, que revisan los triggers de abajo.
    partidas_nace_en_borrador: <<~SQL,
      CREATE TRIGGER partidas_nace_en_borrador BEFORE INSERT ON partidas
      WHEN NEW.estado <> 'borrador'
      BEGIN SELECT RAISE(ABORT, 'partida: se crea en borrador y se contabiliza aparte'); END
    SQL
    # Borrador → contabilizada: cuadra, tiene al menos dos líneas, cuentas de movimiento de la empresa y el mes está abierto.
    partidas_contabilizar: <<~SQL,
      CREATE TRIGGER partidas_contabilizar BEFORE UPDATE OF estado ON partidas
      WHEN OLD.estado = 'borrador' AND NEW.estado = 'contabilizada'
      BEGIN
        SELECT CASE
          WHEN (SELECT COUNT(*) FROM partida_lineas WHERE partida_id = NEW.id) < 2
            THEN RAISE(ABORT, 'partida: necesita al menos dos líneas')
          WHEN (SELECT SUM(debe_centavos) FROM partida_lineas WHERE partida_id = NEW.id) <>
               (SELECT SUM(haber_centavos) FROM partida_lineas WHERE partida_id = NEW.id)
            THEN RAISE(ABORT, 'partida: no cuadra (debe <> haber)')
          WHEN (SELECT SUM(debe_centavos) FROM partida_lineas WHERE partida_id = NEW.id) <= 0
            THEN RAISE(ABORT, 'partida: el total es cero')
          WHEN EXISTS (SELECT 1 FROM partida_lineas l JOIN cuentas_contables c ON c.id = l.cuenta_contable_id
                       WHERE l.partida_id = NEW.id AND (c.acepta_movimiento = 0 OR c.empresa_id <> NEW.empresa_id
                                                        OR l.empresa_id <> NEW.empresa_id))
            THEN RAISE(ABORT, 'partida: una cuenta no acepta movimientos o es de otra empresa')
          WHEN NOT EXISTS (SELECT 1 FROM periodos_contables p
                           WHERE p.empresa_id = NEW.empresa_id AND p.estado = 'abierto'
                             AND NEW.fecha BETWEEN p.fecha_inicio AND p.fecha_fin)
            THEN RAISE(ABORT, 'partida: el mes de la fecha está cerrado o no existe')
        END;
      END
    SQL
    # Contabilizada no cambia. Única excepción: asignarle el número al cerrar el mes (numero de NULL a un valor).
    partidas_inmutables: <<~SQL,
      CREATE TRIGGER partidas_inmutables BEFORE UPDATE ON partidas
      WHEN OLD.estado = 'contabilizada' AND NOT (
        OLD.numero IS NULL AND NEW.numero IS NOT NULL AND NEW.estado = OLD.estado AND NEW.empresa_id = OLD.empresa_id
        AND NEW.ejercicio = OLD.ejercicio AND NEW.fecha = OLD.fecha AND NEW.fecha_origen IS OLD.fecha_origen
        AND NEW.concepto = OLD.concepto AND NEW.tipo = OLD.tipo AND NEW.origen_type IS OLD.origen_type
        AND NEW.origen_id IS OLD.origen_id AND NEW.evento IS OLD.evento AND NEW.tienda_id IS OLD.tienda_id
        AND NEW.sesion_caja_id IS OLD.sesion_caja_id AND NEW.revierte_partida_id IS OLD.revierte_partida_id
        AND NEW.usuario_id IS OLD.usuario_id AND NEW.contabilizada_at = OLD.contabilizada_at AND NEW.huella IS OLD.huella
      )
      BEGIN SELECT RAISE(ABORT, 'partida: contabilizada, no se modifica (corrija con una partida de reversión)'); END
    SQL
    partidas_no_se_borran: <<~SQL,
      CREATE TRIGGER partidas_no_se_borran BEFORE DELETE ON partidas
      WHEN OLD.estado = 'contabilizada'
      BEGIN SELECT RAISE(ABORT, 'partida: contabilizada, no se borra'); END
    SQL
    # Las líneas de una partida contabilizada tampoco cambian; las de un borrador son de la misma empresa que la partida.
    partida_lineas_insertar: <<~SQL,
      CREATE TRIGGER partida_lineas_insertar BEFORE INSERT ON partida_lineas
      BEGIN
        SELECT CASE
          WHEN (SELECT estado FROM partidas WHERE id = NEW.partida_id) = 'contabilizada'
            THEN RAISE(ABORT, 'partida: contabilizada, no se le agregan líneas')
          WHEN (SELECT empresa_id FROM partidas WHERE id = NEW.partida_id) <> NEW.empresa_id
            THEN RAISE(ABORT, 'partida: la línea es de otra empresa')
        END;
      END
    SQL
    partida_lineas_modificar: <<~SQL,
      CREATE TRIGGER partida_lineas_modificar BEFORE UPDATE ON partida_lineas
      WHEN (SELECT estado FROM partidas WHERE id = OLD.partida_id) = 'contabilizada'
        OR (SELECT estado FROM partidas WHERE id = NEW.partida_id) = 'contabilizada'
      BEGIN SELECT RAISE(ABORT, 'partida: contabilizada, sus líneas no se modifican'); END
    SQL
    partida_lineas_borrar: <<~SQL
      CREATE TRIGGER partida_lineas_borrar BEFORE DELETE ON partida_lineas
      WHEN (SELECT estado FROM partidas WHERE id = OLD.partida_id) = 'contabilizada'
      BEGIN SELECT RAISE(ABORT, 'partida: contabilizada, sus líneas no se borran'); END
    SQL
  }.freeze

  private
    def lista(valores) = valores.map { |v| "'#{v}'" }.join(",")
end
