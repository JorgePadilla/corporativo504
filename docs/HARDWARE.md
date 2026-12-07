# Papel e impresoras (investigación del 5 de diciembre de 2026)

Precios de Amazon en USD vistos ese día, **sin courier ni impuestos**. El peso por caja no se verificó;
hay que sumarlo antes de fijar precio de reventa. Requisito legal del papel en `docs/SAR.md` (Art. 38).

## Papel de 80 mm

Ninguna ficha de Amazon trae una certificación del proveedor. Para cumplir el Art. 38 hay que pedirle al vendedor
una carta que diga la fábrica y el grado del papel, y adjuntar la ficha del fabricante con vida de impresión ≥ 5 años.

| Opción | Caja | Precio (por rollo) | Durabilidad | ¿Sirve ante el SAR? |
|---|---|---|---|---|
| Thermal Tiger ([B0013CFRWK](https://www.amazon.com/dp/B0013CFRWK)) | 50 rollos 3 1/8"×230' | $54.99 ($1.10) | "5-Year Image Life" según el vendedor | No: el vendedor no dice la fábrica |
| KralImports "Koehler Paper Germany" ([B0DV293P9P](https://www.amazon.com/dp/B0DV293P9P)) | 50 rollos 3 1/8"×230' | $79.99 ($1.60) | No dice años | Solo si el vendedor confirma por escrito el grado Koehler y su ficha |
| Iconex Simplicity sin fenoles ([B082883ZXN](https://www.amazon.com/dp/B082883ZXN)) | 50 rollos (largo por confirmar) | $107.41 ($2.15) | 5–25 años según el folleto de Iconex | Parcial: no hay ficha para ese código |
| Koehler Blue4est ([B08551FXC5](https://www.amazon.com/dp/B08551FXC5)) | 5 rollos 80 mm×80 m | $57.33 ($11.47) | Ficha de Koehler: mínimo 35 años | Sí, es la única con ficha de fabricante que coincide. Confirmar que el rollo cabe |

Fichas de fabricante de referencia: Koehler KT 48 PF (10 años), Domtar POS 55S-2.3 (10 años), Mitsubishi thermoscript (10–40 años).

**Plan:** pedir la carta a KralImports. Si la da, ese es el papel de reventa ($1.60 por rollo). Si no, Blue4est mientras se consigue
un distribuidor (en Honduras o en EE. UU.) que emita la certificación.

## Impresoras

| | Rongta RP326 (económica) | Star TSP143IVUE (media) | Epson TM-m30III (marca) |
|---|---|---|---|
| Amazon | [B08V4H7T47](https://www.amazon.com/dp/B08V4H7T47), $99.99 | [B0BKR6LLLK](https://www.amazon.com/dp/B0BKR6LLLK), $290.82 | [B0F3L5WYRH](https://www.amazon.com/dp/B0F3L5WYRH), $312.58 |
| Conexión | USB, serial, Ethernet | USB, LAN (la X4 suma Wi-Fi y BT) | USB, Ethernet (hay versión Wi-Fi/BT) |
| Cortador / cajón | Sí / Sí | Sí / Sí | Sí / Sí |
| Tabletas | Nada documentado | CloudPRNT | Server Direct Print / ePOS |

- `window.print()` funciona en PC con Windows o Mac con el driver de la marca.
- En iPad y Android **no** funciona directo: ninguna de las tres anuncia AirPrint ni Mopria. Para tabletas hay que
  implementar CloudPRNT (Star) o Server Direct Print (Epson): la impresora consulta un endpoint HTTPS de la app.
- La Epson TM-T20III está casi descontinuada.

**Decisión (5 de diciembre de 2026):** se estandariza la **Rongta RP326** con PC. La Star TSP143IV queda como opción
para un cliente que necesite imprimir desde tabletas (requeriría CloudPRNT).

## Etiquetas y escáner (investigación del 6 de diciembre de 2026, prospecto llantera)

Precios vistos ese día en resultados de búsqueda, en USD, **sin courier ni impuestos**. Varios son de listados con cupón
o sin fecha clara: hay que confirmarlos antes de cotizar.

### Pistola

- **Tiene que ser 2D (imager)** para leer QR, que es el formato por defecto. Una 2D también lee las barras 1D (Code 128).
- Con cable USB es la más simple: se conecta como un teclado, sin driver ni app. La inalámbrica (2.4G o Bluetooth con base) sirve si el bodeguero escanea lejos de la PC.
- Referencias:
  - Inateck 2D con cable USB ([B0H1FTBM7G](https://www.amazon.com/dp/B0H1FTBM7G)) y con base ([B0H33H4B5Q](https://www.amazon.com/dp/B0H33H4B5Q)): no salió el precio.
  - Inateck 2D Bluetooth/2.4G/USB: unos $36 con cupón.
  - Tera y NETUM: tienen modelos 2D en el mismo rango; no salió un precio confiable.
- **Distribución de teclado:** la pistola teclea como un teclado de EE. UU. Si la PC tiene teclado latinoamericano, `/`, `-` o `'` salen cambiados.
  - Por eso los códigos recomendados son solo letras y números, y la app avisa cuando un código no lo es.
  - Muchas pistolas se pueden configurar con la distribución "Latin America" escaneando un código del manual. Se prueba con la primera que se compre.
- El sufijo debe ser **Enter (CR)**, que es lo normal de fábrica: la app agrega el producto al recibir el Enter.

### Impresora de etiquetas

- **Para llantas, transferencia térmica (con cinta), no térmica directa:**
  - La etiqueta térmica directa se borra con el sol y el calor de la bodega.
  - Las etiquetas de adhesivo fuerte de 4"×2" que se consiguen son casi todas de transferencia térmica.
  - Cinta de cera-resina o resina para que no se corra.
- Zebra ZD220t (4", 203 dpi, transferencia térmica, USB, modelo base ZD22042-T01G00EZ): entre $360 y $510. Walmart la tenía en $359.89 y Barcode Factory en $394.88.
- Zebra ZD421 (4", USB): hay versiones de térmica directa y de transferencia; no salió el precio.
- Para productos de góndola (no llantas), basta una térmica directa de 2" o 4" con etiquetas de 50×25 mm.
- Se imprime con `window.print()` y el driver de la marca, con el tamaño de papel igual al configurado en Administración > Etiquetas:
  - 100×50 mm equivale a 4"×2" (101.6×50.8 mm);
  - 50×25 mm equivale a 2"×1".

### Etiquetas para llanta

- Hacen falta **adhesivo agresivo o permanente para caucho**: el hule y el polvo de la llanta despegan el adhesivo común.
- Compulabel 640691 (4"×2", adhesivo agresivo, transferencia térmica, 2,900 por rollo, core de 3"): [Thermal Label HQ](https://thermallabelhq.com/product/4-x-2-thermal-transfer-labels-with-aggressive-adhesive/) y [Continental Datalabel](https://datalabel.com/product/4-x-2-thermal-transfer-labels-with-aggressive-adhesive/).
- Etiquetas hechas para llanta de [IndustriTAG](https://www.industritag.com/tire-labels/), para banda de rodamiento rugosa. Vienen de 4"×2.875" (500 o 1,000 por rollo), no de 4"×2".
- Falta comprobar que el core del rollo y el ancho calcen con la impresora que se escoja.

**Pendiente:** cotizar para el prospecto de la llantera una pistola 2D con cable, una ZD220t con cinta de resina y un rollo de prueba de adhesivo agresivo. Antes de comprar en volumen, probar una etiqueta pegada en una llanta durante una semana.
