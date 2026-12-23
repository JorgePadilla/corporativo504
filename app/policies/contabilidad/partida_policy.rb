# Partidas: las ve quien ve la contabilidad; las registra quien tiene registrar_partidas con el módulo activo. Solo un
# borrador se edita, se borra o se contabiliza; solo una contabilizada que no sea reversión se revierte.
#   authorize [:contabilidad, partida], :revertir?
module Contabilidad
  class PartidaPolicy < ApplicationPolicy
    def index? = permite?(:ver_contabilidad) && contabilidad?
    def show? = index?
    def create? = permite?(:registrar_partidas) && contabilidad_activa?
    def update? = create? && borrador?
    def destroy? = update?
    def contabilizar? = update?
    def revertir? = create? && record.is_a?(Partida) && record.revertible?

    private
      def borrador? = record.is_a?(Partida) && record.estado_borrador?
  end
end
