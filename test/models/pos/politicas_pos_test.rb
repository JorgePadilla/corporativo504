require "test_helper"

# Políticas del frente pos: matriz de docs/DECISIONES.md. Acceso denegado para cada rol que la matriz excluye.
class PosPoliticasTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
  end

  # Las preguntas de la política leen la sesión de la caja: con el tenant fijado, como en un request.
  def venta(membresia, caja) = Consulta.new(self, Pos::VentaPolicy.new(membresia && membresias(membresia), cajas(caja)), @empresa)

  Consulta = Struct.new(:prueba, :politica, :empresa) do
    %i[index? show? create?].each { |accion| define_method(accion) { prueba.con_tenant(empresa) { politica.public_send(accion) } } }
  end

  def abrir!(caja, usuario) = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(caja), usuario: usuarios(usuario)) }

  test "escoger caja y vender: admin, supervisor y cajero; el bodeguero no" do
    %i[admin supervisor cajero].each do |m|
      assert venta(m, :caja1).index?, m
      assert venta(m, :caja1).show?, m
    end
    refute venta(:bodeguero, :caja1).index?
    refute venta(:bodeguero, :caja1).show?
    refute venta(:bodeguero, :caja1).create?
    refute venta(nil, :caja1).show?, "sin membresía"
  end

  test "cobrar exige sesión abierta en la caja" do
    assert venta(:cajero, :caja1).create?, "turno propio abierto"
    assert venta(:admin, :caja2).show?, "sin sesión ve la pantalla (y lo manda a abrir la caja)"
    refute venta(:admin, :caja2).create?, "sin sesión no cobra"
  end

  test "solo las cajas de las tiendas de la membresía" do
    abrir!(:caja_norte, :admin)
    assert venta(:admin, :caja_norte).create?, "admin de todas las tiendas"
    refute venta(:cajero, :caja_norte).show?, "la cajera es de la Tienda Centro"
    refute venta(:supervisor, :caja_norte).show?, "el supervisor es de la Tienda Centro"
  end

  test "un cajero no vende en el turno de otro; admin y supervisor sí (operan las cajas de su tienda)" do
    abrir!(:caja2, :admin)
    refute venta(:cajero, :caja2).show?
    refute venta(:cajero, :caja2).create?
    assert venta(:supervisor, :caja2).create?
    assert venta(:supervisor, :caja1).create?, "turno de la cajera en su tienda"
    assert venta(:admin, :caja1).create?
  end

  test "vender_con_turno? (escoger caja, con la sesión ya cargada) responde igual que show?" do
    abrir!(:caja2, :admin)
    abrir!(:caja_norte, :admin)
    %i[admin supervisor cajero bodeguero].product(%i[caja1 caja2 caja_norte]).each do |m, c|
      con_tenant(@empresa) do
        politica = Pos::VentaPolicy.new(membresias(m), cajas(c))
        assert_equal politica.show?, politica.vender_con_turno?(cajas(c).sesion_abierta), "#{m} en #{c}"
      end
    end
  end

  test "pagos: los crea quien vende; verlos sigue a la factura" do
    %i[admin supervisor cajero].each { |m| assert con_tenant(@empresa) { PagoPolicy.new(membresias(m), Pago).create? }, m }
    refute con_tenant(@empresa) { PagoPolicy.new(membresias(:bodeguero), Pago).create? }

    factura = Ventas::Cobrar.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
                            .cobrar!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ], forma: :efectivo)
    pago = factura.pago
    con_tenant(@empresa) do
      assert PagoPolicy.new(membresias(:cajero), pago).show?
      assert PagoPolicy.new(membresias(:admin), pago).show?
      refute PagoPolicy.new(membresias(:bodeguero), pago).show?
    end
  end

  test "clientes: los busca y registra quien vende; el bodeguero no" do
    %i[admin supervisor cajero].each do |m|
      politica = ClientePolicy.new(membresias(m), Cliente)
      assert politica.index?, m
      assert politica.create?, m
    end
    refute ClientePolicy.new(membresias(:bodeguero), Cliente).index?
    refute ClientePolicy.new(membresias(:bodeguero), Cliente).create?
  end
end
