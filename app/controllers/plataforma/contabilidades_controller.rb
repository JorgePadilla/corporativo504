# Consola plataforma: el módulo de contabilidad de una empresa (docs/DECISIONES.md, 23 de diciembre de 2026).
# Pestaña "Contabilidad": activar con la fecha de inicio (primer día de un mes, no futuro), pausar y reanudar.
# - La fecha de inicio no cambia una vez puesta (los libros empiezan ahí; ver Empresa::Contabilidad).
# - Pausar deja los libros en solo lectura; nunca se borra nada (Código Tributario: conservar los registros).
# Cada acción queda en la bitácora (BitacoraPlataforma). Activar instala el catálogo (Contabilidad::Activacion).
class Plataforma::ContabilidadesController < Plataforma::BaseController
  around_action :con_tenant_de_la_empresa

  def show
    authorize [ :plataforma, :contabilidad ], :show?
    cargar_bitacora
    @mes = Reportes::Periodo.hoy.beginning_of_month.strftime("%Y-%m")
  end

  def create
    authorize [ :plataforma, :contabilidad ], :create?
    if @empresa.contabilidad_visible?
      return redirect_to plataforma_empresa_contabilidad_path(@empresa),
                         alert: "La contabilidad ya está activa desde el #{Reportes::Formato.fecha(@empresa.contabilidad_desde)}: la fecha de inicio no cambia."
    end

    @mes = params.dig(:contabilidad, :desde).to_s
    desde = fecha_de_inicio(@mes)
    if desde.nil?
      cargar_bitacora
      flash.now[:alert] = "Escoja el mes de inicio (no puede ser un mes futuro)."
      return render :show, status: :unprocessable_content
    end

    Empresa.transaction do
      @empresa.update!(contabilidad_desde: desde, contabilidad_pausada_at: nil)
      Contabilidad::Activacion.new(@empresa).ejecutar! # catálogo, cuentas de enlace, categorías y meses
      bitacora!("contabilidad_activada", desde: desde.iso8601)
    end
    redirect_to plataforma_empresa_contabilidad_path(@empresa),
                notice: "Contabilidad activada desde el #{Reportes::Formato.fecha(desde)}."
  end

  def pausar
    authorize [ :plataforma, :contabilidad ], :pausar?
    return sin_cambio("La contabilidad no está activa.") unless @empresa.contabilidad_activa?

    Empresa.transaction do
      @empresa.update!(contabilidad_pausada_at: Time.current)
      bitacora!("contabilidad_pausada")
    end
    redirect_to plataforma_empresa_contabilidad_path(@empresa), notice: "Contabilidad pausada: los libros quedan en solo lectura."
  end

  def reanudar
    authorize [ :plataforma, :contabilidad ], :reanudar?
    return sin_cambio("La contabilidad no está pausada.") unless @empresa.contabilidad_pausada?

    Empresa.transaction do
      @empresa.update!(contabilidad_pausada_at: nil)
      Contabilidad::Activacion.new(@empresa).ejecutar! # los meses que pasaron en pausa
      bitacora!("contabilidad_reanudada")
    end
    redirect_to plataforma_empresa_contabilidad_path(@empresa), notice: "Contabilidad reanudada."
  end

  private
    # "2026-12" => 1 de diciembre de 2026. nil si no es un mes válido o es futuro.
    def fecha_de_inicio(texto)
      return unless texto.match?(/\A\d{4}-\d{2}\z/)

      fecha = Date.strptime(texto, "%Y-%m")
      fecha if fecha <= Reportes::Periodo.hoy.beginning_of_month && fecha.year >= 2000
    rescue Date::Error
      nil
    end

    def bitacora!(accion, **detalle)
      BitacoraPlataforma.registrar!(usuario: Current.usuario, empresa: @empresa, accion: accion, detalle: detalle,
                                    ip_address: request.remote_ip)
    end

    def cargar_bitacora
      @bitacora = @empresa.bitacora_plataforma.recientes.includes(:usuario).limit(10).to_a
    end

    def sin_cambio(mensaje) = redirect_to(plataforma_empresa_contabilidad_path(@empresa), alert: mensaje)
end
