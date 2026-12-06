require "application_system_test_case"

# WCAG AA: texto normal (< 18.66 px en negrita) necesita 4.5:1. El vuelto es la cifra que la cajera lee en voz alta
# con la luz fuerte de la tienda (docs/DECISIONES.md: "Vidrio Claro ... Todas pasan contraste WCAG AA").
class QaProductoContrasteVueltoTest < ApplicationSystemTestCase
  # Los colores de Tailwind 4 salen en oklab(); un canvas 1x1 los pasa a RGB.
  CONTRASTE = <<~JS
    (function(el){
      var ctx = document.createElement('canvas').getContext('2d', { willReadFrequently: true });
      function rgb(s){ ctx.clearRect(0,0,1,1); ctx.fillStyle = '#000'; ctx.fillStyle = s; ctx.fillRect(0,0,1,1);
                       var d = ctx.getImageData(0,0,1,1).data; return {r:d[0], g:d[1], b:d[2], a:d[3]/255}; }
      function lum(c){ return [c.r,c.g,c.b].map(function(v){ v/=255; return v<=0.03928? v/12.92 : Math.pow((v+0.055)/1.055,2.4); })
                         .reduce(function(a,v,i){ return a+v*[0.2126,0.7152,0.0722][i]; },0); }
      var capas = [], n = el;
      while (n) { var bg = getComputedStyle(n).backgroundColor;
                  if (bg !== 'rgba(0, 0, 0, 0)' && bg !== 'transparent') { var b = rgb(bg); capas.push(b); if (b.a >= 1) break; }
                  n = n.parentElement; }
      var f = {r:255, g:255, b:255};
      for (var i = capas.length - 1; i >= 0; i--) { var k = capas[i];
        f = {r:k.r*k.a+f.r*(1-k.a), g:k.g*k.a+f.g*(1-k.a), b:k.b*k.a+f.b*(1-k.a)}; }
      var c = rgb(getComputedStyle(el).color), l1 = lum(c), l2 = lum(f);
      return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05);
    })(document.getElementById('pos-vuelto'))
  JS

  test "el vuelto en la caja cumple contraste AA" do
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(cajas(:caja1))
    find("button[aria-label='Agregar Arroz Progreso 1 lb']").click
    click_on "L 100"
    assert_selector "#pos-vuelto", text: "L 78.50"
    sleep 0.8 # termina la animación de entrada del panel

    tamano = page.evaluate_script("parseFloat(getComputedStyle(document.getElementById('pos-vuelto')).fontSize)")
    assert_operator tamano, :<, 18.66, "el vuelto ya es texto grande; la regla sería 3:1"
    razon = page.evaluate_script(CONTRASTE)
    assert_operator razon, :>=, 4.5, "contraste del vuelto #{razon.round(2)}:1 (text-exito #059669 sobre bg-fondo/70)"
  end
end
