require "test_helper"

# Reglas de Producto::Servicio (cambio entre bien y servicio) y de RecetaItem::Receta / Inventario::Receta.
class ServiciosReglasTest < ActiveSupport::TestCase
  include ServiciosPruebasHelper

  setup do
    @empresa = empresas(:principal)
    @guantes = insumo!("GUANTE-M", "Guantes de nitrilo (par)", costo: 450)
    @limpieza = servicio!("LIMP-01", "Limpieza dental", precio: 80_000)
  end

  def en_empresa(&) = con_tenant(@empresa, &)

  # --- Producto::Servicio ---

  test "un bien sin movimientos pasa a servicio y su stock mínimo queda en 0" do
    en_empresa do
      producto = Producto.create!(codigo: "CONS-99", nombre: "Consulta", unidad: "UND", precio_centavos: 1_000,
                                  tipo_isv: "exento", stock_minimo_milesimas: 5_000)
      assert producto.update(servicio: true)
      assert_equal 0, producto.reload.stock_minimo_milesimas
    end
  end

  test "un bien con movimientos de kardex o existencias no pasa a servicio" do
    entrada!(@guantes, 1_000)
    en_empresa do
      refute @guantes.update(servicio: true)
      assert_match "ya tiene movimientos de inventario", @guantes.errors[:servicio].to_sentence
      refute_predicate @guantes.reload, :servicio?
    end
  end

  test "un insumo de una receta no pasa a servicio" do
    en_empresa do
      RecetaItem.create!(producto: @limpieza, insumo: @guantes, cantidad_milesimas: 2_000)
      refute @guantes.update(servicio: true)
      assert_match "es insumo de la receta", @guantes.errors[:servicio].to_sentence
    end
  end

  test "un servicio con ventas no vuelve a ser bien" do
    Ventas::Cobrar.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
                  .cobrar!(lineas: [ { producto: @limpieza, cantidad_milesimas: 1_000 } ], forma: :efectivo)
    en_empresa do
      refute @limpieza.update(servicio: false)
      assert_match "ya se facturó", @limpieza.errors[:servicio].to_sentence
    end
  end

  test "un servicio con receta no vuelve a ser bien hasta quitarla; sin receta ni ventas, sí" do
    en_empresa do
      RecetaItem.create!(producto: @limpieza, insumo: @guantes, cantidad_milesimas: 2_000)
      refute @limpieza.update(servicio: false)
      assert_match "tiene receta", @limpieza.errors[:servicio].to_sentence

      RecetaItem.reemplazar!(@limpieza, [])
      assert @limpieza.update(servicio: false)
    end
  end

  test "las reglas no corren si servicio no cambia (otros campos del producto se editan igual)" do
    entrada!(@guantes, 1_000)
    en_empresa { assert @guantes.update(nombre: "Guantes de nitrilo talla M (par)") }
  end

  test "un servicio no se puede mover en el kardex" do
    en_empresa do
      assert_raises(Inventario::Kardex::SinStock) do
        Inventario::Kardex.registrar!(bodega: bodegas(:centro), producto: @limpieza, tipo: :ajuste, cantidad_milesimas: 1_000,
                                      referencia: nil, usuario: usuarios(:admin))
      end
    end
  end

  test "costo de la receta: Σ costo × cantidad / 1000, medio centavo hacia arriba" do
    brocha = insumo!("BROCHA-01", "Brocha", costo: 1_001)
    en_empresa do
      RecetaItem.reemplazar!(@limpieza, [ { insumo: @guantes, cantidad_milesimas: 2_000 },
                                          { insumo: brocha, cantidad_milesimas: 500 } ])
      assert_equal 900 + 501, @limpieza.costo_receta_centavos, "450×2 + 1001×0.5 = 1400.5 → 1401"
      assert_equal 0, servicio!("CONS-01", "Consulta").costo_receta_centavos
    end
  end

  # --- RecetaItem::Receta ---

  test "la receta es de un servicio y el insumo es un producto con stock, sin repetirse" do
    en_empresa do
      bien = RecetaItem.new(producto: @guantes, insumo: productos(:arroz), cantidad_milesimas: 1_000)
      refute_predicate bien, :valid?
      assert_match "no es un servicio", bien.errors.full_messages.to_sentence

      otro_servicio = servicio!("CONS-01", "Consulta")
      con_servicio = RecetaItem.new(producto: @limpieza, insumo: otro_servicio, cantidad_milesimas: 1_000)
      refute_predicate con_servicio, :valid?
      assert_match "Consulta es un servicio", con_servicio.errors.full_messages.to_sentence

      RecetaItem.create!(producto: @limpieza, insumo: @guantes, cantidad_milesimas: 1_000)
      repetido = RecetaItem.new(producto: @limpieza, insumo: @guantes, cantidad_milesimas: 2_000)
      refute_predicate repetido, :valid?

      cero = RecetaItem.new(producto: @limpieza, insumo: productos(:arroz), cantidad_milesimas: 0)
      refute_predicate cero, :valid?
    end
  end

  test "un insumo de otra empresa se rechaza" do
    clavos = productos(:clavos) # empresa secundaria
    en_empresa do
      fila = RecetaItem.new(producto: @limpieza, insumo: clavos, cantidad_milesimas: 1_000)
      refute_predicate fila, :valid?
      assert_match "no es de esta empresa", fila.errors.full_messages.to_sentence

      receta = Inventario::Receta.new(servicio: @limpieza, lineas: [ { insumo: clavos.codigo, cantidad: "1" } ])
      refute receta.guardar
      assert_match "no hay un producto con el código “CLAVO-2”", receta.errors.full_messages.to_sentence
    end
  end

  # --- Inventario::Receta (editor) ---

  test "el editor reemplaza la receta completa e ignora las filas vacías" do
    brocha = insumo!("BROCHA-01", "Brocha de profilaxis")
    en_empresa do
      RecetaItem.create!(producto: @limpieza, insumo: productos(:arroz), cantidad_milesimas: 1_000)
      receta = Inventario::Receta.new(servicio: @limpieza, lineas: [
        { insumo: "GUANTE-M", cantidad: "2" }, { insumo: "", cantidad: "" }, { insumo: "brocha de profilaxis", cantidad: "0.5" }
      ])
      assert receta.guardar, receta.errors.full_messages.to_sentence
      assert_equal [ [ @guantes.id, 2_000 ], [ brocha.id, 500 ] ],
                   @limpieza.receta_items.order(:id).pluck(:insumo_id, :cantidad_milesimas)

      assert Inventario::Receta.new(servicio: @limpieza, lineas: [ { insumo: "", cantidad: "" } ]).guardar
      assert_empty @limpieza.receta_items.reload, "sin filas, la receta queda vacía"
    end
  end

  test "el editor rechaza insumos repetidos, cantidades malas, inactivos y servicios sin tocar la receta guardada" do
    inactivo = insumo!("VIEJO-01", "Insumo viejo", activo: false)
    en_empresa do
      RecetaItem.create!(producto: @limpieza, insumo: @guantes, cantidad_milesimas: 1_000)
      receta = Inventario::Receta.new(servicio: @limpieza, lineas: [
        { insumo: "GUANTE-M", cantidad: "2" }, { insumo: "GUANTE-M", cantidad: "1" }, { insumo: "7421000000017", cantidad: "1,5" },
        { insumo: "FRIJOL-LB", cantidad: "0" }, { insumo: inactivo.codigo, cantidad: "1" }, { insumo: "LIMP-01", cantidad: "1" },
        { insumo: "", cantidad: "3" }, { insumo: "CERVEZA", cantidad: "" }
      ])
      refute receta.guardar
      mensajes = receta.errors.full_messages
      assert_includes mensajes, "Fila 2: Guantes de nitrilo (par) ya está en la fila 1; sume las cantidades en una sola."
      assert(mensajes.any? { |m| m.start_with?("Fila 3: la cantidad no es válida") })
      assert_includes mensajes, "Fila 4: la cantidad debe ser mayor que cero."
      assert_includes mensajes, "Fila 5: Insumo viejo está inactivo."
      assert_includes mensajes, "Fila 6: Limpieza dental es un servicio; el insumo debe ser un producto con inventario."
      assert_includes mensajes, "Fila 7: escoja el insumo."
      assert_includes mensajes, "Fila 8: escriba la cantidad."
      assert_equal [ [ @guantes.id, 1_000 ] ], @limpieza.receta_items.reload.pluck(:insumo_id, :cantidad_milesimas)
    end
  end

  test "un insumo que ya estaba en la receta y se desactivó se conserva al volver a guardar" do
    en_empresa do
      RecetaItem.create!(producto: @limpieza, insumo: @guantes, cantidad_milesimas: 1_000)
      @guantes.update!(activo: false)
      receta = Inventario::Receta.new(servicio: @limpieza, lineas: [ { insumo: "GUANTE-M", cantidad: "3" } ])
      assert receta.guardar, receta.errors.full_messages.to_sentence
      assert_equal [ 3_000 ], @limpieza.receta_items.reload.pluck(:cantidad_milesimas)
    end
  end

  test "una receta enorme se rechaza sin buscar cada fila" do
    en_empresa do
      lineas = Array.new(Producto::Servicio::RECETA_MAXIMA + 1) { |i| { insumo: "X-#{i}", cantidad: "1" } }
      receta = Inventario::Receta.new(servicio: @limpieza, lineas: lineas)
      refute receta.guardar
      assert_equal [ "La receta tiene 51 insumos: el máximo es 50." ], receta.errors.full_messages
    end
  end
end
