# Único punto de escritura del inventario: crea el movimiento de kardex y ajusta la existencia
# de la bodega en la misma transacción. Las existencias siempre = suma del kardex por bodega.
#
#   resultado = Inventario::Kardex.registrar!(
#     bodega:, producto:, tipo: :venta, cantidad_milesimas: -1500,
#     costo_unit_centavos: nil,        # nil = costo promedio actual del producto
#     referencia: "000-001-01-00000042", usuario: Current.usuario,
#     proveedor: nil, nota: nil,
#     compra: nil, orden_consumo: nil)   # encabezado del documento que agrupa las líneas (opcional)
#   resultado.movimiento      # MovimientoInventario creado
#   resultado.existencia      # Existencia de la bodega, ya actualizada
#   resultado.stock_negativo? # true si la existencia quedó < 0 (se permite al vender: la UI avisa)
#
# Signo de cantidad_milesimas (lo da quien llama; se valida por tipo):
#   compra, traslado_entrada, devolucion   > 0
#   venta, traslado_salida, consumo        < 0
#   ajuste, anulacion                      != 0 (anular una factura devuelve: +; anular una nota de crédito: -)
#
# Costo promedio (productos.costo_centavos, uno por producto en toda la empresa) solo cambia con
# `compra`:
#   stock previo = suma de existencias del producto en todas las bodegas
#   si stock previo <= 0  => costo nuevo = costo de la compra
#   si no                 => (stock*costo + cantidad*costo_compra) / (stock + cantidad), redondeo medio hacia arriba
#
# Lanza ActiveRecord::RecordInvalid si el movimiento no es válido, y ArgumentError si la bodega y
# el producto no son de la misma empresa (o de otra que el tenant actual).
# Un producto `servicio` no lleva stock: Inventario::Kardex::SinStock (subclase de ArgumentError). Quien vende un
# servicio no llama al kardex por él (registra el consumo de su receta).
# Una bodega inactiva no recibe movimientos: Inventario::Kardex::BodegaInactiva (subclase de ArgumentError) con un
# mensaje en español para mostrar al usuario. Quien llama lo convierte en su error de pantalla (Ventas::Error,
# Facturacion::Error) o lo deja en errors (Inventario::Formulario rescata ArgumentError).
# Si se llama dentro de otra transacción (la venta), corre en un savepoint propio (requires_new): si falla,
# se deshacen juntos el movimiento y la existencia aunque el llamador rescate el error y siga, y si la
# transacción de afuera se deshace, se deshace también lo del kardex.
module Inventario
  module Kardex
    # La bodega está desactivada: no se le registran movimientos (ni ventas, ni compras, ni anulaciones).
    # El producto es un servicio: no lleva existencias.
    class SinStock < ArgumentError
      attr_reader :producto

      def initialize(producto)
        @producto = producto
        super("#{producto.nombre} es un servicio: no lleva inventario.")
      end
    end

    class BodegaInactiva < ArgumentError
      attr_reader :bodega

      def initialize(bodega)
        @bodega = bodega
        super("La bodega #{bodega.nombre} está inactiva: no se le pueden registrar movimientos de inventario. " \
              "Actívela o use otra bodega.")
      end
    end

    Resultado = Data.define(:movimiento, :existencia) do
      def stock_negativo? = existencia.cantidad_milesimas.negative?
    end

    module_function

    def registrar!(bodega:, producto:, tipo:, cantidad_milesimas:, referencia:, usuario:, costo_unit_centavos: nil,
                   proveedor: nil, nota: nil, compra: nil, orden_consumo: nil)
      verificar_empresa!(bodega, producto)
      raise BodegaInactiva, bodega unless bodega.activa?
      raise SinStock, producto if producto.servicio?

      ActiveRecord::Base.transaction(requires_new: true) do
        # El costo promedio se relee dentro de la transacción (otra compra pudo cambiarlo).
        costo_promedio = Producto.unscoped.where(id: producto.id).pick(:costo_centavos) # sin_tenant: producto ya verificado (verificar_empresa!)
        costo = costo_unit_centavos.nil? ? costo_promedio : costo_unit_centavos

        movimiento = MovimientoInventario.create!(
          empresa_id: bodega.empresa_id, bodega: bodega, producto: producto, tipo: tipo.to_s,
          cantidad_milesimas: cantidad_milesimas, costo_unit_centavos: costo, referencia: referencia,
          usuario: usuario, proveedor: proveedor, nota: nota, compra: compra, orden_consumo: orden_consumo
        )

        actualizar_costo_promedio!(producto, costo_promedio, cantidad_milesimas, costo) if movimiento.tipo_compra?
        existencia = sumar_existencia!(bodega, producto, cantidad_milesimas)

        Resultado.new(movimiento: movimiento, existencia: existencia)
      end
    end

    def verificar_empresa!(bodega, producto)
      empresas = [ bodega.empresa_id, producto.empresa_id ]
      empresas << ActsAsTenant.current_tenant.id if ActsAsTenant.current_tenant
      raise ArgumentError, "La bodega y el producto deben ser de la misma empresa" unless empresas.uniq.size == 1
    end

    def sumar_existencia!(bodega, producto, cantidad)
      existencia = Existencia.find_or_create_by!(empresa_id: bodega.empresa_id, bodega: bodega, producto: producto)
      # Suma en SQL: no depende de lo que se haya leído antes.
      Existencia.where(id: existencia.id)
                .update_all([ "cantidad_milesimas = cantidad_milesimas + ?, updated_at = ?", cantidad, Time.current ])
      existencia.reload
    end

    def actualizar_costo_promedio!(producto, costo_previo, cantidad, costo)
      stock = Existencia.unscoped.where(producto_id: producto.id).sum(:cantidad_milesimas) # sin_tenant: un producto es de una sola empresa
      nuevo =
        if stock <= 0
          costo
        else
          (Rational(stock * costo_previo + cantidad * costo, stock + cantidad) + Rational(1, 2)).floor
        end
      producto.update_columns(costo_centavos: nuevo, updated_at: Time.current)
    end
    private_class_method :verificar_empresa!, :sumar_existencia!, :actualizar_costo_promedio!
  end
end
