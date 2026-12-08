# Frente caja-chica. Saldo de varias cajas chicas con una sola consulta (lista de /caja_chica y aviso del Panel),
# con la misma cuenta que CajaChica#saldo_centavos: fondo − gastos + reposiciones ± ajustes (el ajuste lleva signo).
#
#   CajaChica::Saldos.de(cajas)                         # => { caja_chica_id => saldo_centavos }
#   CajaChica::Saldos.de(cajas, antes_de: rango.begin)  # saldo con los movimientos anteriores a ese instante
#   CajaChica::Saldos.baja?(caja, saldo)                # saldo bajo el 20 % del fondo
#
# El fondo es el de hoy: si el admin lo cambió, el saldo de una fecha pasada se calcula con el fondo nuevo.
module CajaChica::Saldos
  PORCENTAJE_BAJO = 20

  module_function

  def de(cajas, antes_de: nil)
    cajas = Array(cajas)
    return {} if cajas.empty?

    movimientos = MovimientoCajaChica.where(caja_chica_id: cajas.map(&:id))
    movimientos = movimientos.where(created_at: ...antes_de) if antes_de
    sumas = movimientos.group(:caja_chica_id, :tipo).sum(:monto_centavos)
    cajas.to_h do |caja|
      gastos = sumas.fetch([ caja.id, "gasto" ], 0)
      entradas = sumas.fetch([ caja.id, "reposicion" ], 0) + sumas.fetch([ caja.id, "ajuste" ], 0)
      [ caja.id, caja.fondo_centavos - gastos + entradas ]
    end
  end

  def saldo(caja, antes_de: nil) = de([ caja ], antes_de:).fetch(caja.id)

  def baja?(caja, saldo_centavos) = saldo_centavos * 100 < caja.fondo_centavos * PORCENTAJE_BAJO
end
