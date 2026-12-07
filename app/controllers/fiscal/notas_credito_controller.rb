# Devoluciones con Nota de Crédito (06): escoger la factura con RTN, las líneas y cantidades a devolver, el motivo,
# la caja abierta donde se emite y cómo se paga lo devuelto. Solo admin y supervisor (emitir_notas_credito).
# A consumidor final sin RTN se bloquea con aviso (docs/DECISIONES.md).
class Fiscal::NotasCreditoController < ApplicationController
  helper Fiscal::VistasHelper

  LIMITE = 50

  before_action :cargar_factura, only: %i[new create]

  # Escoger la factura: las facturas con RTN emitidas (las más recientes) o la búsqueda por número, cliente o RTN.
  def index
    authorize Factura, :notas_credito?
    @q = params[:q].to_s.strip.first(40).presence
    facturas = policy_scope(Factura).factura.emitida
    facturas = @q ? buscar(facturas) : facturas.where.not(cliente_rtn: nil)
    @facturas = facturas.includes(:tienda).order(created_at: :desc, id: :desc).limit(LIMITE)
  end

  def new
    authorize @factura, :nota_credito?
    preparar
  end

  def create
    authorize @factura, :nota_credito?
    preparar
    sesion = @sesiones.find { |s| s.id.to_s == params[:sesion_caja_id].to_s }
    nota = Facturacion::NotaCredito.new(factura: @factura, sesion_caja: sesion, usuario: Current.usuario)
                                   .emitir!(cantidades: cantidades, motivo: params[:motivo], forma_pago: params[:forma_pago])
    redirect_to fiscal_factura_path(nota),
                notice: "Nota de crédito #{nota.numero} emitida por #{helpers.lempiras(nota.total_centavos)}. Imprímala para que el cliente la firme."
  rescue Facturacion::NotaCredito::Repetida => error
    # Doble envío del formulario: se lleva a la nota ya emitida, sin emitir otra.
    redirect_to fiscal_factura_path(error.nota), alert: error.message
  rescue Facturacion::Error => error
    flash.now[:alert] = error.message
    render :new, status: :unprocessable_entity
  end

  private
    def cargar_factura
      @factura = Factura.find(params[:id])
    end

    # Lo escrito en cada línea, para volver a mostrar el formulario (solo si llegó como cantidades[clave]).
    def cantidad_escrita(clave)
      enviadas = params[:cantidades]
      enviadas[clave] if enviadas.is_a?(ActionController::Parameters) && enviadas[clave].is_a?(String)
    end
    helper_method :cantidad_escrita

    def preparar
      @nota_credito = Facturacion::NotaCredito.new(factura: @factura, usuario: Current.usuario)
      @bloqueo = @nota_credito.bloqueo
      @sesiones = SesionCaja.abierta.joins(:caja).where(cajas: { tienda_id: Current.tiendas_permitidas.select(:id) })
                            .includes(:usuario, caja: :tienda).order("cajas.tienda_id", "cajas.punto_emision").to_a
      @sesion_sugerida = params[:sesion_caja_id].to_s.presence&.to_i ||
                         @sesiones.find { |s| s.caja_id == @factura.sesion_caja.caja_id }&.id || @sesiones.first&.id
    end

    # cantidades[clave] = "1.5" → { clave => 1500 } (milésimas). Vacío = no se devuelve esa línea.
    # Cualquier otra forma (p. ej. cantidades=abc) no viene de esta pantalla: aviso con el formulario, no un 500.
    def cantidades
      claves = @nota_credito.lineas.map(&:clave)
      enviadas = params.fetch(:cantidades, {})
      unless enviadas.is_a?(ActionController::Parameters)
        raise Facturacion::Error, "Indique qué se devuelve: al menos una cantidad mayor que cero."
      end

      enviadas.permit(*claves).to_h.filter_map do |clave, texto|
        milesimas = begin
          Cantidad.parse(texto.to_s.strip)
        rescue ArgumentError => error
          raise Facturacion::Error, "Cantidad a devolver: #{error.message}"
        end
        [ clave, milesimas ] if milesimas
      end.to_h
    end

    def buscar(facturas)
      texto = "%#{ActiveRecord::Base.sanitize_sql_like(@q)}%"
      condicion = facturas.where("facturas.numero LIKE ?", texto).or(facturas.where("facturas.cliente_nombre LIKE ?", texto))
      digitos = @q.gsub(/\D/, "")
      condicion = condicion.or(facturas.where("facturas.cliente_rtn LIKE ?", "%#{digitos}%")) if digitos.length >= 4
      condicion
    end
end
