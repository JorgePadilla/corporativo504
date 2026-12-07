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

## Exenciones y tarifas del ISV (investigado el 6 de diciembre de 2026)

**Fuente principal:** el texto consolidado de la Ley del Impuesto Sobre Ventas del SAR, actualizado hasta el Decreto 59-2022 (`docs/fuentes/isv/`). Revisé los títulos de los decretos de 2023 a 2026 publicados por el SAR y descargué los de 2025 y 2026 que no se entendían por el título: ninguno toca el Art. 15, el Anexo I ni el Art. 6. La Ley de Justicia Tributaria no se ha aprobado: así lo dice SEFIN en el Proyecto de Presupuesto 2026, en el apartado de gasto tributario.

### Tarifas (Art. 6)
- **15 %:** la tarifa general.
- **18 %:** "cerveza, aguardiente, licor compuesto y otras bebidas alcohólicas, cigarrillos", y los boletos aéreos en clase ejecutiva o primera.
  - Los demás productos de tabaco y las gaseosas van al 15 %.

### Exentos (Art. 15)
- **a) Canasta básica: el listado del Anexo I** (Acuerdo Ejecutivo 005-2014, aprobado por el Decreto 4-2014, con las reformas del Acuerdo 017-2017 y del Acuerdo 352-2022 ratificado por el Decreto 59-2022). Tiene 273 numerales. En las secciones "ilustrativas" manda la partida arancelaria; en la lista específica, la descripción del producto. Numerales que usa el demo:
  - arroz 146-152, frijol rojo 142, maíz 144-145, azúcar no refinada 168-170
  - leche fluida 50-56, cuajada 60, queso blanco seco 64, huevos 68
  - tomate 70, cebolla 71-73, plátano 107-108
  - café molido hasta 1 lb 136 (no descafeinado, saborizado, gourmet ni instantáneo)
  - harina de maíz 156, manteca 159-160
  - pastas sin huevo y no integrales 171-177, galletas dulces no enlatadas 178, pan blanco 179
  - tortillas 208-209, jugos naturales de las frutas listadas 215-223, sal 226
  - agua en bolsa de hasta 500 ml o en botellón de 5 galones 227-228
  - frijoles molidos refrigerados o congelados 234-235 (no los enlatados ni los de pouch)
  - cloro 241-243
- **b)** "Los productos farmacéuticos para uso humano, incluyendo el material de curación quirúrgico y las jeringas".
- **d) Servicios:**
  - "honorarios profesionales obtenidos por personas naturales" (se documentan con Recibo por Honorarios)
  - enseñanza, hospitalización y ambulancias, laboratorios clínicos
  - "servicios radiológicos y demás servicios médicos, de diagnóstico y quirúrgicos, exceptuando los servicios de tratamiento de belleza estética como ser: spa, liposucción con laser y similares"
  - El Acuerdo 424-2018 (instructivo del literal d) lo repite en su Art. 1, num. 8, y en su Art. 2 deja fuera lo estético. Su Art. 3 pide documentar los servicios exentos con FACTURA.
  - No hay ningún trámite previo: lo único que se exige es separar en la factura los valores exentos de los gravados (Acuerdo 481-2017, Art. 11).
- **No están en el Anexo I, así que van al 15 %:** aceite, salsas, sardinas, consomé, gaseosas, agua embotellada en otras presentaciones, jabón, papel higiénico, champú, **pasta dental, cepillo dental, hilo dental, enjuague bucal** y boquitas.

### Clínicas dentales (pendiente de confirmar)
- **Ninguna norma nombra la odontología.** Leerla como parte de "demás servicios médicos, de diagnóstico y quirúrgicos" es lo razonable, porque incluye diagnóstico, radiografías y cirugía oral. Por eso el demo factura exentos la consulta, la limpieza y la restauración.
- **El blanqueamiento y las carillas puramente estéticas** entran en "tratamiento de belleza estética" y van al **15 %**.
- **Una clínica S. de R.L.** no puede usar la exención de honorarios, que es solo de personas naturales. Su base es "demás servicios médicos". Si el SAR no los considera médicos, irían al 15 %. **Antes de facturar exento: consultarlo con el contador o pedir una consulta al SAR.**
- **Enjuague medicado** (por ejemplo, con clorhexidina): podría ser "producto farmacéutico" exento si su registro sanitario en ARSA es de medicamento. Si está registrado como higiene o cosmético, va al 15 %. Sin confirmar.

### Fuentes
- Ley del ISV, texto consolidado del SAR hasta el Decreto 59-2022: https://www.sar.gob.hn/download/texto-consolidado-ley-del-impuesto-sobre-ventas-decreto-ley-numero-24-actualizado-hasta-el-decreto-legislativo-no-59-2022/
- Acuerdo 424-2018, instructivo del Art. 15 d): https://www.sar.gob.hn/download/acuerdo-424-2018-no-34611-del-9-de-abril-de-2018-instructivo-tributario-aduanero-para-la-aplicacion-del-articulo-15-literal-d-de-la-ley-isv/
- Decreto 59-2022, que ratifica el Acuerdo 352-2022 (café): https://www.sar.gob.hn/download/decreto-no-59-2022-articulo-1-ratificar-en-todas-y-cada-una-de-sus-partes-el-acuerdo-ejecutivo-no-352-2022-articulo-2-ordenar-al-servicio-de-administracion-de-rentas-sar-para-que-se-abst/
- Acuerdo 017-2017, numeral 240 del Anexo I: https://www.sar.gob.hn/download/acuerdo-no-017-2017-no-34478-del-30-de-octubre-de-2017-reformas-al-apartado-240-del-anexo-1-del-acuerdo-ejecutivo-no-005-2014-cafe/
- Decreto 46-2019: interpreta el literal d) solo para servicios municipales: https://www.sar.gob.hn/download/decreto-46-2019-no-35272-del-3-de-junio-2020-interpretacion-del-literal-d-del-articulo-15-del-decreto-no-24-de-fecha-20-de-diciembre-1963-y-sus-reformas-contentivo-de-la-ley-de-impuesto-sobre-vent/
- SAR, "Generalidades del ISV" (2026): https://www.sar.gob.hn/download/generalidades-impuesto-sobre-ventas/
- SEFIN, Gasto Tributario 2026: https://www.sefin.gob.hn/wp-content/uploads/Presupuesto/2026/Proyecto/index_html_files/Gasto-Tributario-2026.pdf
- Anexo I escaneado (La Gaceta 33,350 del 8 de febrero de 2014) en la compilación de SEFIN: http://www.sefin.gob.hn/wp-content/uploads/2016/11/AnexoITextoConsolidadoISV.pdf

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
