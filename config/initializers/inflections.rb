# Be sure to restart your server when you modify this file.

# Plurales del español para el dominio. Rails pluraliza con las reglas inglesas
# (locale :en), así que aquí van las palabras del dominio que no terminan en vocal.
# Las tablas compuestas (sesiones_caja, movimientos_inventario, series_documento...)
# no se pueden adivinar: sus modelos declaran table_name y las asociaciones class_name.
ActiveSupport::Inflector.inflections(:en) do |inflect|
  inflect.irregular "sesion", "sesiones"
  inflect.irregular "serie", "series"
  inflect.irregular "rol", "roles"
  inflect.irregular "unidad", "unidades"
  inflect.irregular "proveedor", "proveedores"
  inflect.irregular "emision", "emisiones"
  inflect.irregular "cotizacion", "cotizaciones"
  inflect.irregular "administracion", "administraciones"
  # La regla inglesa datum/data deja igual las palabras en -ta/-ia (nota, venta, membresia...).
  %w[nota venta tarjeta cuenta boleta existencia membresia categoria].each { |w| inflect.irregular w, "#{w}s" }
  inflect.irregular "nota_credito", "notas_credito"
  inflect.irregular "orden_consumo", "ordenes_consumo"
  inflect.irregular "movimiento_caja", "movimientos_caja"
  inflect.irregular "movimiento_inventario", "movimientos_inventario"
  inflect.irregular "sesion_caja", "sesiones_caja"
  inflect.irregular "sesion_usuario", "sesiones_usuario"
  inflect.irregular "serie_documento", "series_documento"
  inflect.irregular "cierre_sesion", "cierres_sesion"
  inflect.irregular "venta_diaria", "ventas_diarias"
  inflect.irregular "nota_credito_diaria", "notas_credito_diarias"
  inflect.irregular "conteo_inventario", "conteos_inventario"
  inflect.irregular "caja_chica", "cajas_chicas"
  inflect.irregular "movimiento_caja_chica", "movimientos_caja_chica"
  inflect.irregular "suscripcion", "suscripciones"
  inflect.irregular "pago_suscripcion", "pagos_suscripcion"
  inflect.irregular "implementacion", "implementaciones" # antes que pago_implementacion: la última regla gana
  inflect.irregular "pago_implementacion", "pagos_implementacion"
  inflect.irregular "acceso_soporte", "accesos_soporte"
  inflect.irregular "autorizacion_descuento", "autorizaciones_descuento"
  # Contabilidad (23 de diciembre de 2026).
  inflect.irregular "cuenta_contable", "cuentas_contables"
  inflect.irregular "periodo_contable", "periodos_contables"
  inflect.irregular "cuenta_enlace", "cuentas_enlace"
  inflect.irregular "categoria_gasto", "categorias_gasto"
  inflect.irregular "error_contabilizacion", "errores_contabilizacion"
  # Contabilidad, fases 4 a 6 (24 de diciembre de 2026).
  inflect.irregular "cuenta_bancaria", "cuentas_bancarias"
  inflect.irregular "movimiento_bancario", "movimientos_bancarios"
  inflect.irregular "conciliacion_bancaria", "conciliaciones_bancarias"
  inflect.irregular "documento_proveedor", "documentos_proveedor"
  inflect.irregular "documento_proveedor_compra", "documento_proveedor_compras"
  inflect.irregular "pago_proveedor", "pagos_proveedor"
  inflect.irregular "declaracion_isv", "declaraciones_isv"
  inflect.irregular "cuenta_por_cobrar", "cuentas_por_cobrar"
  inflect.irregular "abono_cliente", "abonos_cliente"
end
