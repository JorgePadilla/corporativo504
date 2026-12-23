# Base de los controladores de la caja (frente pos). La caja se busca con el tenant fijado (otra empresa → 404)
# y la autoriza Pos::VentaPolicy (tienda de la membresía, vender, turno propio o de la tienda).
class Pos::BaseController < ApplicationController
  PRODUCTOS_POR_PAGINA = 24
  TIPOS_CLIENTE = %w[consumidor_final rtn].freeze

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

    # Productos activos para las tarjetas: un código exacto (escáner) primero; si no, por nombre, código o medida
    # (Producto.buscar: "205/55" trae la 205/55R16 de todas las marcas).
    # Nunca se pinta el catálogo completo (5,000 productos): siempre con límite.
    def buscar_productos(q: nil, categoria: nil)
      q = q.to_s.strip
      @exacto = q.present? ? Producto.activos.find_by(codigo: q) : nil
      return [ @exacto ] if @exacto

      productos = Producto.activos.order(:nombre).limit(PRODUCTOS_POR_PAGINA)
      productos = productos.where(categoria: categoria) if categoria.present?
      productos.buscar(q).to_a
    end

    # Lo que pinta la pantalla de venta. `lineas` y `datos` reponen el carrito y el cobro tras un rechazo o al
    # precargar una cotización. Cada carga lleva un token de cobro nuevo (idempotencia: ver Ventas::Cobrar).
    def preparar_pantalla(lineas: [], datos: {}, cotizacion: nil)
      @token_cobro = SecureRandom.urlsafe_base64(24)
      @cai = Pos::EstadoCai.new(@caja)
      @categorias = Producto.activos.where.not(categoria: [ nil, "" ]).distinct.order(:categoria).pluck(:categoria)
      @productos = buscar_productos
      @existencias = existencias_de(@productos)
      @lineas_iniciales = lineas
      @datos = datos
      @cotizacion_activa = cotizacion
    end

    def existencias_de(productos)
      Existencia.where(bodega_id: @caja.bodega_id, producto_id: productos.map(&:id)).pluck(:producto_id, :cantidad_milesimas).to_h
    end

    def parametros_de_lineas
      lineas = params[:lineas]
      lineas = lineas.values if lineas.respond_to?(:values) && !lineas.is_a?(Array)
      Array(lineas).select { |l| l.respond_to?(:permit) }.map { |l| l.permit(:producto_id, :cantidad, :descuento) }
    end

    def productos_de(lineas)
      @productos_de ||= Producto.where(id: lineas.map { |l| l[:producto_id] }).index_by(&:id)
    end

    def lineas_del_carrito!(verbo: "la venta")
      lineas = parametros_de_lineas
      productos = productos_de(lineas)
      lineas.map do |linea|
        producto = productos[linea[:producto_id].to_i] or
          raise Ventas::Error, "Un producto de #{verbo} ya no existe: quítelo e intente de nuevo."
        {
          producto: producto,
          cantidad_milesimas: cantidad_de_linea(linea[:cantidad], producto),
          descuento_centavos: Pos::Monto.centavos(linea[:descuento], campo: "El descuento de #{producto.nombre}") || 0
        }
      end
    end

    def cantidad_de_linea(texto, producto)
      Cantidad.parse(texto.to_s) || raise(Ventas::Error, "Escriba la cantidad de #{producto.nombre}.")
    rescue ArgumentError => error
      raise Ventas::Error, "#{producto.nombre}: #{error.message}"
    end

    # Si el cajero eligió explícitamente "Con RTN", el servidor exige un RTN de 14 dígitos antes de emitir.
    def documento_del_cliente!
      documento = texto_param(:cliente_documento)
      if texto_param(:tipo_cliente) == "rtn"
        tipo, _numero = Cliente.documento_de_venta(documento)
        unless tipo == :rtn
          raise Ventas::Error, "Seleccionó documento con RTN: ingrese un RTN válido de 14 dígitos."
        end
      end
      documento
    end

    # El carrito tal como lo mandó la pantalla (los textos sin interpretar: el cajero los corrige).
    def lineas_para_reponer
      lineas = parametros_de_lineas
      productos = productos_de(lineas)
      lineas.filter_map do |linea|
        producto = productos[linea[:producto_id].to_i]
        producto && helpers.linea_de_carrito(producto, cantidad: linea[:cantidad].to_s, descuento: linea[:descuento].to_s)
      end
    end

    def datos_para_reponer
      {
        forma: texto_param(:forma),
        tipo_cliente: texto_param(:tipo_cliente).presence_in(TIPOS_CLIENTE),
        cliente_documento: texto_param(:cliente_documento),
        cliente_nombre: texto_param(:cliente_nombre),
        efectivo_recibido: texto_param(:efectivo_recibido),
        referencia: texto_param(:referencia),
        cotizacion_id: texto_param(:cotizacion_id),
        autoriza_id: texto_param(:autoriza_id),
        dias_vigencia: texto_param(:dias_vigencia),
        notas_cotizacion: texto_param(:notas_cotizacion)
      }.compact
    end

    def buscar_cotizacion_autorizada(id)
      return if id.blank? || !id.to_s.match?(/\A\d+\z/)

      cotizacion = Cotizacion.find_by(id: id.to_i)
      return if cotizacion.nil?

      authorize cotizacion, :show?
      cotizacion
    end

    # Quien autoriza el descuento: un usuario de esta empresa (Ventas::Cobrar revisa rol, tienda y PIN). Membresia no es
    # tenant: se busca por la empresa activa para que el id de un usuario de otra empresa no encuentre a nadie.
    def autorizador_del_cobro
      id = texto_param(:autoriza_id)
      return if id.blank? || !id.match?(/\A\d+\z/)

      Membresia.activas.where(empresa_id: Current.empresa.id).find_by(usuario_id: id.to_i)&.usuario
    end

    # Admins y supervisores activos de la empresa que pueden autorizar en esta tienda (menos quien cobra), con su PIN.
    def autorizadores_de_descuento
      Membresia.activas.includes(:usuario).where(empresa_id: Current.empresa.id, rol: Permisos::MATRIZ[:autorizar_descuentos])
               .where("membresias.tienda_id IS NULL OR membresias.tienda_id = ?", @caja.tienda_id)
               .map(&:usuario).select(&:activo?).reject { |u| u.id == Current.usuario.id }.sort_by(&:nombre)
    end
end
