# app/jobs/respaldo_nocturno_job.rb
# Segunda copia, independiente de Litestream: una foto completa de cada base cada noche
# subida a OTRO proveedor (ej. Backblaze B2). Gem: aws-sdk-s3
#
# Respalda la base principal (storage/production.sqlite3) y la de Solid Queue
# (storage/production_queue.sqlite3), cada una con su VACUUM INTO + gzip + subida:
#   diario/<fecha>/production.sqlite3.gz
#   diario/<fecha>/production_queue.sqlite3.gz
#   diario/<fecha>/archivos.tar.gz   (Active Storage: fotos de facturas de proveedor)
# La caché y el cable no se respaldan. Litestream no copia los archivos subidos: solo este job.
#
# Programado en config/recurring.yml: every day at 2am America/Tegucigalpa.
require "aws-sdk-s3"

class RespaldoNocturnoJob < ApplicationJob
  queue_as :default

  def perform
    fecha = Time.current.strftime("%Y-%m-%d")
    bases.each { |nombre, modelo| respaldar(modelo, nombre, fecha) }
    respaldar_archivos(fecha)
  end

  private
    # nombre del archivo => clase cuya conexión apunta a esa base
    def bases
      { "production" => ActiveRecord::Base, "production_queue" => SolidQueue::Record }
    end

    def respaldar(modelo, nombre, fecha)
      destino = Rails.root.join("tmp", "respaldo-#{nombre}-#{fecha}.sqlite3").to_s
      gz = "#{destino}.gz"
      File.delete(destino) if File.exist?(destino)

      # VACUUM INTO hace una copia consistente sin detener la app. La ruta la arma el job
      # (no viene del usuario) y va como parámetro enlazado.
      modelo.connection.exec_query("VACUUM INTO ?", "Respaldo", [ destino ])
      system("gzip", "-f", destino, exception: true)

      File.open(gz, "rb") do |archivo|
        cliente.put_object(bucket: ENV.fetch("RESPALDO2_BUCKET"), key: "diario/#{fecha}/#{nombre}.sqlite3.gz", body: archivo)
      end
    ensure
      File.delete(destino) if destino && File.exist?(destino)
      File.delete(gz) if gz && File.exist?(gz)
    end

    # Los archivos de Active Storage (servicio Disk) en un .tar.gz, sin las bases de SQLite que viven en la
    # misma carpeta (storage/ en producción) y que ya salieron arriba.
    def respaldar_archivos(fecha)
      raiz = carpeta_archivos
      return unless raiz && File.directory?(raiz)

      tar = Rails.root.join("tmp", "respaldo-archivos-#{fecha}.tar.gz").to_s
      system("tar", "-czf", tar, "--exclude=*.sqlite3*", "-C", raiz, ".", exception: true)
      File.open(tar, "rb") do |archivo|
        cliente.put_object(bucket: ENV.fetch("RESPALDO2_BUCKET"), key: "diario/#{fecha}/archivos.tar.gz", body: archivo)
      end
    ensure
      File.delete(tar) if tar && File.exist?(tar)
    end

    def carpeta_archivos
      servicio = ActiveStorage::Blob.service
      servicio.root.to_s if servicio.respond_to?(:root)
    end

    def cliente
      @cliente ||= Aws::S3::Client.new(
        endpoint:          ENV.fetch("RESPALDO2_ENDPOINT"),   # ej. https://s3.us-east-005.backblazeb2.com
        region:            ENV.fetch("RESPALDO2_REGION"),
        access_key_id:     ENV.fetch("RESPALDO2_KEY_ID"),
        secret_access_key: ENV.fetch("RESPALDO2_SECRET")
      )
    end
end
