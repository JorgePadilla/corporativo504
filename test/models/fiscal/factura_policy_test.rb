require "test_helper"

# FacturaPolicy: matriz de docs/DECISIONES.md. Acceso denegado para cada rol que la matriz excluye.
class FiscalFacturaPolicyTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    # De la cajera (sesión abierta de la Caja 1, Tienda Centro).
    @propia = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
                                  .emitir!(tipo: :factura, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
    # De otro turno (Caja 2, abierta por el admin) en la misma tienda.
    sesion_ajena = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja2), usuario: usuarios(:admin)) }
    @ajena = Facturacion::Emision.new(sesion_caja: sesion_ajena, usuario: usuarios(:admin))
                                 .emitir!(tipo: :factura, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
  end

  def politica(membresia, registro) = con_tenant(@empresa) { FacturaPolicy.new(membresias(membresia), registro) }

  def alcance(membresia) = con_tenant(@empresa) { FacturaPolicy::Scope.new(membresias(membresia), Factura).resolve.order(:id).to_a }

  test "emitir: admin, supervisor y cajero; el bodeguero no" do
    %i[admin supervisor cajero].each { |m| assert politica(m, Factura).create?, m }
    refute politica(:bodeguero, Factura).create?
    refute FacturaPolicy.new(nil, Factura).create?, "sin membresía"
  end

  test "ver e imprimir: admin y supervisor todas; el cajero solo las suyas; el bodeguero ninguna" do
    %i[admin supervisor].each do |m|
      assert politica(m, @propia).show?, m
      assert politica(m, @ajena).imprimir?, m
      assert_equal [ @propia, @ajena ], alcance(m), m
    end

    assert politica(:cajero, @propia).imprimir?
    refute politica(:cajero, @ajena).show?, "el cajero no ve facturas de otros turnos"
    refute politica(:cajero, @ajena).imprimir?
    assert_equal [ @propia ], alcance(:cajero)

    refute politica(:bodeguero, Factura).index?
    refute politica(:bodeguero, @propia).show?
    refute politica(:bodeguero, @propia).imprimir?
    assert_empty alcance(:bodeguero)
  end

  test "una membresía limitada a otra tienda no ve las facturas de esta" do
    con_tenant(@empresa) { membresias(:supervisor).update!(tienda: tiendas(:norte)) }
    refute politica(:supervisor, @propia).show?
    refute politica(:supervisor, @propia).anular?
    assert_empty alcance(:supervisor)
  end

  test "anular y nota de crédito: admin y supervisor; cajero y bodeguero no" do
    %i[admin supervisor].each do |m|
      assert politica(m, @propia).anular?, m
      assert politica(m, @propia).nota_credito?, m
    end
    %i[cajero bodeguero].each do |m|
      refute politica(m, @propia).anular?, m
      refute politica(m, @propia).nota_credito?, m
    end

    con_tenant(@empresa) { @propia.update!(estado: :anulada, anulada_at: Time.current, motivo_anulacion: "Error") }
    refute politica(:admin, @propia).anular?, "una anulada no se vuelve a anular"
    refute politica(:admin, @propia).nota_credito?, "ni admite nota de crédito"
  end

  test "no se anula una factura que ya tiene una nota de crédito emitida" do
    cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Cliente RTN", rtn: "08019000000003") }
    arroz = ->(cantidad) { [ { producto: productos(:arroz), cantidad_milesimas: cantidad } ] }
    factura = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
                                  .emitir!(cliente: cliente, lineas: arroz.(2_000))
    assert politica(:supervisor, factura).anular?, "sin notas, sí se anula"

    nota = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:supervisor))
                               .emitir!(tipo: :nota_credito, cliente: cliente, referencia: factura, motivo: "Devolución",
                                        lineas: arroz.(1_000))
    %i[admin supervisor].each do |m|
      refute politica(m, factura).anular?, "#{m}: anularla devolvería otra vez el stock y el dinero que la nota ya devolvió"
    end
    refute con_tenant(@empresa) { politica(:supervisor, factura).anular? }, "igual con el tenant fijado (en el controlador)"

    # Anulada la nota, la factura vuelve a poder anularse.
    con_tenant(@empresa) { nota.update!(estado: :anulada, anulada_at: Time.current, motivo_anulacion: "Error") }
    assert politica(:supervisor, factura).anular?
  end

  test "aislamiento: el alcance no trae facturas de otra empresa" do
    Facturacion::Emision.new(sesion_caja: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda))
                        .emitir!(tipo: :factura, lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ])
    assert_equal [ @propia, @ajena ], alcance(:admin)
    assert_aislado Factura, propia: @empresa, ajena: empresas(:secundaria)
  end
end
