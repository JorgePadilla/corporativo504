require "application_system_test_case"

# Las etiquetas caben en su papel: con todo encendido (medida, USADA, precio, proveedor y costo en clave), ningún
# renglón queda cortado por el overflow: hidden de la etiqueta, en QR y Code 128 y en los tres tamaños.
class EtiquetasSistemaTest < ApplicationSystemTestCase
  # Renglones visibles del texto que se salen de la etiqueta (o del área de texto) en la vista previa.
  CORTADOS = <<~JS.freeze
    return Array.from(document.querySelectorAll(".etiqueta")).flatMap(function (etiqueta) {
      var caja = etiqueta.getBoundingClientRect();
      var texto = etiqueta.querySelector(".etiqueta__texto");
      var area = texto.getBoundingClientRect();
      var fuera = [];
      if (texto.scrollHeight > texto.clientHeight + 1) fuera.push("texto: scroll " + texto.scrollHeight + " > " + texto.clientHeight);
      Array.from(texto.children).forEach(function (renglon) {
        if (getComputedStyle(renglon).display === "none") return;
        var r = renglon.getBoundingClientRect();
        if (r.top < caja.top - 0.5 || r.bottom > caja.bottom + 0.5 || r.left < caja.left - 0.5 || r.right > caja.right + 0.5 ||
            r.top < area.top - 0.5 || r.bottom > area.bottom + 0.5) fuera.push(renglon.className);
        // Un renglón de una línea (medida, código, proveedor y clave) no se corta a lo ancho con "…".
        if (renglon.scrollWidth > renglon.clientWidth + 1) fuera.push(renglon.className + " (ancho)");
      });
      return fuera.map(function (f) { return etiqueta.className + " → " + f; });
    });
  JS

  setup do
    empresas(:principal).update!(clave_costo: "MURCIELAGO")
    con_tenant(empresas(:principal)) do
      @proveedor = Proveedor.create!(codigo: "DISTNORTE01", nombre: "Distribuidora del Norte")
      @llanta = productos(:arroz).tap do |p|
        p.update!(nombre: "Llanta Bridgestone Dueler H/T 684 II para camioneta", medida: "265/70R16", condicion: "usada",
                  precio_centavos: 1_234_500, costo_centavos: 987_600)
      end
      # La medida más larga del demo de la llantera.
      @larga = productos(:frijol).tap { |p| p.update!(medida: "7.50R16 LT", condicion: "usada", costo_centavos: 330_000) }
      @sin_medida = productos(:cerveza).tap { |p| p.update!(nombre: "Cerveza Salva Vida 355 ml lata, caja de doce unidades") }
    end
    iniciar_sesion(usuarios(:admin))
  end

  test "todo cabe en 50x25, 100x50 y 4x6, en QR y en Code 128" do
    %w[qr code128].each do |formato|
      empresas(:principal).update!(formato_etiqueta: formato)
      Etiquetas::Tamano.todos.each do |tamano|
        [ @llanta, @larga, @sin_medida ].each do |producto|
          visit inventario_producto_etiquetas_path(producto, tamano: tamano, proveedor_id: @proveedor.id, costo: "1", precio: "1")
          assert_selector ".etiqueta.etiqueta--#{tamano}.etiqueta--#{formato}"
          assert_selector ".etiqueta__clave", text: "GALE", visible: :all if producto == @llanta # L 9,876 con MURCIELAGO
          assert_empty page.evaluate_script("(function () { #{CORTADOS} })()"), "#{formato} #{tamano} #{producto.codigo}"
        end
      end
    end
  end
end
