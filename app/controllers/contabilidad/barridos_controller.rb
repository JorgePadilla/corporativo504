# "Contabilizar ahora": corre el barrido (Contabilidad::Barrido) hasta LIMITE documentos; si queda más (un backfill
# grande), lo sigue el job en segundo plano.
module Contabilidad
  class BarridosController < BaseController
    LIMITE = 500

    def create
      authorize [ :contabilidad, :panel ], :contabilizar?
      resultado = Barrido.run!(empresa_contable, limite: LIMITE)
      BarridoJob.perform_later(empresa_contable.id) if resultado.quedan.positive?
      aviso = "Contabilizado: #{resultado}."
      aviso += " El resto se contabiliza en segundo plano." if resultado.quedan.positive?
      redirect_to contabilidad_root_path, (resultado.errores.positive? ? :alert : :notice) => aviso
    end
  end
end
