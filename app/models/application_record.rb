class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # Columnas boolean NOT NULL: un formulario con el campo en blanco ("") llega como nil y la base lo rechazaría con
  # NotNullViolation (500). Con esta validación el formulario vuelve con el error (422).
  def self.valida_booleano(*campos)
    validates(*campos, inclusion: { in: [ true, false ], message: "debe ser sí o no" })
  end
end
