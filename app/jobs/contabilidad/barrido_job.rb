# Corre el barrido de contabilidad (Contabilidad::Barrido). Sin empresa: todas las que tienen el módulo activo
# (config/recurring.yml, cada 5 minutos). Con empresa: solo esa (al activar o reanudar: el backfill desde la fecha de
# inicio, que se retoma solo si se corta, porque el barrido siempre sigue desde lo que falta).
module Contabilidad
  class BarridoJob < ApplicationJob
    queue_as :default
    limits_concurrency to: 1, key: ->(empresa_id = nil) { "contabilidad-barrido-#{empresa_id || "todas"}" } if respond_to?(:limits_concurrency)

    def perform(empresa_id = nil)
      empresas = Empresa.where.not(contabilidad_desde: nil).where(contabilidad_pausada_at: nil)
      empresas = empresas.where(id: empresa_id) if empresa_id
      empresas.find_each { |empresa| Barrido.run!(empresa) }
    end
  end
end
