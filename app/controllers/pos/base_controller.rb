# Base de los controladores de la caja (frente pos). La caja se busca con el tenant fijado (otra empresa → 404)
# y la autoriza Pos::VentaPolicy (tienda de la membresía, vender, turno propio o de la tienda).
class Pos::BaseController < ApplicationController
  PRODUCTOS_POR_PAGINA = 24

  # Ayudantes de la pantalla de venta. Viven en app/models/pos/ (carpeta del frente, docs/CONTRATOS.md),
  # no en app/helpers/, así que se declaran aquí.
  helper Pos::VentaHelper

  private
    # Un parámetro de texto: si llega con otra forma (p. ej. ?categoria[a]=b en una URL armada a mano), nil.
    def texto_param(clave)
      valor = params[clave]
      valor if valor.is_a?(String)
    end

    def cargar_caja
      @caja = Caja.activas.includes(:tienda, :bodega).find(params[:caja_id])
    end

    def autorizar_venta(accion = :show?)
      authorize @caja, accion, policy_class: Pos::VentaPolicy
    end

    # Rutas de otros frentes (docs/CONTRATOS.md, "Rutas entre frentes"): se usan si ya existen en la rama.
    def ruta_abrir_caja(caja) = (caja_abrir_path(caja) if respond_to?(:caja_abrir_path))

    # Productos activos para las tarjetas: un código exacto (escáner) primero; si no, por nombre o código.
    # Nunca se pinta el catálogo completo (5,000 productos): siempre con límite.
    def buscar_productos(q: nil, categoria: nil)
      q = q.to_s.strip
      @exacto = q.present? ? Producto.activos.find_by(codigo: q) : nil
      return [ @exacto ] if @exacto

      productos = Producto.activos.order(:nombre).limit(PRODUCTOS_POR_PAGINA)
      productos = productos.where(categoria: categoria) if categoria.present?
      if q.present?
        patron = "%#{Producto.sanitize_sql_like(q)}%"
        productos = productos.where("productos.nombre LIKE :p OR productos.codigo LIKE :p", p: patron)
      end
      productos.to_a
    end

    # Lo que pinta la pantalla de venta. `lineas` y `datos` reponen el carrito y el cobro tras un rechazo.
    # Cada carga lleva un token de cobro nuevo (idempotencia: ver Ventas::Cobrar); tras un rechazo no quedó nada
    # guardado con el anterior, y uno nuevo evita que un carrito corregido choque con el de otra venta.
    def preparar_pantalla(lineas: [], datos: {})
      @token_cobro = SecureRandom.urlsafe_base64(24)
      @cai = Pos::EstadoCai.new(@caja)
      @categorias = Producto.activos.where.not(categoria: [ nil, "" ]).distinct.order(:categoria).pluck(:categoria)
      @productos = buscar_productos
      @existencias = existencias_de(@productos)
      @lineas_iniciales = lineas
      @datos = datos
    end

    def existencias_de(productos)
      Existencia.where(bodega_id: @caja.bodega_id, producto_id: productos.map(&:id)).pluck(:producto_id, :cantidad_milesimas).to_h
    end
end
