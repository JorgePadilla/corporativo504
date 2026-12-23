# Facturas y notas de crédito: índice con filtros, detalle y la factura de 80 mm.
# admin y supervisor ven todas las de sus tiendas (ver_facturas); el cajero solo las de sus propias sesiones de
# caja (reimprimir_facturas_propias). FacturaPolicy decide; el Scope filtra el índice.
class Fiscal::FacturasController < ApplicationController
  helper Fiscal::VistasHelper

  LIMITE = 200

  before_action :cargar_factura, only: %i[show imprimir]

  def index
    authorize Factura
    @filtros = Fiscal::FiltroFacturas.new(params, tiendas: Current.tiendas_permitidas)
    facturas = @filtros.aplicar(policy_scope(Factura))
    @total_encontradas = facturas.count
    @facturas = facturas.includes(:tienda, sesion_caja: :caja).order(created_at: :desc, id: :desc).limit(LIMITE)
    @resumen = resumen(facturas) if Permisos.permite?(Current.rol, :ver_ventas) # cifras de ventas: admin y supervisor
  end

  def show
    authorize @factura
    @items = @factura.items.order(:id)
    @pagos = @factura.pagos.order(:id)
    @notas = @factura.notas.order(:id)
    @autorizacion_descuento = AutorizacionDescuento.includes(:autorizado_por).find_by(factura: @factura)
    @recibo_origen = Recibo.find_by(factura_id: @factura.id) if @factura.factura?
  end

  # Factura (01) o nota de crédito (06) en 80 mm, negro sobre blanco, con el documento tal como se emitió.
  # Ruta congelada entre frentes: fiscal_imprimir_factura_path(factura). Abre el diálogo de impresión
  # (window.print) salvo con ?imprimir=0.
  def imprimir
    authorize @factura
    @documento = @factura.documento_fiscal
    @errores = begin
      @documento.validate!(on: @documento.issue_date)
      []
    rescue Invoicehn::ComplianceError => error
      error.violations.map(&:to_s)
    end
    @autoimprimir = @errores.empty? && params[:imprimir] != "0"
    @volver = volver_de_impresion
    render layout: "print"
  end

  private
    def resumen(facturas)
      emitidas = facturas.emitida.group(:tipo_documento).pluck(:tipo_documento, Arel.sql("COUNT(*)"), Arel.sql("SUM(total_centavos)"))
                         .to_h { |tipo, cuenta, total| [ tipo, [ cuenta, total.to_i ] ] }
      { num_facturas: emitidas.dig("factura", 0).to_i, facturas: emitidas.dig("factura", 1).to_i,
        num_notas: emitidas.dig("nota_credito", 0).to_i, notas: emitidas.dig("nota_credito", 1).to_i, anuladas: facturas.anulada.count }
    end

    def cargar_factura
      @factura = Factura.find(params[:id])
    end

    # A dónde regresa el botón "Volver" de la factura impresa: la pantalla de venta (pos) para el cajero que
    # acaba de cobrar, el detalle para quien puede verlo.
    def volver_de_impresion
      caja = @factura.sesion_caja.caja
      if params[:desde] == "pos" && respond_to?(:pos_venta_path, true)
        pos_venta_path(caja)
      else
        fiscal_factura_path(@factura)
      end
    end
end
