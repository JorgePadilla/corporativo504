# Lo que el store de invoicehn necesita además del documento para insertar la factura completa:
# la sesión de caja (y con ella caja y tienda), quien emite, el Cliente del catálogo (si hay),
# la Factura que referencia una nota de crédito y las líneas de la venta (para el producto de cada item).
#
#   Facturacion::Contexto.new(sesion_caja:, usuario:, cliente: nil, referencia: nil, lineas: [])
#
# `lineas` va en el mismo orden que las líneas del documento; cada una es un Hash con `:producto`
# (o nil para una línea fuera del catálogo, como las de las pruebas de contrato de invoicehn).
Facturacion::Contexto = Data.define(:sesion_caja, :usuario, :cliente, :referencia, :lineas) do
  def initialize(sesion_caja:, usuario: nil, cliente: nil, referencia: nil, lineas: [])
    super(sesion_caja:, usuario: usuario || sesion_caja.usuario, cliente:, referencia:, lineas: Array(lineas))
  end

  def caja = sesion_caja.caja
  def tienda = caja.tienda
end
