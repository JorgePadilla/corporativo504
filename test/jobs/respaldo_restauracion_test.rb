require "test_helper"
require "zlib"

# Criterio "Respaldo: Restaurar la base desde el respaldo". Corre solo con bin/qa --final.
class RespaldoRestauracionTest < ActiveSupport::TestCase
  # VACUUM INTO no corre dentro de una transacción.
  self.use_transactional_tests = false

  # Guarda en disco lo que el job subiría a B2.
  class ClienteFalso
    attr_reader :subidos

    def initialize(directorio)
      @directorio = directorio
      @subidos = {}
    end

    def put_object(bucket:, key:, body:)
      destino = File.join(@directorio, key.tr("/", "_"))
      File.binwrite(destino, body.read)
      @subidos[key] = destino
    end
  end

  test "la base restaurada abre y los totales coinciden" do
    solo_qa_final! :respaldo

    Dir.mktmpdir do |directorio|
      cliente = ClienteFalso.new(directorio)
      job = RespaldoNocturnoJob.new
      job.define_singleton_method(:cliente) { cliente }

      con_tenant(empresas(:principal)) do
        Inventario::Kardex.registrar!(bodega: bodegas(:centro), producto: productos(:arroz), tipo: :compra,
                                      cantidad_milesimas: 12_500, costo_unit_centavos: 1_750, referencia: "RESPALDO", usuario: nil)
      end

      # Un archivo subido (Active Storage) para comprobar que también sale en el respaldo.
      blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("foto de la factura"), filename: "factura.jpg")

      with_env("RESPALDO2_BUCKET" => "prueba") { job.perform }

      fecha = Time.current.strftime("%Y-%m-%d")
      assert_equal [ "diario/#{fecha}/archivos.tar.gz", "diario/#{fecha}/production.sqlite3.gz",
                     "diario/#{fecha}/production_queue.sqlite3.gz" ].sort,
                   cliente.subidos.keys.sort
      contenido = IO.popen([ "tar", "-tzf", cliente.subidos["diario/#{fecha}/archivos.tar.gz"] ], &:read)
      assert_includes contenido, blob.key
      assert_no_match(/\.sqlite3/, contenido)

      restaurada = File.join(directorio, "restaurada.sqlite3")
      Zlib::GzipReader.open(cliente.subidos["diario/#{fecha}/production.sqlite3.gz"]) { |gz| File.binwrite(restaurada, gz.read) }

      db = SQLite3::Database.new(restaurada)
      assert_equal "ok", db.get_first_value("PRAGMA integrity_check")
      conexion = ActiveRecord::Base.connection
      %w[empresas usuarios productos existencias movimientos_inventario facturas].each do |tabla|
        assert_equal conexion.select_value("SELECT COUNT(*) FROM #{tabla}"), db.get_first_value("SELECT COUNT(*) FROM #{tabla}"), tabla
      end
      assert_equal conexion.select_value("SELECT SUM(cantidad_milesimas) FROM existencias"),
                   db.get_first_value("SELECT SUM(cantidad_milesimas) FROM existencias")
      assert_equal conexion.select_value("SELECT SUM(precio_centavos) FROM productos"),
                   db.get_first_value("SELECT SUM(precio_centavos) FROM productos")
    ensure
      db&.close
      blob&.purge
      sin_tenant do
        MovimientoInventario.where(referencia: "RESPALDO").delete_all
        Existencia.where(producto: productos(:arroz)).delete_all
        # Sin transacción: devolver el costo de la fixture para las pruebas que sigan.
        Producto.where(id: productos(:arroz).id).update_all(costo_centavos: 1_700)
      end
    end
  end

  private
    def with_env(variables)
      anteriores = variables.keys.index_with { |k| ENV[k] }
      variables.each { |k, v| ENV[k] = v }
      yield
    ensure
      anteriores.each { |k, v| ENV[k] = v }
    end
end
