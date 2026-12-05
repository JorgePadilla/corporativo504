# Requisitos fiscales del SAR (investigación, diciembre 2026)

Resumen de lo que exige la norma hondureña a un POS web que imprime en papel térmico de 80 mm.
Fuentes: el texto consolidado del SAR y la gem `invoicehn` (Jorge Padilla). Las dos coinciden en todo lo de abajo
salvo donde se indica. Ya está aplicado al esquema y al plan; lo que falta decidir está en "Pendientes" de `docs/DECISIONES.md`.

## Norma
- Reglamento del Régimen de Facturación: Acuerdo 481-2017, reformado por los Acuerdos 609-2017, 725-2018 y 817-2018.
  El SAR publica un texto consolidado (julio 2020). No se encontraron reformas posteriores (no confirmado).
- Ley del Impuesto Sobre Ventas: tasa general 15 %; 18 % para bebidas alcohólicas, cerveza, cigarrillos
  y boletos aéreos de clase ejecutiva (Decreto 278-2013).

## Qué es cada negocio ante el SAR
- Cada negocio cliente se inscribe como **autoimpresor por sistema computarizado** (probablemente "en red", con un solo servidor).
  Lo pide él, no nosotros: registro del sistema (Art. 47), declaración jurada (Art. 53) y solicitud en la Oficina Virtual (formulario SAR-927).
- El Reglamento no pide certificar al proveedor del software. Cómo trata el SAR un servidor en la nube: no confirmado.
- El sistema debe cumplir el Art. 53: integración con inventario o contabilidad (nuestro kardex), controles de auditoría,
  persistencia de datos y **exportación de archivos de texto** para el SAR.

## Qué emite el POS
- **Factura (01)**, no Ticket. El Ticket (09) es solo para máquinas registradoras con memoria fiscal.
  El "ticket de 80 mm" del plan es una Factura impresa en 80 mm.
- Nota de Crédito (06) para devoluciones y descuentos posteriores; Nota de Débito (07). Cada tipo lleva su propio CAI y su propia serie.
- Un documento por venta: la excepción de ventas de hasta L 50 no aplica a sistemas computarizados (Art. 9 del Reglamento).

## Papel térmico (Art. 38 reformado)
Texto del Reglamento consolidado:
> Los Comprobantes Fiscales y Documento Complementarios pueden emitirse en papel térmico, previa presentación a la
> Administración Tributaria de una certificación emitida por el proveedor que contenga las especificaciones técnicas
> del papel térmico y garantía de la impresión en el mismo permite conservar la información por un plazo no menor
> de 5 años en condiciones aceptables de almacenamiento [...]

- La certificación la emite **el proveedor** y el negocio la presenta al SAR **antes** de usar el papel.
  Si nosotros revendemos el papel, el proveedor somos nosotros. Si una ficha de fabricante o una compra en Amazon
  basta como certificación: no confirmado.
- Quien emite en papel térmico además entrega al SAR resúmenes de ventas cuando el SAR lo pida.
- Si no, la factura no sirve al comprador como gasto deducible ni crédito fiscal.
- La copia del emisor puede ser electrónica si se genera al mismo tiempo que el original.

## Contenido de la Factura (Arts. 10 y 11)
- **Emisor (7 datos):** RTN, razón social, nombre comercial, dirección de casa matriz, dirección del establecimiento, teléfono, correo.
- **Fijos:** la palabra "Factura", CAI, fecha límite de emisión, rango autorizado, destino de ejemplares (Original: Cliente / Copia: Emisor).
- **Correlativo:** `NNN-NNN-NN-NNNNNNNN` = establecimiento (casa matriz 000) - punto de emisión - tipo de documento - número. Los códigos los asigna el SAR.
- **Cliente:** nombre y RTN, o la leyenda `CONSUMIDOR FINAL`. Si la venta pasa de **L 10,000**, nombre y documento de identidad.
- **Cliente exonerado:** número de orden de compra exenta, constancia del Registro de Exonerados y registro de la SAG.
- **Desglose:** exento, exonerado, gravado 15 %, gravado 18 %, ISV 15 %, ISV 18 %, **descuentos y rebajas** (obligatorio desde el 725-2018).
- **Total en letras:** obligatorio cuando el comprador tiene RTN; la gem lo imprime siempre.
- "La factura es beneficio de todos, exíjala" **no** es obligatoria.

## ISV y redondeo
- **Precio al consumidor final con ISV incluido** (Art. 7 de la Ley del ISV).
- **Redondeo (Art. 9 de la Ley del ISV):** medio centavo hacia arriba. Cobrar el impuesto fuera de esa regla "se considerará como hurto".
- Los descuentos reducen la base gravable (Art. 3 de la Ley del ISV).
- La gem calcula el ISV una vez por tarifa sobre la suma de las bases, no línea por línea.

## Anulación, sobrantes y conservación
- **Anulación (Art. 41):** se marca `ANULADA`, se conserva el número y se guardan original y copia.
- **Documentos no usados (Art. 42):** se avisan al SAR en los primeros 10 días hábiles del mes siguiente (vencimiento, falla, baja de un punto de emisión).
- **Conservación (Art. 43):** el plazo del Código Tributario (5 años para inscritos en el RTN, según el texto encontrado; no confirmado).

## CAI
- Por punto de emisión y por tipo de documento. Vigencia máxima de **1 año**.
- Se puede pedir uno nuevo al agotar el rango o dentro de los 2 meses antes de la fecha límite.
- Sin CAI vigente, solo se puede facturar con talonarios de una imprenta certificada (Art. 55).

## Facturación electrónica
- El Reglamento la prevé (código CAEE), pero no se encontró ninguna norma que la haga obligatoria a diciembre de 2026 (no confirmado).

## Fuentes
- SAR, texto consolidado del Acuerdo 481-2017: https://www.sar.gob.hn/download/texto-consolidado-reglamento-del-regimen-de-facturacion-otros-documentos-fiscales-y-registro-fiscal-de-imprentas-contenido-en-el-acuerdo-481-2017-segun-acuerdos-609-2017-725-2018-y-817-2018/
- SAR, página de Facturación: https://www.sar.gob.hn/facturacion/
- Acuerdo 481-2017 original: https://www.rsm.global/honduras/sites/default/files/media/acuerdo-481-2017-facturacion.pdf
- Acuerdo 725-2018: https://www.tsc.gob.hn/web/leyes/Acuerdo-725-2018.pdf
- Acuerdo 817-2018: https://www.tsc.gob.hn/web/leyes/Acuerdo-817-2018.pdf
- Decreto 278-2013: https://faolex.fao.org/docs/pdf/hon153196.pdf
- Ley del ISV (compilación TSC): https://www.tsc.gob.hn/web/leyes/LEY_DE_IMPUESTO_SOBRE_VENTA.pdf
- Guía SAR de autorización como autoimpresor: https://www.sar.gob.hn/download/ayuda-solicitud-de-autorizacion-de-impresion-por-imprenta-y-auto-impresor-2025/
- Gem `invoicehn` 0.2.0: https://rubygems.org/gems/invoicehn
