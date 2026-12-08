# Ayudantes de prueba del frente caja-chica (se cargan solos desde test/support/**).
#
#   caja_chica!(tiendas(:centro), fondo: 100_000)                 # CajaChica de la empresa de la tienda
#   movimiento_chica!(caja, :gasto, 25_000, categoria: "limpieza")  # MovimientoCajaChica directo (sin reglas de saldo)
#   operacion_chica(caja, usuarios(:admin), tipo: "gasto", monto: "250.00", ...)  # CajaChica::Operacion
#   archivo_comprobante("factura.png", "image/png")                # Rack::Test::UploadedFile (archivos de compras)
module CajaChicaPruebas
  def caja_chica!(tienda, fondo: 100_000, activa: true)
    con_tenant(tienda.empresa) { CajaChica.create!(tienda: tienda, fondo_centavos: fondo, activa: activa) }
  end

  def movimiento_chica!(caja, tipo, monto, categoria: nil, descripcion: "Prueba", usuario: usuarios(:admin), creado_at: nil)
    con_tenant(caja.empresa) do
      categoria ||= "otro" if tipo.to_s == "gasto"
      MovimientoCajaChica.create!(caja_chica: caja, usuario: usuario, tipo: tipo.to_s, monto_centavos: monto,
                                  categoria: categoria, descripcion: descripcion, created_at: creado_at || Time.current)
    end
  end

  def operacion_chica(caja, usuario, sesion_caja: nil, comprobante: nil, **atributos)
    CajaChica::Operacion.new(caja_chica: caja, usuario: usuario, sesion_caja: sesion_caja, comprobante: comprobante, **atributos)
  end

  def archivo_comprobante(nombre, tipo)
    Rack::Test::UploadedFile.new(Rails.root.join("test/fixtures/files/compras", nombre), tipo)
  end
end

ActiveSupport.on_load(:active_support_test_case) { include CajaChicaPruebas }
