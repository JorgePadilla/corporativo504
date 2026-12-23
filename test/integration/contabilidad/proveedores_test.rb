require "test_helper"

# Pantallas de la fase 5: documentos de proveedores (gasto al contado, factura de compra al crédito), pagos, cuentas por
# pagar, Libro de Compras (y base DMC) y borrador del ISV; permisos y aislamiento.
class Contabilidad::ProveedoresIntegracionTest < ActionDispatch::IntegrationTest
  CAI = "A1B2C3-D4E5F6-A1B2C3-D4E5F6-A1B2C3-01".freeze

  setup do
    @empresa = empresas(:principal)
    @hoy = Reportes::Periodo.hoy
    activar_contabilidad!(@empresa)
    @contador = crear_contador!(@empresa)
    @banco = con_tenant(@empresa) { CuentaBancaria.abrir!(banco: "BAC", numero: "77") }
  end

  def en_tenant(&) = con_tenant(@empresa, &)

  def parametros(**cambios)
    { tipo: "gasto", comprobante: "factura_cai", proveedor_id: "", proveedor_nombre: "ENEE", rtn: "08019001234567", cai: CAI,
      numero: "000-001-01-00000123", fecha_documento: @hoy.iso8601, fecha_vencimiento: "",
      categoria_gasto_id: en_tenant { CategoriaGasto.find_by!(codigo: "luz").id }, tienda_id: tiendas(:centro).id,
      subtotal_exento: "", subtotal_g15: "1,000.00", isv15: "150.00", subtotal_g18: "", isv18: "", condicion: "contado",
      descripcion: "Luz de diciembre", de_apertura: "0" }.merge(cambios)
  end

  test "el contador registra un gasto al contado por banco y una factura de compra al crédito, y la paga" do
    iniciar_sesion(@contador)
    get new_contabilidad_documento_proveedor_path(tipo: "gasto")
    assert_response :success
    post contabilidad_documentos_proveedor_path, params: { documento_proveedor: parametros, pago: { medio: "banco", cuenta_bancaria_id: @banco.id } }
    gasto = en_tenant { DocumentoProveedor.last }
    assert_redirected_to contabilidad_documento_proveedor_path(gasto)
    assert_equal 0, en_tenant { gasto.saldo_centavos }

    en_tenant do
      compra = Inventario::Compra.new(bodegas: Bodega.all, usuario: usuarios(:bodeguero), bodega_id: bodegas(:centro).id, proveedor: "Distribuidora",
                                      lineas: [ { producto_id: productos(:arroz).id, cantidad: "10", costo: "18" } ])
      assert compra.guardar
    end
    compra = en_tenant { Compra.last }
    get new_contabilidad_documento_proveedor_path(tipo: "compra_inventario")
    assert_select "#compras-por-facturar input[value='#{compra.id}']"
    post contabilidad_documentos_proveedor_path,
         params: { compras: [ compra.id ], documento_proveedor: parametros(tipo: "compra_inventario", categoria_gasto_id: "", proveedor_nombre: "Distribuidora",
                                                                          numero: "000-001-01-00000555", subtotal_g15: "180", isv15: "27", condicion: "credito") }
    factura = en_tenant { DocumentoProveedor.last }
    assert_redirected_to contabilidad_documento_proveedor_path(factura)
    assert_equal 20_700, en_tenant { factura.saldo_centavos }

    get contabilidad_cuentas_por_pagar_path
    assert_select "#antiguedad-cxp", text: /Distribuidora/
    get contabilidad_cuentas_por_pagar_path(format: :xlsx)
    assert_response :success

    post contabilidad_documento_proveedor_pagos_proveedor_path(factura),
         params: { pago_proveedor: { monto: "207.00", fecha: @hoy.iso8601, medio: "banco", cuenta_bancaria_id: @banco.id, referencia: "CH-1" } }
    assert_redirected_to contabilidad_documento_proveedor_path(factura)
    assert_equal 0, en_tenant { factura.reload.saldo_centavos }

    get contabilidad_libro_compras_path(mes: @hoy.strftime("%Y-%m"))
    assert_select "#libro-compras", text: /ENEE/
    assert_select "#totales-compras", text: /L 177.00/
    get contabilidad_libro_compras_path(mes: @hoy.strftime("%Y-%m"), vista: "dmc", format: :xlsx)
    assert_response :success
    get contabilidad_isv_path
    assert_select "#calculo-isv", text: /2 facturas de proveedores con CAI/
  end

  test "un documento inválido vuelve al formulario con el error y no deja nada" do
    iniciar_sesion(usuarios(:admin))
    assert_no_difference -> { en_tenant { DocumentoProveedor.count + Partida.count + PagoProveedor.count } } do
      post contabilidad_documentos_proveedor_path, params: { documento_proveedor: parametros(isv15: "99"), pago: { medio: "banco", cuenta_bancaria_id: @banco.id } }
    end
    assert_response :unprocessable_content
    assert_select "#errores", text: /no corresponde al 15 %/
  end

  test "con la contabilidad, el bodeguero ve que el costo de la compra va sin ISV" do
    iniciar_sesion(usuarios(:bodeguero))
    get new_inventario_compra_path
    assert_select "#ayuda-costo-sin-isv"
  end

  test "cajero y bodeguero no entran a proveedores; sin el módulo, nadie" do
    [ usuarios(:cajero), usuarios(:bodeguero) ].each do |usuario|
      iniciar_sesion(usuario)
      get contabilidad_documentos_proveedor_path
      assert_response :forbidden
      get contabilidad_isv_path
      assert_response :forbidden
    end
    @empresa.update!(contabilidad_desde: nil)
    iniciar_sesion(usuarios(:admin))
    get contabilidad_cuentas_por_pagar_path
    assert_response :forbidden
  end

  test "no se ven los documentos de otra empresa" do
    ajena = empresas(:secundaria)
    activar_contabilidad!(ajena)
    con_tenant(ajena) do
      DocumentoProveedor.registrar!({ tipo: "gasto", comprobante: "recibo", proveedor_nombre: "Proveedor Ajeno", fecha_documento: @hoy,
                                      categoria_gasto: CategoriaGasto.find_by!(codigo: "agua"), subtotal_exento: "10", condicion: "credito" },
                                    usuario: usuarios(:cajero_segunda))
    end
    iniciar_sesion(@contador)
    get contabilidad_documentos_proveedor_path
    assert_respuesta_aislada("Proveedor Ajeno")
    get contabilidad_cuentas_por_pagar_path
    assert_respuesta_aislada("Proveedor Ajeno")
  end
end
