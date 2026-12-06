# Ilustraciones

Las SVG de esta carpeta vienen de **Flowbite Illustrations**
(https://github.com/themesberg/flowbite-illustrations, carpeta `src/3d/light/`), con licencia MIT
(archivo `LICENSE` del repositorio oficial, verificado el 5 de diciembre de 2026).

Se copiaron solo las que usa la app y se recolorearon a la paleta "Vidrio Claro" (azules de Flowbite →
índigo `#4F46E5` y sus tonos); se quitó el atributo `class` de Tailwind de la raíz. Las páginas
`public/404.html` y `public/500.html` llevan copias en línea de `404-not-found-shopping.svg` y
`laptop-server-error.svg` (funcionan aunque la app no pueda servir assets).

| Archivo | Dónde se usa |
|---|---|
| `store-discount-open.svg` | Login y demás pantallas del layout `sesion` |
| `document-folders.svg` | `EstadoVacioComponent` (ilustración por defecto) |
| `password-lock-key.svg` | Acceso denegado y "sin acceso" |
| `404-not-found-shopping.svg` | Página 404 |
| `laptop-server-error.svg` | Página 500 |

## Licencia original

MIT License

Copyright (c) 2025 Themesberg

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
