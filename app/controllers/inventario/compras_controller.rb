# Compras a proveedores: la factura completa (varias líneas) en una sola transacción, con la foto de la factura
# adjunta. Cada línea es un movimiento de kardex `compra` que recalcula el costo promedio del producto.
# Permiso: registrar_compras (admin y bodeguero) y el módulo inventario (CompraPolicy). La foto solo se sirve por
# aquí, después de autorizar: Active Storage no tiene rutas públicas.
module Inventario
  class ComprasController < BaseController
    CAMPOS = [ :bodega_id, :proveedor_id, :proveedor, :referencia, :nota, :foto, { lineas: [ [ :producto_id, :cantidad, :costo ] ] } ].freeze
    FILAS_INICIALES = 3

    def index
      authorize ::Compra
      @filtro = Inventario::CompraFiltro.new(params)
      compras = @filtro.aplicar(policy_scope(::Compra))
      @compras = paginar(compras.recientes).includes(:bodega, :usuario, :proveedor_registrado).with_attached_foto.to_a
      @lineas_por_compra = MovimientoInventario.where(compra_id: @compras.map(&:id)).group(:compra_id).count
      @hay_compras = @compras.any? || policy_scope(::Compra).exists?
      @proveedores_filtro = policy_scope(Proveedor).por_nombre.to_a
    end

    def show
      @compra = authorize policy_scope(::Compra).includes(:proveedor_registrado).find(params[:id])
      @movimientos = @compra.movimientos.includes(:producto).order(:id).to_a
    end

    def new
      authorize ::Compra, :create?
      producto_id = params[:producto_id].presence || producto_escaneado&.id
      filas = [ { producto_id: producto_id } ] + Array.new(FILAS_INICIALES - 1) { {} }
      # ?proveedor_id= viene de "+ Nuevo proveedor" (Inventario::ProveedoresController con volver=compra).
      proveedor_id = params[:proveedor_id].is_a?(String) ? params[:proveedor_id].presence : nil
      @compra = formulario(bodega_id: params[:bodega_id].presence || bodega_unica&.id, proveedor_id: proveedor_id, lineas: filas)
      preparar_formulario
    end

    def create
      authorize ::Compra, :create?
      @compra = formulario(**formulario_params(:inventario_compra, *CAMPOS))
      if @compra.guardar
        compra = @compra.registro
        aviso = if @compra.repetida?
          "Esta compra ya estaba registrada (doble envío): no se registró otra vez."
        else
          "Compra registrada: #{helpers.pluralize(@compra.lineas.size, "línea", plural: "líneas")} por " \
          "#{Dinero.lempiras(compra.total_centavos)} en #{compra.bodega.nombre}."
        end
        redirect_to inventario_compra_path(compra), notice: aviso, status: :see_other
      else
        preparar_formulario
        render :new, status: :unprocessable_entity
      end
    end

    # La foto de la factura del proveedor: solo después de autorizar (empresa, rol, bodega y módulo). Una compra de
    # otra empresa o de una bodega que no puede ver da 404.
    def foto
      @compra = authorize policy_scope(::Compra).find(params[:id]), :foto?
      adjunto = @compra.foto
      raise ActiveRecord::RecordNotFound unless adjunto.attached?

      tipo = adjunto.blob.content_type
      if ::Compra::Registro::FOTO_TIPOS.include?(tipo)
        send_data adjunto.download, type: tipo, disposition: :inline, filename: adjunto.filename.sanitized
      else
        send_data adjunto.download, type: "application/octet-stream", disposition: :attachment, filename: adjunto.filename.sanitized
      end
      response.headers["Cache-Control"] = "private, no-store"
    end

    private
      def formulario(**atributos) = Inventario::Compra.new(bodegas: policy_scope(Bodega), usuario: Current.usuario, **atributos)

      # Productos que se pueden comprar (activos y sin ser servicio), hasta el tope del selector, más los ya escogidos.
      def preparar_formulario
        limite = Inventario::InventarioHelper::LIMITE_OPCIONES_PRODUCTOS
        comprables = Producto.activos.con_stock
        @catalogo_grande = comprables.count > limite
        texto = params[:buscar].is_a?(String) ? params[:buscar].strip : ""
        productos = comprables.buscar(texto).ordenados.limit(limite).to_a
        escogidos = @compra.filas.filter_map { |fila| fila.producto&.id }
        faltan = escogidos - productos.map(&:id)
        productos += comprables.where(id: faltan).ordenados.to_a if faltan.any?
        @opciones_productos = productos.map { |p| [ p.opcion_movimiento, p.id.to_s ] }
        @bodegas_opciones = @compra.bodegas.ordenadas.includes(:tienda).to_a
        # Solo proveedores activos de la empresa (acts_as_tenant); uno inactivo o ajeno no se ofrece ni se acepta.
        @proveedores_opciones = policy_scope(Proveedor).activos.por_nombre.map { |p| [ p.opcion, p.id.to_s ] }
      end

      # El escáner manda el código exacto en ?buscar=: esa fila queda escogida.
      def producto_escaneado = Producto.por_codigo(params[:buscar])

      def bodega_unica
        bodegas = policy_scope(Bodega).activas.limit(2).to_a
        bodegas.first if bodegas.one?
      end
  end
end
