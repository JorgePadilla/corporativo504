# Frente dueño: inventario (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Producto,
# para no editar app/models/producto.rb (que es de la fundación).
#
# Las reglas del formulario de productos corren solo en el contexto :inventario
# (producto.save(context: :inventario)), para no cambiar lo que aceptan seeds, fixtures ni otros frentes.
module Producto::Inventariable
  extend ActiveSupport::Concern

  UNIDADES = %w[UND LB].freeze

  included do
    # Busca por código, nombre o medida (LIKE de SQLite: sin distinguir mayúsculas en ASCII). % y _ se buscan como
    # letras: sanitize_sql_like los escapa con una barra invertida y SQLite solo la respeta con ESCAPE.
    # Llantera: "205/55" encuentra la 205/55R16 de todas las marcas, aunque el nombre no lleve la medida.
    scope :buscar, ->(texto) {
      texto = texto.to_s.strip
      texto.empty? ? all : where("productos.codigo LIKE :patron ESCAPE '\\' OR productos.nombre LIKE :patron ESCAPE '\\' " \
                                 "OR productos.medida LIKE :patron ESCAPE '\\'", patron: "%#{sanitize_sql_like(texto)}%")
    }
    # Filtros de la llantera: medida que contiene el texto ("205/55", "R16") y condición (nueva | usada).
    scope :con_medida, ->(texto) {
      texto = texto.to_s.squish
      texto.empty? ? all : where("productos.medida LIKE ? ESCAPE '\\'", "%#{sanitize_sql_like(texto)}%")
    }
    scope :con_condicion, ->(condicion) { Producto.defined_enums.fetch("condicion").key?(condicion.to_s) ? where(condicion: condicion.to_s) : all }
    scope :ordenados, -> { order(:nombre, :id) }

    # Sin código, el producto nuevo recibe uno interno (P000001, P000002…): solo letras y números, que la pistola
    # teclea igual con cualquier distribución de teclado (docs/DECISIONES.md, "Etiquetas y escaneo").
    before_validation :asignar_codigo_interno, if: -> { new_record? && codigo.blank? }

    validates :unidad, inclusion: { in: UNIDADES }, on: :inventario
    validates :stock_minimo_milesimas, numericality: { greater_than_or_equal_to: 0 }, on: :inventario
    validate :textos_del_formulario, on: :inventario
  end

  class_methods do
    # El producto de un código escaneado: activo y con stock (un servicio no entra ni sale de bodega). Si el código
    # exacto no existe, prueba sin distinguir mayúsculas (la pistola con Bloq Mayús teclea "ll2055516mi").
    def por_codigo(texto)
      texto = texto.is_a?(String) ? texto.strip : ""
      return if texto.empty?

      candidatos = activos.con_stock
      candidatos.find_by(codigo: texto) || candidatos.where("lower(productos.codigo) = lower(?)", texto).order(:id).first
    end

    def categorias = where.not(categoria: nil).distinct.order(:categoria).pluck(:categoria)

    # { producto_id => milésimas } sumando las existencias de esas bodegas (sin fila = sin entrada en el hash).
    def existencias_en(bodegas, producto_ids)
      Existencia.where(bodega_id: bodegas.select(:id), producto_id: producto_ids).group(:producto_id).sum(:cantidad_milesimas)
    end

    # Productos con existencia <= stock mínimo en esas bodegas (igual que Existencia#bajo_minimo?).
    # Un producto sin fila de existencia (nunca tuvo movimientos ahí) cuenta como 0.
    def bajo_minimo_en(bodegas)
      suficientes = Existencia.where(bodega_id: bodegas.select(:id)).joins(:producto).group(:producto_id)
                              .having("SUM(existencias.cantidad_milesimas) > MAX(productos.stock_minimo_milesimas)")
                              .select(:producto_id)
      where.not(id: suficientes)
    end

    # Valor del inventario a costo promedio, en centavos (redondeo medio hacia arriba).
    def valor_en(bodegas)
      milesimas_por_centavo = Existencia.where(bodega_id: bodegas.select(:id)).joins(:producto)
                                        .sum("existencias.cantidad_milesimas * productos.costo_centavos")
      Rational(milesimas_por_centavo, Cantidad::ESCALA).round(half: :up)
    end
  end

  # Hay llantas (o tallas) en el catálogo: las pantallas muestran la medida y la condición solo entonces, para no
  # cargar de columnas vacías a una pulpería.
  class_methods do
    def con_medidas? = where.not(medida: nil).or(where.not(condicion: nil)).exists?
  end

  # Texto del producto en los selectores de compras, ajustes, traslados y consumos.
  def opcion_movimiento = "#{nombre} · #{codigo} (#{unidad})"

  # Precio con ISV en lempiras, como lo escribe la persona ("85.50"). Se guarda en precio_centavos.
  def precio_lempiras = @precio_lempiras || Inventario::Montos.texto(precio_centavos)

  def precio_lempiras=(texto)
    @precio_lempiras = texto.to_s
    @error_precio = nil
    centavos = Inventario::Montos.centavos(texto)
    # Fuera de rango no se asigna: el INTEGER de SQLite no lo guarda (ActiveModel::RangeError).
    return @error_precio = Inventario::Limites.mensaje_monto if Inventario::Limites.monto_excedido?(centavos)

    self.precio_centavos = centavos
  rescue ArgumentError
    @error_precio = texto.to_s.strip.empty? ? :blank : "no es un monto válido: use punto para los centavos (85.50)"
  end

  # Stock mínimo en la unidad del producto ("10", "2.5"). Se guarda en milésimas.
  def stock_minimo = @stock_minimo || Cantidad.formatear(stock_minimo_milesimas || 0)

  def stock_minimo=(texto)
    @stock_minimo = texto.to_s
    @error_stock_minimo = nil
    milesimas = texto.to_s.strip.empty? ? 0 : Cantidad.parse(texto)
    return @error_stock_minimo = Inventario::Limites.mensaje_cantidad if Inventario::Limites.cantidad_excedida?(milesimas)

    self.stock_minimo_milesimas = milesimas
  rescue ArgumentError
    @error_stock_minimo = "no es una cantidad válida: use punto para los decimales (2.5), máximo 3"
  end

  private
    def asignar_codigo_interno
      ultimo = Producto.where("productos.codigo GLOB 'P[0-9][0-9][0-9][0-9][0-9][0-9]'").maximum(:codigo)
      self.codigo = format("P%06d", ultimo.to_s.delete_prefix("P").to_i + 1)
    end

    def textos_del_formulario
      errors.add(:precio_centavos, @error_precio) if @error_precio
      errors.add(:stock_minimo_milesimas, @error_stock_minimo) if @error_stock_minimo
    end
end
