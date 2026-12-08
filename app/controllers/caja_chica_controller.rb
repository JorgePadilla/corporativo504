# Frente caja-chica (docs/CONTRATOS.md, "Llantera, cliente 2"). Caja chica por tienda: un fondo fijo aparte del
# efectivo de ventas, con gastos (categoría y comprobante), reposiciones (de afuera o desde un turno abierto de la
# caja de ventas) y ajustes. Permisos en CajaChicaPolicy: usar_caja_chica (admin, supervisor) y
# administrar_caja_chica (admin); siempre de una tienda en Current.tiendas_permitidas.
#
# Una caja chica de otra empresa da 404 (acts_as_tenant); la de otra tienda que la membresía no ve, 403.
# El comprobante solo se sirve por aquí, después de autorizar: Active Storage no tiene rutas públicas.
class CajaChicaController < ApplicationController
  permitir_formatos :xlsx
  before_action :solo_html, except: :show
  before_action :cargar_caja_chica, except: %i[index new create]

  CAMPOS_MOVIMIENTO = %i[tipo monto categoria descripcion signo origen sesion_caja_id comprobante].freeze
  ACCION_POR_TIPO = { "gasto" => :gasto?, "reposicion" => :reponer?, "ajuste" => :ajustar? }.freeze

  def index
    authorize CajaChica
    @cajas_chicas = policy_scope(CajaChica).includes(:tienda).references(:tienda).order("tiendas.establecimiento").to_a
    @saldos = CajaChica::Saldos.de(@cajas_chicas)
    @puede_crear = policy(CajaChica).create? && tiendas_sin_caja_chica.exists?
  end

  def show
    authorize @caja_chica
    @saldo = CajaChica::Saldos.saldo(@caja_chica)
    @reporte = CajaChica::Reporte.new(caja_chica: @caja_chica, periodo: params[:periodo], fecha: fecha, tipo: params[:tipo])

    respond_to do |format|
      format.html { @movimientos = @reporte.movimientos.to_a }
      format.xlsx do
        render xlsx: "show", filename: "caja-chica-#{@caja_chica.tienda.establecimiento}-#{@reporte.periodo}-#{@reporte.fechas.first.iso8601}.xlsx"
      end
    end
  end

  def new
    authorize CajaChica, :create?
    @caja_chica = CajaChica.new
    @tiendas = tiendas_sin_caja_chica.order(:establecimiento).to_a
  end

  def create
    authorize CajaChica, :create?
    datos = params.expect(caja_chica: %i[tienda_id fondo])
    @tiendas = tiendas_sin_caja_chica.order(:establecimiento).to_a
    @fondo_texto = datos[:fondo].to_s
    tienda = @tiendas.find { |t| t.id.to_s == datos[:tienda_id].to_s }
    @caja_chica = CajaChica.new(tienda: tienda)
    return render_con_error(:new, "Escoja una tienda que todavía no tenga caja chica.") if tienda.nil?

    authorize @caja_chica, :create?
    @caja_chica.fondo_centavos = leer_fondo(@fondo_texto)
    if @caja_chica.save
      redirect_to caja_chica_path(@caja_chica), notice: "Caja chica de #{tienda.nombre} creada con un fondo de #{Dinero.lempiras(@caja_chica.fondo_centavos)}."
    else
      render_con_error(:new, @caja_chica.errors.full_messages.to_sentence)
    end
  rescue ArgumentError, ActiveModel::RangeError => error
    render_con_error(:new, error.message)
  rescue ActiveRecord::RecordNotUnique
    render_con_error(:new, "Esa tienda ya tiene caja chica.")
  end

  def edit
    authorize @caja_chica, :update?
    @fondo_texto = Reportes::Formato.decimal(@caja_chica.fondo_centavos)
  end

  def update
    authorize @caja_chica, :update?
    datos = params.expect(caja_chica: %i[fondo activa])
    @fondo_texto = datos[:fondo].to_s
    @caja_chica.assign_attributes(fondo_centavos: leer_fondo(@fondo_texto), activa: datos[:activa])
    if @caja_chica.save
      redirect_to caja_chica_path(@caja_chica), notice: "Caja chica actualizada: fondo de #{Dinero.lempiras(@caja_chica.fondo_centavos)}."
    else
      render_con_error(:edit, @caja_chica.errors.full_messages.to_sentence)
    end
  rescue ArgumentError, ActiveModel::RangeError => error
    render_con_error(:edit, error.message)
  end

  def nuevo_movimiento
    tipo = ACCION_POR_TIPO.key?(params[:tipo].to_s) ? params[:tipo].to_s : "gasto"
    authorize @caja_chica, ACCION_POR_TIPO.fetch(tipo)
    @saldo = CajaChica::Saldos.saldo(@caja_chica)
    faltante = @caja_chica.fondo_centavos - @saldo
    monto = Reportes::Formato.decimal(faltante) if tipo == "reposicion" && faltante.positive?
    @operacion = CajaChica::Operacion.new(caja_chica: @caja_chica, usuario: Current.usuario, tipo: tipo, monto: monto,
                                          origen: "externo", signo: "resta")
    @sesiones = sesiones_para_reponer
  end

  def crear_movimiento
    datos = params.expect(operacion: CAMPOS_MOVIMIENTO)
    tipo = datos[:tipo].to_s
    authorize @caja_chica, ACCION_POR_TIPO.fetch(tipo, :gasto?)

    # El formulario manda solo el turno (vacío = de afuera); origen explícito también se acepta.
    origen = datos[:origen].presence || (datos[:sesion_caja_id].present? ? "caja" : "externo")
    sesion = sesion_de_origen(datos) if tipo == "reposicion" && origen == "caja"
    @operacion = CajaChica::Operacion.new(caja_chica: @caja_chica, usuario: Current.usuario, sesion_caja: sesion,
                                          comprobante: datos[:comprobante], origen: origen,
                                          **datos.slice(:tipo, :monto, :categoria, :descripcion, :signo).to_h.symbolize_keys)
    if @operacion.guardar
      redirect_to caja_chica_path(@caja_chica), notice: aviso_registrado(@operacion.movimiento)
    else
      @saldo = CajaChica::Saldos.saldo(@caja_chica)
      @sesiones = sesiones_para_reponer
      render :nuevo_movimiento, status: :unprocessable_entity
    end
  end

  # El comprobante del gasto: solo después de autorizar (empresa, permiso y tienda).
  def comprobante
    authorize @caja_chica, :comprobante?
    movimiento = @caja_chica.movimientos.find(params[:movimiento_id])
    adjunto = movimiento.comprobante
    raise ActiveRecord::RecordNotFound unless adjunto.attached?

    tipo = adjunto.blob.content_type
    if ::Compra::Registro::FOTO_TIPOS.include?(tipo)
      send_data adjunto.download, type: tipo, disposition: :inline, filename: adjunto.filename.sanitized
    else
      send_data adjunto.download, type: "application/octet-stream", disposition: :attachment, filename: adjunto.filename.sanitized
    end
    response.headers["Cache-Control"] = "private, no-store"
  end

  private
    # Solo show exporta (.xlsx); en las demás acciones una extensión da 406 antes de hacer nada.
    def solo_html
      head :not_acceptable if params[:format].present?
    end

    def cargar_caja_chica
      @caja_chica = CajaChica.includes(:tienda).find(params[:id])
    end

    def fecha
      Date.iso8601(params[:fecha].to_s)
    rescue ArgumentError, TypeError
      Reportes::Periodo.hoy
    end

    def tiendas_sin_caja_chica = Current.tiendas_permitidas.activas.where.not(id: CajaChica.select(:tienda_id))

    def leer_fondo(texto)
      centavos = Cajas::Monto.parse(texto)
      raise ArgumentError, "Escriba el fondo de la caja chica (por ejemplo 1,000.00)." if centavos.nil?

      centavos
    end

    def render_con_error(vista, mensaje)
      @error = mensaje
      @tiendas ||= tiendas_sin_caja_chica.order(:establecimiento).to_a if vista == :new
      render vista, status: :unprocessable_entity
    end

    # Turnos abiertos de la tienda de la caja chica que el usuario puede operar (SesionCajaPolicy::Scope) y en los
    # que puede registrar salidas (registrar_movimientos_caja).
    def sesiones_para_reponer
      return SesionCaja.none unless Permisos.permite?(Current.rol, :registrar_movimientos_caja)

      policy_scope(SesionCaja).abierta.joins(:caja).where(cajas: { tienda_id: @caja_chica.tienda_id })
                              .includes(:usuario, :caja).order(:abierta_at).to_a
    end

    # El turno escogido: de otra empresa da 404 (acts_as_tenant); uno que el usuario no puede operar, 403.
    # Que esté abierto y sea de la misma tienda lo valida CajaChica::Operacion.
    def sesion_de_origen(datos)
      return nil if datos[:sesion_caja_id].blank?

      sesion = SesionCaja.includes(:usuario, caja: :tienda).find(datos[:sesion_caja_id])
      authorize MovimientoCaja.new(sesion_caja: sesion, usuario: Current.usuario), :create?
      sesion
    end

    def aviso_registrado(movimiento)
      monto = Dinero.lempiras(movimiento.monto_centavos.abs)
      case movimiento.tipo
      when "gasto" then "Gasto de #{monto} registrado."
      when "reposicion"
        movimiento.movimiento_caja_id ? "Reposición de #{monto} registrada; salió del turno de #{movimiento.movimiento_caja.sesion_caja.caja.nombre}." : "Reposición de #{monto} registrada."
      else "Ajuste de #{Dinero.lempiras(movimiento.monto_centavos)} registrado."
      end
    end
end
