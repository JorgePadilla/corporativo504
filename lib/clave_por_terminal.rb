require "io/console"

# Pide una contraseña dos veces por la terminal sin mostrarla, para que no quede en el historial ni en los logs.
# La usan las tareas que crean usuarios en producción (lib/tasks/plataforma.rake, lib/tasks/demo.rake).
module ClavePorTerminal
  class NoCoinciden < StandardError; end

  def self.pedir(entrada: $stdin, salida: $stdout)
    # Sin terminal (entrada por tubería) no se puede ocultar lo que se escribe: se lee tal cual.
    leer = -> { (entrada.tty? ? entrada.noecho(&:gets) : entrada.gets).to_s.chomp }
    salida.print "Contraseña (mínimo #{Usuario::CLAVE_MINIMA} caracteres): "
    clave = leer.call
    salida.print "\nRepítela: "
    repetida = leer.call
    salida.puts
    raise NoCoinciden, "Las contraseñas no coinciden." unless clave == repetida

    clave
  end
end
