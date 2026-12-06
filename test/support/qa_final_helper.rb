# Pruebas lentas o de infraestructura que solo corren con `bin/qa --final` (QA_FINAL=1):
#
#   test "50 ventas simultáneas en 3 cajas" do
#     solo_qa_final! :concurrencia      # etiquetas: :concurrencia, :rendimiento, :respaldo
#     ...
#   end
module QaFinalHelper
  ETIQUETAS = %i[concurrencia rendimiento respaldo].freeze

  def self.activo? = ENV["QA_FINAL"] == "1"

  def solo_qa_final!(etiqueta)
    raise ArgumentError, "Etiqueta desconocida: #{etiqueta.inspect}" unless ETIQUETAS.include?(etiqueta)

    skip "Prueba de #{etiqueta}: corre solo con bin/qa --final" unless QaFinalHelper.activo?
  end
end
