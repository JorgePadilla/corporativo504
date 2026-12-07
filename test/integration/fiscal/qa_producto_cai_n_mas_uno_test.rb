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

  test "la salud con precarga dice lo mismo que la salud caja por caja" do
    empresa = empresas(:principal)
    con_tenant(empresa) do
      SerieDocumento.find_by!(caja: cajas(:caja1), tipo_documento: "01").update!(ultimo_numero: 4_800)
      SerieDocumento.create!(caja: cajas(:caja_norte), tipo_documento: :factura, ultimo_numero: 800)
      CaiRango.create!(caja: cajas(:caja_norte), cai: "9C072C-8BAF47-5C3D9E-6A1B8C-7D4E0F-3A", tipo_documento: "01",
                       rango_inicial: 1_001, rango_final: 2_000, fecha_limite: Date.current + 300) # renovación
    end
    cajas = con_tenant(empresa) { Caja.order(:id).to_a }
    campos = ->(salud) { [ salud.caja.id, salud.tipo, salud.estado, salud.siguiente_numero, salud.ultimo_numero,
                           salud.disponibles, salud.dias_restantes, salud.cai_rango&.id, salud.mensaje ] }

    juntas = Facturacion::SaludCai.de_cajas(cajas).map(&campos)
    sueltas = cajas.flat_map { |caja| %i[factura nota_credito].map { |tipo| campos.(Facturacion::SaludCai.new(caja: caja, tipo: tipo)) } }

    assert_equal sueltas, juntas
    assert_includes juntas.map { |fila| fila[2] }, :por_vencer # caja1 con 200 números y caja2 por vencer
    assert_equal [ :vigente, 1_001 ], juntas.find { |fila| fila[0] == cajas(:caja_norte).id && fila[1] == :factura }[2, 2]
  end
end
