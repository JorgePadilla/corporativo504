# Frente dueño: admin (docs/CONTRATOS.md). Lo que ese frente agrega a Empresa
# (datos del emisor y consola plataforma), para no editar app/models/empresa.rb.
module Empresa::Administracion
  extend ActiveSupport::Concern

  # Campos del emisor (Art. 10 num. 1) que edita el admin de la empresa.
  CAMPOS_EMISOR = %i[razon_social nombre_comercial rtn direccion telefono email].freeze

  # Configuración de las etiquetas de productos (Admin::EtiquetasController). clave_costo: 10 letras para imprimir el
  # costo cifrado (Empresa#costo_en_clave); vacía, la etiqueta no ofrece el costo.
  CAMPOS_ETIQUETAS = %i[formato_etiqueta tamano_etiqueta clave_costo].freeze

  # Límite de descuento (Admin::DescuentosController, Ventas::LimiteDescuento): % de la ganancia de la línea que se
  # puede descontar sin autorización. Vacío (nil) = regla apagada.
  CAMPOS_DESCUENTOS = %i[descuento_libre_pct].freeze

  included do
    validates :descuento_libre_pct, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 100 },
                                    allow_nil: true
  end

  # Datos del Art. 10 num. 1 que faltan para facturar, según invoicehn (Issuer#missing_fields).
  # El RTN se revisa con Invoicehn::Rtn: sin él, invoicehn ni siquiera arma el emisor.
  def faltantes_emisor(tienda: nil)
    faltan = []
    faltan << "RTN de 14 dígitos (Art. 10 num. 1 lit. a)" unless Invoicehn::Rtn.valid?(rtn)
    base = faltan.empty? ? self : dup.tap { |copia| copia.rtn = "0" * Invoicehn::Rtn::LENGTH }
    faltan + base.emisor(tienda: tienda).missing_fields
  end

  def emisor_completo?(tienda: nil) = faltantes_emisor(tienda: tienda).empty?
end
