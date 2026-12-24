# Matriz de permisos por rol (docs/DECISIONES.md, "Permisos por rol"), como datos.
# Las políticas de cada frente preguntan Permisos.permite?(rol, :accion); nunca comparan roles a mano.
#
#   admin       todo: usuarios, CAI, tiendas, cajas, configuración, más lo de abajo
#   supervisor  vender, abrir y cerrar cualquier caja de su tienda, anular facturas, notas de crédito,
#               reportes y cifras de ventas, ver inventario, aprobar diferencias de cierre, autorizar descuentos
#   cajero      vender, abrir y cerrar SU caja, ver productos y precios, reimprimir SUS facturas
#               (no anula, no ve reportes ni cifras de ventas, no ajusta inventario)
#   bodeguero   productos, compras, ajustes, traslados, kardex (no vende, no ve reportes ni cifras de ventas)
#   contador    módulo de contabilidad (libros, partidas, cierres de mes, proveedores, bancos) y, en solo lectura,
#               facturas, inventario, kardex, reportes y cifras de ventas (no vende ni abre caja). Solo existe en
#               empresas con el módulo (Empresa::Contabilidad); las políticas de contabilidad piden además contabilidad?.
#
# Una acción nueva se agrega aquí (archivo de la fundación) con su prueba en test/policies/permisos_test.rb.
module Permisos
  TODOS = %w[admin supervisor cajero bodeguero contador].freeze

  MATRIZ = {
    # Panel y catálogo
    ver_panel:                  TODOS,
    ver_productos:              TODOS,                                  # productos y precios
    # Venta y caja
    vender:                     %w[admin supervisor cajero],
    operar_caja_propia:         %w[admin supervisor cajero],            # abrir y cerrar SU caja
    operar_cajas_tienda:        %w[admin supervisor],                   # abrir y cerrar cualquier caja de su tienda
    registrar_movimientos_caja: %w[admin supervisor cajero],            # entradas y salidas del turno
    aprobar_diferencias_cierre: %w[admin supervisor],
    autorizar_descuentos:       %w[admin supervisor],                   # con su PIN, el descuento que pasa del límite (Ventas::LimiteDescuento)
    # Fiscal
    ver_facturas:               %w[admin supervisor contador],
    reimprimir_facturas_propias: %w[admin supervisor cajero],           # fiscal: solo facturas de las sesiones de caja propias
    anular_facturas:            %w[admin supervisor],
    anular_recibos:             %w[admin supervisor],                   # recibo sin CAI pendiente: devuelve stock
    emitir_notas_credito:       %w[admin supervisor],
    exportar_sar:               %w[admin contador],
    # Inventario
    ver_inventario:             %w[admin supervisor bodeguero contador], # existencias por bodega
    gestionar_productos:        %w[admin bodeguero],
    importar_productos:         %w[admin],                              # carga masiva de productos desde un CSV
    registrar_compras:          %w[admin bodeguero],
    ajustar_inventario:         %w[admin bodeguero],
    registrar_consumo:          %w[admin bodeguero],                   # órdenes de consumo interno (insumos)
    trasladar_inventario:       %w[admin bodeguero],
    ver_kardex:                 %w[admin supervisor bodeguero contador],
    imprimir_etiquetas:         %w[admin supervisor bodeguero],         # etiquetas con QR o Code 128 para los productos
    gestionar_proveedores:      %w[admin bodeguero],                    # proveedores con código (va en la etiqueta)
    contar_inventario:          %w[admin supervisor bodeguero],         # conteo físico con la pistola
    aplicar_conteo:             %w[admin],                              # convertir las diferencias del conteo en ajustes
    # Caja chica (fondo de la tienda aparte del efectivo de ventas)
    usar_caja_chica:            %w[admin supervisor],                   # ver saldo, registrar gastos y reposiciones
    administrar_caja_chica:     %w[admin],                              # crear la caja chica, cambiar el fondo, ajustes
    # Reportes
    ver_reportes:               %w[admin supervisor contador],
    ver_ventas:                 %w[admin supervisor contador],          # toda cifra de ventas (panel incluido)
    ver_utilidad:               %w[admin contador],                     # costo, utilidad y margen (reporte administrativo)
    # Contabilidad (módulo por empresa, docs/DECISIONES.md del 23 de diciembre de 2026)
    ver_contabilidad:           %w[admin contador],                     # libros, balanza, estados financieros, cuadre
    registrar_partidas:         %w[admin contador],                     # partidas manuales y reversiones
    cerrar_periodos:            %w[admin contador],                     # cerrar el mes (numera las partidas)
    reabrir_periodos:           %w[admin],                              # reabrir un mes cerrado, con motivo
    configurar_contabilidad:    %w[admin contador],                     # catálogo de cuentas, cuentas de enlace, categorías
    registrar_documentos_proveedor: %w[admin contador],                 # facturas de compra y gastos (agua, luz, ...)
    registrar_pagos_proveedor:  %w[admin contador],
    gestionar_bancos:           %w[admin contador],                     # cuentas bancarias, depósitos, conciliación
    registrar_abonos_cliente:   %w[admin supervisor contador],          # cobros de cuentas por cobrar
    # Administración de la empresa
    gestionar_usuarios:         %w[admin],
    gestionar_cai:              %w[admin],
    gestionar_tiendas:          %w[admin],
    gestionar_cajas:            %w[admin],
    gestionar_bodegas:          %w[admin],
    configurar_empresa:         %w[admin]
  }.transform_values(&:freeze).freeze

  module_function

  # rol: "admin" | "supervisor" | "cajero" | "bodeguero" | "contador" | nil. Acción desconocida => KeyError
  # (un typo falla en voz alta en vez de negar en silencio).
  def permite?(rol, accion)
    roles = MATRIZ.fetch(accion.to_sym) { raise KeyError, "Acción de permisos desconocida: #{accion.inspect}" }
    rol.present? && roles.include?(rol.to_s)
  end

  def acciones = MATRIZ.keys
  def acciones_de(rol) = MATRIZ.select { |_accion, roles| roles.include?(rol.to_s) }.keys
end
