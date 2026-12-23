# Plantilla del catálogo de cuentas para una PYME hondureña (NIIF para PYMES), con las cuentas de enlace que usan las
# partidas automáticas y las categorías de gasto. Es la práctica común en Honduras (1 Activo, 2 Pasivo, 3 Patrimonio,
# 4 Ingresos, 5 Costos, 6 Gastos); ninguna ley fija los códigos, así que la empresa puede cambiar nombres y agregar
# cuentas (Contabilidad → Catálogo). Las cuentas de la plantilla quedan marcadas `sistema`.
#
#   Contabilidad::CatalogoBase.instalar!   # dentro del tenant; idempotente (no duplica ni cambia lo que ya existe)
module Contabilidad
  module CatalogoBase
    # [código, nombre, acepta_movimiento, naturaleza (nil = la del tipo)]
    CUENTAS = [
      [ "1", "Activo", false ],
      [ "11", "Activo corriente", false ],
      [ "1101", "Efectivo y equivalentes de efectivo", false ],
      [ "110101", "Caja general", true ],
      [ "110102", "Caja chica", true ],
      [ "110103", "Bancos", false ],
      [ "11010301", "Bancos - cuenta principal", true ],
      [ "110104", "Efectivo por clasificar", true ],
      [ "1102", "Cuentas por cobrar", false ],
      [ "110201", "Clientes", true ],
      [ "110202", "Tarjetas por liquidar", true ],
      [ "110203", "Otras cuentas por cobrar", true ],
      [ "1103", "Inventarios", false ],
      [ "110301", "Inventario de mercadería", true ],
      [ "1104", "Impuestos pagados por anticipado", false ],
      [ "110401", "ISV crédito fiscal", true ],
      [ "110402", "Pagos a cuenta de ISR", true ],
      [ "110403", "Retenciones a favor", true ],
      [ "1105", "Gastos pagados por anticipado", false ],
      [ "110501", "Gastos pagados por anticipado", true ],
      [ "12", "Activo no corriente", false ],
      [ "1201", "Propiedad, planta y equipo", false ],
      [ "120101", "Terrenos", true ],
      [ "120102", "Edificios", true ],
      [ "120103", "Mobiliario y equipo", true ],
      [ "120104", "Equipo de cómputo", true ],
      [ "120105", "Vehículos", true ],
      [ "1202", "Depreciación acumulada", false, "acreedora" ],
      [ "120201", "Depreciación acumulada de edificios", true, "acreedora" ],
      [ "120202", "Depreciación acumulada de mobiliario y equipo", true, "acreedora" ],
      [ "120203", "Depreciación acumulada de equipo de cómputo", true, "acreedora" ],
      [ "120204", "Depreciación acumulada de vehículos", true, "acreedora" ],
      [ "1203", "Depósitos en garantía", false ],
      [ "120301", "Depósitos en garantía", true ],
      [ "2", "Pasivo", false ],
      [ "21", "Pasivo corriente", false ],
      [ "2101", "Proveedores", false ],
      [ "210101", "Proveedores locales", true ],
      [ "2102", "Compras recibidas por facturar", false ],
      [ "210201", "Compras recibidas por facturar", true ],
      [ "2103", "Impuestos por pagar", false ],
      [ "210301", "ISV por pagar 15 %", true ],
      [ "210302", "ISV por pagar 18 %", true ],
      [ "210303", "ISV de recibos por facturar", true ],
      [ "210304", "ISR por pagar", true ],
      [ "210305", "Retenciones por pagar", true ],
      [ "2104", "Sueldos y prestaciones por pagar", false ],
      [ "210401", "Sueldos por pagar", true ],
      [ "210402", "IHSS por pagar", true ],
      [ "210403", "RAP por pagar", true ],
      [ "210404", "INFOP por pagar", true ],
      [ "210405", "Prestaciones laborales por pagar", true ],
      [ "2105", "Anticipos de clientes", false ],
      [ "210501", "Anticipos de clientes", true ],
      [ "2106", "Otras cuentas por pagar", false ],
      [ "210601", "Otras cuentas por pagar", true ],
      [ "22", "Pasivo no corriente", false ],
      [ "2201", "Préstamos a largo plazo", false ],
      [ "220101", "Préstamos bancarios", true ],
      [ "3", "Patrimonio", false ],
      [ "31", "Capital y reservas", false ],
      [ "3101", "Capital social", false ],
      [ "310101", "Capital social", true ],
      [ "3102", "Reserva legal", false ],
      [ "310201", "Reserva legal", true ],
      [ "3103", "Utilidades acumuladas", false ],
      [ "310301", "Utilidades acumuladas", true ],
      [ "3104", "Resultado del ejercicio", false ],
      [ "310401", "Resultado del ejercicio", true ],
      [ "3105", "Ajustes de apertura", false ],
      [ "310501", "Ajustes de apertura", true ],
      [ "4", "Ingresos", false ],
      [ "41", "Ingresos de operación", false ],
      [ "4101", "Ventas", false ],
      [ "410101", "Ventas gravadas 15 %", true ],
      [ "410102", "Ventas gravadas 18 %", true ],
      [ "410103", "Ventas exentas", true ],
      [ "410104", "Ventas exoneradas", true ],
      [ "410105", "Ventas con recibo por facturar", true ],
      [ "410106", "Devoluciones sobre ventas", true, "deudora" ],
      [ "42", "Otros ingresos", false ],
      [ "4201", "Otros ingresos", false ],
      [ "420101", "Sobrantes de caja", true ],
      [ "420102", "Sobrantes de inventario", true ],
      [ "420103", "Otros ingresos", true ],
      [ "5", "Costos", false ],
      [ "51", "Costo de ventas", false ],
      [ "5101", "Costo de ventas", false ],
      [ "510101", "Costo de mercadería vendida", true ],
      [ "510102", "Ajuste de valuación de inventario", true ],
      [ "510103", "Consumo interno", true ],
      [ "6", "Gastos", false ],
      [ "61", "Gastos de operación", false ],
      [ "6101", "Gastos de administración y ventas", false ],
      [ "610101", "Sueldos y salarios", true ],
      [ "610102", "Aportes patronales (IHSS, RAP, INFOP)", true ],
      [ "610103", "Alquileres", true ],
      [ "610104", "Energía eléctrica", true ],
      [ "610105", "Agua", true ],
      [ "610106", "Teléfono e internet", true ],
      [ "610107", "Papelería y útiles", true ],
      [ "610108", "Limpieza", true ],
      [ "610109", "Mantenimiento y reparaciones", true ],
      [ "610110", "Combustible y transporte", true ],
      [ "610111", "Alimentación", true ],
      [ "610112", "Mensajería", true ],
      [ "610113", "Honorarios profesionales", true ],
      [ "610114", "Publicidad", true ],
      [ "610115", "Comisiones bancarias y de tarjetas", true ],
      [ "610116", "Faltantes de caja", true ],
      [ "610117", "Pérdidas de inventario", true ],
      [ "610118", "Depreciación", true ],
      [ "610119", "Impuestos y tasas municipales", true ],
      [ "610199", "Otros gastos", true ],
      [ "62", "Gastos financieros", false ],
      [ "6201", "Gastos financieros", false ],
      [ "620101", "Intereses bancarios", true ]
    ].freeze

    # Clave de enlace → [código de la plantilla, para qué sirve]. Las partidas automáticas (fase 2 en adelante) piden la
    # cuenta por clave (CuentaEnlace.cuenta!), así la empresa puede apuntarlas a otras cuentas.
    ENLACES = {
      caja: [ "110101", "Efectivo de las ventas y de la caja" ],
      caja_chica: [ "110102", "Fondo de caja chica" ],
      banco: [ "11010301", "Transferencias recibidas (hasta tener cuentas bancarias)" ],
      efectivo_por_clasificar: [ "110104", "Entradas y salidas de caja sin documento" ],
      clientes: [ "110201", "Ventas al crédito (cuentas por cobrar)" ],
      tarjetas_por_liquidar: [ "110202", "Ventas con tarjeta que el banco aún no deposita" ],
      inventario: [ "110301", "Inventario de mercadería (valor del kardex)" ],
      isv_credito: [ "110401", "ISV pagado en compras con factura" ],
      proveedores: [ "210101", "Cuentas por pagar a proveedores" ],
      compras_por_facturar: [ "210201", "Compras recibidas sin la factura del proveedor" ],
      isv_15: [ "210301", "ISV 15 % de las ventas (débito fiscal)" ],
      isv_18: [ "210302", "ISV 18 % de las ventas (débito fiscal)" ],
      isv_por_facturar: [ "210303", "ISV de los recibos sin facturar" ],
      anticipos_clientes: [ "210501", "Saldo a favor de clientes" ],
      resultado_ejercicio: [ "310401", "Cierre del ejercicio" ],
      utilidades_acumuladas: [ "310301", "Utilidades de ejercicios anteriores" ],
      reserva_legal: [ "310201", "Reserva legal (Código de Comercio Art. 32)" ],
      capital: [ "310101", "Capital social" ],
      apertura: [ "310501", "Diferencia de la partida de apertura" ],
      ventas_15: [ "410101", "Ventas gravadas al 15 %" ],
      ventas_18: [ "410102", "Ventas gravadas al 18 %" ],
      ventas_exentas: [ "410103", "Ventas exentas" ],
      ventas_exoneradas: [ "410104", "Ventas exoneradas" ],
      ventas_por_facturar: [ "410105", "Ventas con recibo sin facturar" ],
      devoluciones: [ "410106", "Notas de crédito" ],
      sobrantes_caja: [ "420101", "Sobrantes en el cierre de caja" ],
      sobrantes_inventario: [ "420102", "Ajustes y conteos que suben el inventario" ],
      otros_ingresos: [ "420103", "Otros ingresos" ],
      costo_ventas: [ "510101", "Costo de lo vendido (kardex)" ],
      ajuste_valuacion: [ "510102", "Diferencias de valuación del inventario" ],
      consumo_interno: [ "510103", "Órdenes de consumo interno" ],
      comisiones_tarjeta: [ "610115", "Comisión del banco en la liquidación de tarjetas" ],
      faltantes_caja: [ "610116", "Faltantes en el cierre de caja" ],
      perdidas_inventario: [ "610117", "Ajustes y conteos que bajan el inventario" ],
      otros_gastos: [ "610199", "Otros gastos" ]
    }.freeze

    # Código → [nombre, cuenta]. Las siete primeras son las de caja chica (MovimientoCajaChica::CATEGORIAS).
    CATEGORIAS_GASTO = {
      "combustible" => [ "Combustible", "610110" ],
      "limpieza" => [ "Limpieza", "610108" ],
      "alimentacion" => [ "Alimentación", "610111" ],
      "mensajeria" => [ "Mensajería", "610112" ],
      "papeleria" => [ "Papelería", "610107" ],
      "mantenimiento" => [ "Mantenimiento", "610109" ],
      "otro" => [ "Otros gastos", "610199" ],
      "agua" => [ "Agua", "610105" ],
      "luz" => [ "Energía eléctrica", "610104" ],
      "alquiler" => [ "Alquiler", "610103" ],
      "internet" => [ "Teléfono e internet", "610106" ],
      "salarios" => [ "Sueldos y salarios", "610101" ],
      "aportes_patronales" => [ "IHSS, RAP e INFOP patronal", "610102" ],
      "honorarios" => [ "Honorarios profesionales", "610113" ],
      "publicidad" => [ "Publicidad", "610114" ],
      "comisiones" => [ "Comisiones bancarias", "610115" ],
      "impuestos_municipales" => [ "Impuestos y tasas municipales", "610119" ]
    }.freeze

    module_function

    def instalar!
      cuentas = CUENTAS.sort_by(&:first).to_h do |codigo, nombre, movimiento, naturaleza|
        cuenta = CuentaContable.find_by(codigo: codigo) ||
                 CuentaContable.create!(codigo: codigo, nombre: nombre, acepta_movimiento: movimiento,
                                        naturaleza: naturaleza, sistema: true)
        [ codigo, cuenta ]
      end

      ENLACES.each do |clave, (codigo, _uso)|
        next if CuentaEnlace.exists?(clave: clave.to_s, tienda_id: nil)

        CuentaEnlace.create!(clave: clave.to_s, cuenta_contable: cuentas.fetch(codigo))
      end

      CATEGORIAS_GASTO.each do |codigo, (nombre, cuenta)|
        next if CategoriaGasto.exists?(codigo: codigo)

        CategoriaGasto.create!(codigo: codigo, nombre: nombre, cuenta_contable: cuentas.fetch(cuenta))
      end
    end

    def uso_del_enlace(clave) = ENLACES.dig(clave.to_sym, 1)
  end
end
