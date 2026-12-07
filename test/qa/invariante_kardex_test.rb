require "test_helper"

# Invariante del inventario que cruza frentes (corre en bin/qa y en bin/qa --final):
#   existencias = suma del kardex por (bodega, producto), en cada empresa, después de cualquier mezcla de
#   compras, traslados y ajustes (inventario), ventas (pos, Ventas::Cobrar), anulaciones de facturas y de notas de
#   crédito y devoluciones con nota de crédito (fiscal).
# Una secuencia mixta con semilla fija en dos bodegas de la empresa principal; antes, la empresa secundaria opera
# en sus propias dos bodegas y al final está intacta (ni un movimiento, existencia, documento ni costo cambia).
class QaInvarianteKardexTest < ActiveSupport::TestCase
  SEMILLA = 504
  PASOS = 60
  RTN = "05019005123499".freeze

  setup do
    @principal = empresas(:principal)
    @secundaria = empresas(:secundaria)
    @bodegas = [ bodegas(:centro), bodegas(:norte) ]
    @productos = [ productos(:arroz), productos(:cerveza), productos(:frijol) ]
    @sesion = sesiones_caja(:abierta) # Caja 1, Bodega Centro, CAI 01 y 06
    @azar = Random.new(SEMILLA)
  end

  test "secuencia mixta en dos bodegas y dos empresas: existencias = suma del kardex; la otra empresa intacta" do
    operar_en_secundaria!
    invariante!(@secundaria)
    foto = foto_de(@secundaria)

    hechas = Hash.new(0)
    PASOS.times do |paso|
      operacion = %i[compra compra venta venta traslado ajuste anular_factura nota_credito anular_nota].sample(random: @azar)
      hechas[operacion] += 1 if public_send(operacion)
      invariante!(@principal, "después del paso #{paso + 1} (#{operacion})")
    end

    tipos = sin_tenant { MovimientoInventario.where(empresa: @principal).distinct.pluck(:tipo).sort }
    assert_equal %w[ajuste anulacion compra devolucion traslado_entrada traslado_salida venta], tipos
    %i[compra venta traslado ajuste anular_factura nota_credito anular_nota].each do |operacion|
      assert_operator hechas[operacion], :>, 0, "la secuencia no hizo ninguna #{operacion}: cambie la semilla o los pasos"
    end
    # Las dos bodegas se movieron
    @bodegas.each { |bodega| assert sin_tenant { MovimientoInventario.where(bodega: bodega).exists? }, "#{bodega.nombre} sin movimientos" }

    assert_equal foto, foto_de(@secundaria), "la empresa secundaria cambió por operaciones de la principal"
    invariante!(@secundaria)
  end

  # --- Operaciones de la empresa principal (cada una devuelve true si se hizo) ---

  def compra
    producto = @productos.sample(random: @azar)
    formulario(Inventario::Compra, usuarios(:bodeguero), bodega_id: @bodegas.sample(random: @azar).id, producto_id: producto.id,
               cantidad: cantidad_texto(producto, 1..12), costo: format("%.2f", 10 + @azar.rand(20)), proveedor: "Proveedor QA")
  end

  def venta
    lineas = @productos.sample(1 + @azar.rand(3), random: @azar).map do |producto|
      { producto: producto, cantidad_milesimas: Cantidad.parse(cantidad_texto(producto, 1..4)) }
    end
    cliente = @azar.rand(2).zero? ? { cliente_documento: RTN, cliente_nombre: "Distribuidora del Norte, S.A." } : {}
    forma = %i[efectivo tarjeta].sample(random: @azar)
    Ventas::Cobrar.new(sesion_caja: @sesion, usuario: usuarios(:cajero)).cobrar!(lineas: lineas, forma: forma, **cliente)
    true
  end

  def traslado
    origen, destino = @bodegas.shuffle(random: @azar)
    producto = @productos.sample(random: @azar)
    disponible = con_tenant(@principal) { Existencia.where(bodega: origen, producto: producto).pick(:cantidad_milesimas).to_i }
    paso = producto.unidad == "LB" ? 250 : 1_000
    return false if disponible < paso

    cantidad = paso * (1 + @azar.rand(disponible / paso))
    formulario(Inventario::Traslado, usuarios(:bodeguero), bodega_origen_id: origen.id, bodega_destino_id: destino.id,
               producto_id: producto.id, cantidad: Cantidad.formatear(cantidad))
  end

  def ajuste
    producto = @productos.sample(random: @azar)
    formulario(Inventario::Ajuste, usuarios(:bodeguero), bodega_id: @bodegas.sample(random: @azar).id, producto_id: producto.id,
               sentido: %w[sumar restar].sample(random: @azar), cantidad: cantidad_texto(producto, 1..3), nota: "Conteo QA")
  end

  def anular_factura
    factura = con_tenant(@principal) do
      Factura.factura.emitida.where.not(id: Factura.nota_credito.emitida.select(:factura_referencia_id)).order(:id).to_a.sample(random: @azar)
    end
    return false unless factura

    Facturacion::Anulacion.new(factura: factura, usuario: usuarios(:supervisor)).anular!(motivo: "Anulación QA")
    true
  end

  def nota_credito
    factura = con_tenant(@principal) { Factura.factura.emitida.where(cliente_rtn: RTN).order(:id).to_a.shuffle(random: @azar) }
                .find { |f| Facturacion::NotaCredito.new(factura: f, usuario: usuarios(:supervisor)).bloqueo.nil? }
    return false unless factura

    nc = Facturacion::NotaCredito.new(factura: factura, sesion_caja: @sesion, usuario: usuarios(:supervisor))
    linea = nc.lineas.reject(&:agotada?).sample(random: @azar)
    cantidad = [ linea.disponible_milesimas, linea.unidad == "LB" ? 500 : 1_000 ].min
    nc.emitir!(cantidades: { linea.clave => cantidad }, motivo: "Devolución QA #{factura.numero}",
               forma_pago: %w[efectivo tarjeta].sample(random: @azar))
    true
  end

  def anular_nota
    nota = con_tenant(@principal) { Factura.nota_credito.emitida.order(:id).to_a.sample(random: @azar) }
    return false unless nota

    Facturacion::Anulacion.new(factura: nota, usuario: usuarios(:supervisor)).anular!(motivo: "Nota anulada QA")
    true
  end

  private
    def formulario(clase, usuario, **atributos)
      con_tenant(@principal) do
        registro = clase.new(bodegas: Bodega.all, usuario: usuario, **atributos)
        assert registro.guardar, "#{clase.name}: #{registro.errors.full_messages.to_sentence}"
      end
      true
    end

    # Cantidad escrita como la escribe la persona: entera en UND, con decimales en LB.
    def cantidad_texto(producto, rango)
      entero = @azar.rand(rango)
      producto.unidad == "LB" ? Cantidad.formatear(entero * 1_000 + [ 0, 250, 500, 750 ].sample(random: @azar)) : entero.to_s
    end

    # La empresa secundaria: compra, traslado a una segunda bodega, ajuste y una venta por el POS (Ventas::Cobrar).
    def operar_en_secundaria!
      con_tenant(@secundaria) do
        patio = Bodega.create!(tienda: tiendas(:segunda), nombre: "Bodega Patio")
        bodegas = Bodega.all
        clavos = productos(:clavos)
        assert Inventario::Compra.new(bodegas: bodegas, usuario: usuarios(:cajero_segunda), bodega_id: bodegas(:segunda).id,
                                      producto_id: clavos.id, cantidad: "40.5", costo: "25.00", proveedor: "Ferremax").guardar
        assert Inventario::Traslado.new(bodegas: bodegas, usuario: usuarios(:cajero_segunda), bodega_origen_id: bodegas(:segunda).id,
                                        bodega_destino_id: patio.id, producto_id: clavos.id, cantidad: "10.25").guardar
        assert Inventario::Ajuste.new(bodegas: bodegas, usuario: usuarios(:cajero_segunda), bodega_id: patio.id, producto_id: clavos.id,
                                      sentido: "restar", cantidad: "0.25", nota: "Merma").guardar
      end
      Ventas::Cobrar.new(sesion_caja: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda))
                    .cobrar!(lineas: [ { producto: productos(:clavos), cantidad_milesimas: 2_500 } ], forma: :efectivo)
      con_tenant(@secundaria) do
        assert_equal 27_750, Existencia.find_by!(bodega: bodegas(:segunda), producto: productos(:clavos)).cantidad_milesimas
        assert_equal 10_000, Existencia.where.not(bodega: bodegas(:segunda)).sole.cantidad_milesimas
      end
    end

    # existencias = suma del kardex por (bodega, producto) en la empresa; ninguna existencia sin kardex ni al revés,
    # y el kardex de la empresa solo toca bodegas y productos de la empresa.
    def invariante!(empresa, cuando = nil)
      sin_tenant do
        sumas = MovimientoInventario.where(empresa: empresa).group(:bodega_id, :producto_id).sum(:cantidad_milesimas)
        existencias = Existencia.where(empresa: empresa).pluck(:bodega_id, :producto_id, :cantidad_milesimas).to_h { |b, p, c| [ [ b, p ], c ] }
        assert_equal sumas, existencias, "#{empresa.razon_social}: existencias distintas de la suma del kardex #{cuando}"
        ajenos = MovimientoInventario.where(empresa: empresa).joins(:bodega, :producto)
                                     .where("bodegas.empresa_id != movimientos_inventario.empresa_id OR productos.empresa_id != movimientos_inventario.empresa_id")
        assert_empty ajenos.pluck(:id), "#{empresa.razon_social}: kardex con bodega o producto de otra empresa #{cuando}"
      end
    end

    def foto_de(empresa)
      sin_tenant do
        { movimientos: MovimientoInventario.where(empresa: empresa).order(:id).pluck(:id, :bodega_id, :producto_id, :tipo, :cantidad_milesimas),
          existencias: Existencia.where(empresa: empresa).order(:id).pluck(:id, :cantidad_milesimas, :updated_at),
          documentos: Factura.where(empresa: empresa).order(:id).pluck(:id, :numero, :estado, :total_centavos),
          pagos: Pago.where(empresa: empresa).order(:id).pluck(:id, :monto_centavos),
          costos: Producto.where(empresa: empresa).order(:id).pluck(:id, :costo_centavos) }
      end
    end
end
