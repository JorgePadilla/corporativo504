# Rangos CAI de la empresa activa: alta (CAI, tipo 01/06, rango y fecha límite), disponibles y por vencer.
# El CAI y el rango se validan con invoicehn (CaiRango::Administracion).
class Admin::CaiRangosController < ApplicationController
  helper Admin::AyudantesDeVista
  CAMPOS = %i[caja_id cai tipo_documento rango_inicial rango_final fecha_limite].freeze

  before_action :cargar_rango, only: %i[edit update estado]
  before_action :cargar_cajas, only: %i[new create edit update]

  def index
    authorize CaiRango
    @rangos = policy_scope(CaiRango).includes(caja: :tienda)
                                    .order("tiendas.establecimiento", "cajas.punto_emision", :tipo_documento, :rango_inicial)
                                    .references(:caja, :tienda).to_a
    CaiRango.marcar_con_documentos(@rangos) # la vista pregunta policy(rango).update? por fila
    ultimos = SerieDocumento.where(caja_id: @rangos.map(&:caja_id)).pluck(:caja_id, :tipo_documento, :ultimo_numero)
                            .to_h { |caja_id, tipo, ultimo| [ [ caja_id, tipo ], ultimo ] }
    @ultimos = @rangos.index_with { |rango| ultimos.fetch([ rango.caja_id, rango.tipo_documento ], 0) }
  end

  def new
    caja = @cajas.find { |c| c.id == params[:caja_id].to_s.to_i } || @cajas.first
    @rango = authorize CaiRango.new(caja: caja, tipo_documento: "factura", rango_inicial: 1)
  end

  def create
    @rango = authorize CaiRango.new(atributos)

    if @rango.registrar_con_serie
      redirect_to admin_cai_rangos_path, notice: "Rango CAI de #{@rango.caja.nombre} registrado."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit; end

  def update
    @rango.assign_attributes(atributos)
    if @rango.registrar_con_serie
      redirect_to admin_cai_rangos_path, notice: "Rango CAI actualizado."
    else
      render :edit, status: :unprocessable_content
    end
  end

  # Dar de baja o reactivar el rango (una baja con números sin usar va al aviso del Art. 42).
  # El formulario manda el estado deseado (activo=1 reactiva; sin él o con 0, da de baja): repetir la petición
  # (página vieja, otra pestaña, reintento) no deshace la anterior.
  def estado
    activo = params[:activo] == "1"
    if @rango.activo == activo
      aviso = activo ? "El rango CAI ya estaba activo." : "El rango CAI ya estaba dado de baja."
    else
      @rango.update!(activo: activo)
      aviso = activo ? "Rango CAI reactivado." : "Rango CAI dado de baja."
    end
    redirect_to admin_cai_rangos_path, notice: aviso
  end

  private
    def cargar_rango
      authorize CaiRango, :index? # sin permiso: 403 antes de buscar (no 404)
      @rango = policy_scope(CaiRango).find(params[:id])
      authorize @rango, :"#{action_name == "estado" ? "estado" : "update"}?"
    end

    def cargar_cajas
      # Activas; al editar, también la caja actual aunque esté inactiva.
      cajas = policy_scope(Caja)
      @cajas = cajas.activas.or(cajas.where(id: @rango&.caja_id)).includes(:tienda)
                    .order("tiendas.establecimiento", :punto_emision).references(:tienda).to_a
    end

    # La caja solo de las permitidas: un id ajeno falla con 404.
    def atributos
      datos = params.expect(cai_rango: CAMPOS)
      if datos.key?(:caja_id)
        datos[:caja_id] = @cajas.find { |c| c.id == datos[:caja_id].to_i }&.id || raise(ActiveRecord::RecordNotFound)
      end
      datos[:tipo_documento] = nil if datos.key?(:tipo_documento) && CaiRango::TIPOS_ADMINISTRADOS.exclude?(datos[:tipo_documento])
      datos
    end
end
