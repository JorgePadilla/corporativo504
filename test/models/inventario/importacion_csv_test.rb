require "test_helper"

# Lectura del CSV de la importación de productos: separadores, BOM, codificación, encabezados y filas.
class Inventario::ImportacionCsvTest < ActiveSupport::TestCase
  Csv = Inventario::ImportacionCsv

  def leer(texto) = Csv.leer(Csv.decodificar(texto.b))

  test "coma o punto y coma: el separador sale del encabezado aunque los montos lleven coma de miles" do
    con_coma = leer(%(codigo,nombre,precio\nLL1,"Llanta, 15 pulgadas","1,750.50"\n))
    con_punto_y_coma = leer("codigo;nombre;precio\nLL1;Llanta, 15 pulgadas;1,750.50\n")

    [ con_coma, con_punto_y_coma ].each do |lectura|
      assert_equal [ { "codigo" => "LL1", "nombre" => "Llanta, 15 pulgadas", "precio" => "1,750.50" } ],
                   lectura.filas.map(&:valores)
    end
  end

  test "UTF-8 con BOM (Excel «CSV UTF-8») y saltos de línea de Windows" do
    lectura = leer("﻿Código;Categoría;Nombre;Precio\r\nLL1;Llantas;Válvula;10\r\n")
    assert_equal({ "codigo" => "LL1", "categoria" => "Llantas", "nombre" => "Válvula", "precio" => "10" }, lectura.filas.first.valores)
  end

  test "un archivo que no es UTF-8 se lee como Windows-1252 (el «CSV» a secas de Excel)" do
    texto = Csv.decodificar("codigo;nombre;categor\xEDa;precio\nV1;V\xE1lvula;Accesorios;10\n".b)
    assert_equal "Válvula", Csv.leer(texto).filas.first.valores["nombre"]
  end

  test "encabezados sin tildes ni mayúsculas, con sinónimos; las columnas desconocidas se ignoran" do
    lectura = leer("COD;Descripción;Precio Venta;Impuesto;Stock;Stock mínimo;Color\nA;B;1;15;2;1;rojo\n")
    assert_equal({ "codigo" => "A", "nombre" => "B", "precio" => "1", "isv" => "15", "existencia" => "2", "minimo" => "1" },
                 lectura.filas.first.valores)
    assert_equal [ "Color" ], lectura.ignoradas
  end

  test "número de fila como en Excel; las filas vacías se saltan" do
    lectura = leer("codigo;nombre;precio\nA;Uno;1\n;;\n\nB;Dos;2\n")
    assert_equal [ [ 2, "A" ], [ 5, "B" ] ], lectura.filas.map { |fila| [ fila.numero, fila.valores["codigo"] ] }
  end

  test "marca la fila con más celdas que el encabezado (un monto con coma de miles sin comillas)" do
    lectura = leer("codigo,nombre,precio\nA,Uno,1,750.50\nB,Dos,10\n")
    assert_equal [ true, false ], lectura.filas.map(&:columnas_de_mas)
  end

  test "errores del archivo completo" do
    {
      "" => /vacío/,
      "codigo;nombre\nA;B\n" => /Faltan columnas.*precio/,
      "codigo;nombre;precio;Código\nA;B;1;C\n" => /aparece dos veces/,
      "codigo;nombre;precio\n" => /no trae filas/,
      %(codigo,nombre,precio\nA,"sin cerrar,1\n) => /no es un CSV válido/
    }.each do |texto, mensaje|
      error = assert_raises(Csv::Error, texto) { leer(texto) }
      assert_match mensaje, error.message
    end
  end

  test "más de 2,000 filas se rechaza (no se corta en silencio)" do
    filas = Array.new(Csv::MAXIMO_FILAS + 1) { |indice| "C#{indice};Producto #{indice};10" }
    error = assert_raises(Csv::Error) { leer("codigo;nombre;precio\n#{filas.join("\n")}\n") }
    assert_match(/más de 2,000 filas/, error.message)
    assert_equal Csv::MAXIMO_FILAS, leer("codigo;nombre;precio\n#{filas.first(Csv::MAXIMO_FILAS).join("\n")}\n").filas.size
  end

  test "archivo subido: falta, pesa demasiado o es binario" do
    assert_raises(Csv::Error) { Csv.texto(nil) }
    assert_raises(Csv::Error) { Csv.texto("codigo,nombre,precio") }
    grande = Struct.new(:size, :read).new(Csv::MAXIMO_BYTES + 1, "")
    assert_match(/2 MB/, assert_raises(Csv::Error) { Csv.texto(grande) }.message)
    assert_match(/no trae texto/, assert_raises(Csv::Error) { Csv.decodificar("PK\u0003\u0004\u0000\u0000".b) }.message)
  end

  test "la plantilla trae los encabezados y dos llantas, con BOM para Excel, y se puede volver a leer" do
    plantilla = Csv.plantilla(bodega: "Bodega Centro")
    assert plantilla.start_with?(Csv::BOM)
    lectura = leer(plantilla)
    assert_equal Csv::COLUMNAS, lectura.filas.first.valores.keys
    assert_equal 2, lectura.filas.size
    assert_equal [ "Bodega Centro", "" ], lectura.filas.map { |fila| fila.valores["bodega"] }
    assert_equal [ "nueva", "usada" ], lectura.filas.map { |fila| fila.valores["condicion"] }
  end
end
