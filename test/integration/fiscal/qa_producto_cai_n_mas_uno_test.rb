require "test_helper"

# /fiscal/cai calcula Facturacion::SaludCai por caja y por tipo (01 y 06); cada una hace ~13 consultas
# (issuance.health de invoicehn + rangos), así que la página crece ~27 consultas por caja.
class QaProductoCaiNMasUnoTest < ActionDispatch::IntegrationTest
  def consultas(ruta)
    n = 0
    contar = ->(*args) { n += 1 unless args.last[:name].in?([ "SCHEMA", "TRANSACTION" ]) }
    ActiveSupport::Notifications.subscribed(contar, "sql.active_record") { get ruta }
    assert_response :success
    n
  end

  def agregar_cajas!(desde, hasta)
    con_tenant(empresas(:principal)) do
      (desde...hasta).each do |i|
        caja = Caja.create!(tienda: tiendas(:centro), bodega: bodegas(:centro), nombre: "Caja QA #{i}",
                            punto_emision: format("%03d", 100 + i))
        CaiRango.create!(caja: caja, cai: "35A1C6-2B4F81-9C7D3E-0A5B2C-1D8E4F-#{format("%02d", i)}", tipo_documento: "01",
                         rango_inicial: 1, rango_final: 5000, fecha_limite: Date.current + 200)
      end
    end
  end

  test "la salud del CAI no hace consultas por cada caja" do
    iniciar_sesion(usuarios(:admin))
    agregar_cajas!(0, 2)
    con_pocas = consultas(fiscal_cai_path)
    agregar_cajas!(2, 12)
    con_muchas = consultas(fiscal_cai_path)

    assert_operator con_muchas, :<=, con_pocas + 5,
                    "/fiscal/cai: #{con_pocas} consultas con 5 cajas y #{con_muchas} con 15 cajas"
  end
end
