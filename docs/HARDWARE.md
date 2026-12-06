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
