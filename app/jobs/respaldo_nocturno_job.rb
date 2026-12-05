# app/jobs/respaldo_nocturno_job.rb
# Segunda copia, independiente de Litestream: una foto completa de la base cada noche
# subida a OTRO proveedor (ej. Backblaze B2). Gem: aws-sdk-s3
#
# Programarlo en config/recurring.yml (Solid Queue):
#   production:
#     respaldo_nocturno:
#       class: RespaldoNocturnoJob
#       schedule: every day at 2am America/Tegucigalpa
class RespaldoNocturnoJob < ApplicationJob
  queue_as :default

  def perform
    fecha   = Time.current.strftime("%Y-%m-%d")
    destino = Rails.root.join("tmp", "respaldo-#{fecha}.sqlite3").to_s
    File.delete(destino) if File.exist?(destino)

    # VACUUM INTO hace una copia consistente sin detener la app
    ActiveRecord::Base.connection.execute("VACUUM INTO #{ActiveRecord::Base.connection.quote(destino)}")

    gz = "#{destino}.gz"
    system("gzip", "-f", destino, exception: true)

    cliente = Aws::S3::Client.new(
      endpoint:          ENV.fetch("RESPALDO2_ENDPOINT"),   # ej. https://s3.us-east-005.backblazeb2.com
      region:            ENV.fetch("RESPALDO2_REGION"),
      access_key_id:     ENV.fetch("RESPALDO2_KEY_ID"),
      secret_access_key: ENV.fetch("RESPALDO2_SECRET")
    )
    File.open(gz, "rb") do |f|
      cliente.put_object(bucket: ENV.fetch("RESPALDO2_BUCKET"), key: "diario/#{fecha}.sqlite3.gz", body: f)
    end
  ensure
    File.delete(gz) if gz && File.exist?(gz)
  end
end
