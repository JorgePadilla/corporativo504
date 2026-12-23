require "test_helper"

# Los triggers de la base (migración 20261223000028): aunque el código se equivoque o alguien escriba directo en la
# base, una partida contabilizada cuadra y no cambia.
class Contabilidad::TriggersTest < ActiveSupport::TestCase
  TRIGGERS = %w[partidas_nace_en_borrador partidas_contabilizar partidas_inmutables partidas_no_se_borran
                partida_lineas_insertar partida_lineas_modificar partida_lineas_borrar].freeze

  setup do
    @empresa = empresas(:principal)
    activar_contabilidad!(@empresa)
  end

  def en_tenant(&) = con_tenant(@empresa, &)
  def cuenta(codigo) = CuentaContable.codigo!(codigo)

  def borrador(lineas)
    Partida.create!(fecha: Reportes::Periodo.hoy, concepto: "Borrador",
                    lineas_attributes: lineas.map { |codigo, debe, haber| { cuenta_contable: cuenta(codigo), debe_centavos: debe, haber_centavos: haber } })
  end

  # El mensaje del trigger llega de SQLite como bytes (BINARY): se lee como UTF-8.
  def rechazo(&) = assert_raises(ActiveRecord::StatementInvalid, &).message.dup.force_encoding(Encoding::UTF_8)
  def contabilizar_directo(partida) = partida.update_columns(estado: "contabilizada", contabilizada_at: Time.current)

  test "db/structure.sql los trae y la base de pruebas (cargada desde ese archivo) los tiene" do
    estructura = Rails.root.join("db/structure.sql").read
    TRIGGERS.each { |nombre| assert_includes estructura, "CREATE TRIGGER #{nombre} ", nombre }
    en_la_base = ActiveRecord::Base.connection.select_values("SELECT name FROM sqlite_master WHERE type = 'trigger'")
    assert_empty TRIGGERS - en_la_base
  end

  test "no se crea una partida ya contabilizada" do
    en_tenant do
      mensaje = rechazo do
        Partida.insert_all!([ { empresa_id: @empresa.id, ejercicio: 2026, fecha: Reportes::Periodo.hoy, concepto: "x",
                                tipo: "manual", estado: "contabilizada", contabilizada_at: Time.current } ])
      end
      assert_match "se crea en borrador", mensaje
    end
  end

  test "la base rechaza contabilizar una partida descuadrada, con una sola línea o en un mes cerrado" do
    en_tenant do
      assert_match "no cuadra", rechazo { contabilizar_directo(borrador([ [ "110101", 100, 0 ], [ "310101", 0, 90 ] ])) }
      assert_match "dos líneas", rechazo { contabilizar_directo(borrador([ [ "110101", 100, 0 ] ])) }

      partida = borrador([ [ "110101", 100, 0 ], [ "310101", 0, 100 ] ])
      PeriodoContable.de(partida.fecha).update!(estado: "cerrado")
      assert_match "cerrado", rechazo { contabilizar_directo(partida) }
      error = assert_raises(Contabilidad::Error) { partida.reload.contabilizar! }
      assert_match "cerrado", error.message
    end
  end

  test "la base rechaza una cuenta de grupo" do
    en_tenant do
      partida = borrador([ [ "110101", 100, 0 ], [ "310101", 0, 100 ] ])
      PartidaLinea.where(partida: partida).first.update_columns(cuenta_contable_id: cuenta("1101").id)
      assert_match "no acepta movimientos", rechazo { contabilizar_directo(partida) }
    end
  end

  test "contabilizada: ni la partida ni sus líneas cambian ni se borran; solo se le asigna el número una vez" do
    partida = contabilizar!(@empresa, [ [ "110101", 100, 0 ], [ "310101", 0, 100 ] ])
    en_tenant do
      linea = partida.lineas.first
      rechazo { partida.update_columns(concepto: "Otro") }
      rechazo { partida.update_columns(fecha: partida.fecha - 1) }
      rechazo { linea.update_columns(debe_centavos: 200) }
      rechazo { PartidaLinea.where(id: linea.id).delete_all }
      rechazo { PartidaLinea.insert_all!([ { empresa_id: @empresa.id, partida_id: partida.id, cuenta_contable_id: linea.cuenta_contable_id,
                                             debe_centavos: 5, haber_centavos: 0, created_at: Time.current, updated_at: Time.current } ]) }
      rechazo { Partida.where(id: partida.id).delete_all }
      assert_raises(ActiveRecord::ReadOnlyRecord) { partida.destroy }
      refute partida.reload.update(concepto: "Otro")

      partida.update_columns(numero: 1)
      rechazo { partida.update_columns(numero: 2) }
      assert_equal 1, partida.reload.numero
    end
  end

  test "un borrador se edita y se borra" do
    en_tenant do
      partida = borrador([ [ "110101", 100, 0 ], [ "310101", 0, 100 ] ])
      partida.lineas.first.update!(debe_centavos: 150)
      partida.lineas.last.update!(haber_centavos: 150)
      assert_difference -> { Partida.count } => -1, -> { PartidaLinea.count } => -2 do
        partida.destroy
      end
    end
  end
end
