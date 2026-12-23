# Límite del descuento de una línea de venta según la ganancia (docs/DECISIONES.md, 22 de diciembre de 2026).
# La regla la enciende el admin con empresas.descuento_libre_pct (NULL = apagada: el descuento va de 0 al valor de la
# línea, como siempre).
#
#   limite = Ventas::LimiteDescuento.new(porcentaje: 50)
#   linea = limite.linea(producto:, cantidad_milesimas: 1_000, descuento_centavos: 4_000, costo_unit_centavos: 10_000)
#   linea.ganancia # 5_652: sin ISV (base 15_652 − costo 10_000)
#   linea.libre    # 3_249: lo más que cualquiera que vende puede descontar (con ISV), sin autorización
#   linea.maximo   # 17_900: lo más que se puede descontar aun con autorización (deja L 1.00 por unidad)
#   linea.requiere_autorizacion?  # true (4_000 > 3_249)
#   linea.bajo_piso?              # false
#
# Todo en centavos enteros, sin ISV para la ganancia (el ISV cobrado no es ganancia; el costo no lleva ISV):
#   valor     = precio × cantidad (con ISV, redondeado como invoicehn: Ventas::Cobrar.valor_linea)
#   base      = valor × 100 / (100 + tasa)            medio centavo hacia arriba; tasa: g15 15, g18 18, exento 0
#   costo     = costo unitario × cantidad             medio centavo hacia arriba
#   ganancia  = base − costo                          (negativa si se vende bajo costo)
#   libre     = ⌊ máx(ganancia, 0) × % × (100 + tasa) / 10 000 ⌋   el % de la ganancia, llevado a lempiras con ISV
#   piso      = ⌈ 100 × cantidad / 1000 ⌉             L 1.00 por unidad (por milésima de unidad en las fraccionadas)
#   maximo    = máx(valor − piso, 0)
# El descuento que escribe el cajero ya lleva ISV (se resta del precio con ISV): se compara con `libre` y `maximo`
# sin convertir. Una sola división al final (⌊ ⌋) para que el límite nunca pase del % pedido.
# Costo 0 (producto sin costo registrado): ganancia = base. Costo sobre el precio: libre = 0, todo descuento pide PIN.
class Ventas::LimiteDescuento
  TASAS = { "g15" => 15, "g18" => 18, "exento" => 0 }.freeze
  PISO_POR_UNIDAD_CENTAVOS = 100

  Linea = Data.define(:producto, :valor, :ganancia, :descuento, :libre, :maximo) do
    def requiere_autorizacion? = descuento > libre
    def bajo_piso? = descuento > maximo
  end

  attr_reader :porcentaje

  def self.de(empresa) = new(porcentaje: empresa.descuento_libre_pct)

  def initialize(porcentaje:)
    unless porcentaje.nil? || (porcentaje.is_a?(Integer) && porcentaje.between?(0, 100))
      raise ArgumentError, "porcentaje es nil o un entero de 0 a 100"
    end

    @porcentaje = porcentaje
  end

  def activo? = !porcentaje.nil?

  def linea(producto:, cantidad_milesimas:, descuento_centavos:, costo_unit_centavos:)
    valor = Ventas::Cobrar.valor_linea(producto.precio_centavos, cantidad_milesimas)
    tasa = TASAS.fetch(producto.tipo_isv.to_s)
    base = dividir_redondeando(valor * 100, 100 + tasa)
    costo = dividir_redondeando(costo_unit_centavos * cantidad_milesimas, Cantidad::ESCALA)
    ganancia = base - costo
    libre = [ ganancia, 0 ].max * porcentaje.to_i * (100 + tasa) / 10_000
    piso = -(-PISO_POR_UNIDAD_CENTAVOS * cantidad_milesimas / Cantidad::ESCALA) # techo
    Linea.new(producto: producto, valor: valor, ganancia: ganancia, descuento: descuento_centavos, libre: libre,
              maximo: [ valor - piso, 0 ].max)
  end

  private
    # a / b con medio hacia arriba (a ≥ 0, b > 0).
    def dividir_redondeando(a, b) = (a * 2 + b) / (b * 2)
end
