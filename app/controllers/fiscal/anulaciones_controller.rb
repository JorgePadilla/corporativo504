# Anulación de una factura o nota de crédito (Art. 41): motivo obligatorio; solo admin y supervisor.
# Facturacion::Anulacion pasa el documento a la forma ANULADA de invoicehn y devuelve el stock (kardex anulacion).
class Fiscal::AnulacionesController < ApplicationController
  helper Fiscal::VistasHelper

  before_action :cargar_factura

  def new
    authorize @factura, :anular?
  end

  def create
    authorize @factura, :anular?
    Facturacion::Anulacion.new(factura: @factura, usuario: Current.usuario).anular!(motivo: params[:motivo])
    redirect_to fiscal_factura_path(@factura), notice: "#{nombre_documento} #{@factura.numero} quedó ANULADA. El stock volvió a la bodega."
  rescue Facturacion::Error => error
    flash.now[:alert] = error.message
    render :new, status: :unprocessable_entity
  end

  private
    def cargar_factura
      @factura = Factura.find(params[:id])
    end

    def nombre_documento = @factura.nota_credito? ? "La nota de crédito" : "La factura"
end
