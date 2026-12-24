require "test_helper"

# La matriz de docs/DECISIONES.md ("Permisos por rol").
class PermisosTest < ActiveSupport::TestCase
  ESPERADO = {
    "admin" => Permisos.acciones,
    "supervisor" => %i[ver_panel ver_productos vender operar_caja_propia operar_cajas_tienda registrar_movimientos_caja
                       aprobar_diferencias_cierre autorizar_descuentos ver_facturas reimprimir_facturas_propias anular_facturas anular_recibos
                       emitir_notas_credito ver_inventario ver_kardex imprimir_etiquetas contar_inventario usar_caja_chica
                       ver_reportes ver_ventas registrar_abonos_cliente],
    "cajero" => %i[ver_panel ver_productos vender operar_caja_propia registrar_movimientos_caja
                   reimprimir_facturas_propias],
    "bodeguero" => %i[ver_panel ver_productos ver_inventario gestionar_productos registrar_compras registrar_consumo ajustar_inventario
                      trasladar_inventario ver_kardex imprimir_etiquetas gestionar_proveedores contar_inventario],
    "contador" => %i[ver_panel ver_productos ver_facturas exportar_sar ver_inventario ver_kardex ver_reportes ver_ventas ver_utilidad
                     ver_contabilidad registrar_partidas cerrar_periodos configurar_contabilidad
                     registrar_documentos_proveedor registrar_pagos_proveedor gestionar_bancos registrar_abonos_cliente]
  }.freeze

  test "la matriz completa por rol" do
    ESPERADO.each do |rol, acciones|
      assert_equal acciones.sort, Permisos.acciones_de(rol).sort, "Permisos de #{rol}"
      Permisos.acciones.each do |accion|
        assert_equal acciones.include?(accion), Permisos.permite?(rol, accion), "#{rol} / #{accion}"
      end
    end
  end

  test "el cajero no ve reportes, no anula y no ajusta inventario" do
    refute Permisos.permite?("cajero", :ver_reportes)
    refute Permisos.permite?("cajero", :anular_facturas)
    refute Permisos.permite?("cajero", :anular_recibos)
    refute Permisos.permite?("cajero", :ajustar_inventario)
    refute Permisos.permite?("cajero", :operar_cajas_tienda)
  end

  test "el bodeguero no vende ni ve reportes de ventas" do
    refute Permisos.permite?("bodeguero", :vender)
    refute Permisos.permite?("bodeguero", :ver_reportes)
    refute Permisos.permite?("bodeguero", :reimprimir_facturas_propias)
  end

  # QA (riesgo): todos ven el panel, pero las cifras de ventas solo admin y supervisor.
  test "ver_ventas: solo admin y supervisor; el panel lo ven todos" do
    assert Permisos.permite?("admin", :ver_ventas)
    assert Permisos.permite?("supervisor", :ver_ventas)
    refute Permisos.permite?("cajero", :ver_ventas)
    refute Permisos.permite?("bodeguero", :ver_ventas)
    %i[admin supervisor cajero bodeguero].each { |rol| assert NavegacionPolicy.new(membresias(rol), :navegacion).panel? }
  end

  test "el cajero reimprime sus facturas pero no ve todas" do
    assert Permisos.permite?("cajero", :reimprimir_facturas_propias)
    refute Permisos.permite?("cajero", :ver_facturas)
  end

  test "importar productos desde un CSV: solo el admin (el bodeguero crea y edita uno por uno)" do
    assert Permisos.permite?("admin", :importar_productos)
    %w[supervisor cajero bodeguero].each { |rol| refute Permisos.permite?(rol, :importar_productos), rol }
    assert ProductoPolicy.new(membresias(:admin), Producto).importar?
    %i[supervisor cajero bodeguero].each { |rol| refute ProductoPolicy.new(membresias(rol), Producto).importar?, rol }
  end

  test "el contador no vende, no opera caja, no anula y no toca inventario" do
    %i[vender operar_caja_propia operar_cajas_tienda registrar_movimientos_caja anular_facturas anular_recibos
       emitir_notas_credito gestionar_productos registrar_compras ajustar_inventario usar_caja_chica gestionar_usuarios
       reabrir_periodos].each { |accion| refute Permisos.permite?("contador", accion), accion }
  end

  test "contabilidad: admin y contador; reabrir un mes, solo el admin" do
    %i[ver_contabilidad registrar_partidas cerrar_periodos configurar_contabilidad].each do |accion|
      assert_equal %w[admin contador], Permisos::MATRIZ.fetch(accion), accion
    end
    assert_equal %w[admin], Permisos::MATRIZ.fetch(:reabrir_periodos)
  end

  test "sin rol no hay permisos; una acción desconocida falla" do
    refute Permisos.permite?(nil, :ver_panel)
    refute Permisos.permite?("gerente", :ver_panel)
    assert_raises(KeyError) { Permisos.permite?("admin", :accion_que_no_existe) }
  end

  test "NavegacionPolicy por rol" do
    politica = ->(membresia) { NavegacionPolicy.new(membresias(membresia), :navegacion) }

    assert politica.(:cajero).pos?
    refute politica.(:cajero).reportes?
    refute politica.(:cajero).admin?
    assert politica.(:bodeguero).inventario?
    refute politica.(:bodeguero).pos?
    assert politica.(:supervisor).reportes?
    assert politica.(:admin).admin?
    refute NavegacionPolicy.new(nil, :navegacion).panel?
  end
end
