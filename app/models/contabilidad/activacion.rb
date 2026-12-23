# Deja lista la contabilidad de una empresa: catálogo de la plantilla, cuentas de enlace, categorías de gasto y los
# meses desde la fecha de inicio hasta hoy. La llama la consola plataforma al activar y al reanudar. Idempotente.
# Después encola el barrido de la empresa (Contabilidad::BarridoJob): contabiliza lo ocurrido desde la fecha de inicio.
#
#   Contabilidad::Activacion.new(empresa).ejecutar!
module Contabilidad
  class Activacion
    def initialize(empresa, hoy: Reportes::Periodo.hoy)
      @empresa = empresa
      @hoy = hoy
    end

    def ejecutar!
      raise Error, "La empresa no tiene fecha de inicio de la contabilidad." if @empresa.contabilidad_desde.nil?

      ActsAsTenant.with_tenant(@empresa) do
        CuentaContable.transaction do
          CatalogoBase.instalar!
          mes = @empresa.contabilidad_desde
          while mes <= @hoy
            PeriodoContable.para!(mes)
            mes = mes.next_month
          end
        end
      end
      BarridoJob.perform_later(@empresa.id) if @empresa.contabilidad_activa?
    end
  end
end
