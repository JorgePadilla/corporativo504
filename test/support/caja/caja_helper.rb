# Ayudantes de prueba del frente caja (se cargan solos desde test/support/**). Módulo CajaPruebas:
# no se llama Caja porque Caja es un modelo.
module CajaPruebas
  # Adonde redirige la apertura: la venta de pos (pos_venta_path, congelada) si ya existe; si no, el turno.
  def destino_al_abrir(sesion)
    if Cajas::Rutas.existe?(:pos_venta)
      con_tenant(sesion.empresa) { pos_venta_path(sesion.caja) }
    else
      caja_sesion_path(sesion)
    end
  end

  # Turno abierto de la caja (con el tenant de su empresa).
  def turno_abierto(caja)
    con_tenant(caja.empresa) { SesionCaja.abierta.find_by!(caja: caja) }
  end

  # Venta de prueba (crear_documento!, fundación) con un pago de la forma dada por el total.
  def venta!(sesion, forma, lineas, estado: :emitida)
    crear_documento!(sesion: sesion, lineas: lineas, estado: estado, pagos: [ { forma: forma, monto_centavos: :total } ])
  end

  # Parámetros del conteo por denominación: { 50_000 => 2, 50 => 1 } => { "conteo" => { "50000" => "2", "50" => "1" } }
  def conteo_params(cantidades, notas: nil)
    { conteo: cantidades.to_h { |centavos, cantidad| [ centavos.to_s, cantidad.to_s ] }, notas: notas }.compact
  end
end

ActiveSupport.on_load(:active_support_test_case) { include CajaPruebas }
