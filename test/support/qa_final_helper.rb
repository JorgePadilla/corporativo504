# Pruebas lentas o de infraestructura que solo corren con `bin/qa --final` (QA_FINAL=1):
#
#   test "50 ventas simultáneas en 3 cajas" do
#     solo_qa_final! :concurrencia      # etiquetas: :concurrencia, :rendimiento, :respaldo
#     ...
#   end
#
# CI de GitHub corre `bin/qa --final` con QA_SIN_RENDIMIENTO=1: concurrencia y respaldo corren en cada PR, y las
# de :rendimiento (tiempos) se saltan porque las máquinas compartidas de CI no dan tiempos confiables.
# (No se usa ENV["CI"]: bin/ci lo fija siempre, también en local.)
module QaFinalHelper
  ETIQUETAS = %i[concurrencia rendimiento respaldo].freeze

  def self.activo? = ENV["QA_FINAL"] == "1"
  def self.sin_rendimiento? = ENV["QA_SIN_RENDIMIENTO"] == "1"

  def solo_qa_final!(etiqueta)
    raise ArgumentError, "Etiqueta desconocida: #{etiqueta.inspect}" unless ETIQUETAS.include?(etiqueta)

    skip "Prueba de #{etiqueta}: corre solo con bin/qa --final" unless QaFinalHelper.activo?
    skip "Prueba de rendimiento: no corre en CI (QA_SIN_RENDIMIENTO=1)" if etiqueta == :rendimiento && QaFinalHelper.sin_rendimiento?
  end
end
