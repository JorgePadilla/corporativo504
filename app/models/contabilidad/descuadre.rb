# La partida no cuadra (debe <> haber, o el total es cero). Nunca se agrega una línea de ajuste para cuadrarla.
module Contabilidad
  class Descuadre < Error
    attr_reader :debe, :haber

    def initialize(debe:, haber:)
      @debe = debe
      @haber = haber
      super("La partida no cuadra: debe #{Dinero.lempiras(debe)}, haber #{Dinero.lempiras(haber)}.")
    end
  end
end
