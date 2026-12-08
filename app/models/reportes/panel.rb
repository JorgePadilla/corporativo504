# Datos del panel (docs/bosquejos/Main.dc.html) para la membresía activa. Cada bloque lo pinta la vista solo si el
# rol puede verlo: toda cifra de ventas (KPIs, gráfica de 7 días, diferencias de caja) exige ver_ventas;
# productos bajo el mínimo, ver_inventario y el módulo inventario (ExistenciaPolicy); avisos de CAI, ver_facturas; el turno propio, operar_caja_propia.
#
#   panel = Reportes::Panel.new(tiendas: Current.tiendas_permitidas, usuario: Current.usuario)
#   panel.hoy.neto.total     # ventas del día − notas de crédito
#   panel.semana             # 7 filas [fecha, neto en centavos], de hace 6 días a hoy
module Reportes
  class Panel
    DIAS_GRAFICA = 7
    LIMITE_BAJO_MINIMO = 8

    attr_reader :tiendas, :usuario, :fecha

    # tiendas_inventario: ids de las tiendas con el módulo inventario (Membresia#tiendas_con_modulo). Productos bajo el
    # mínimo solo sale de esas; nil = no filtra por módulo.
    def initialize(tiendas:, usuario:, fecha: Periodo.hoy, tiendas_inventario: nil)
      @tiendas = tiendas
      @usuario = usuario
      @fecha = fecha
      @tiendas_inventario = tiendas_inventario
    end

    def hoy = @hoy ||= Cierre.new(periodo: "dia", fecha: fecha, tiendas: tiendas)
    def mismo_dia_semana_pasada = @mismo_dia_semana_pasada ||= Cierre.new(periodo: "dia", fecha: fecha - 7, tiendas: tiendas)

    # Variación del neto de hoy contra el mismo día de la semana pasada, en % entero (nil si no hay base).
    def variacion
      base = mismo_dia_semana_pasada.neto.total
      return nil unless base.positive?

      Rational((hoy.neto.total - base) * 100, base).round
    end

    def nombre_dia_pasado = I18n.l(fecha - 7, format: "%A")

    # [[Date, neto_centavos], ...] de los últimos 7 días (hoy incluido).
    def semana
      @semana ||= begin
        fechas = (fecha - (DIAS_GRAFICA - 1))..fecha
        ventas = VentaDiaria.de_tiendas(tiendas).en_fechas(fechas).totales_por_fecha
        notas = NotaCreditoDiaria.de_tiendas(tiendas).en_fechas(fechas).totales_por_fecha
        fechas.map { |dia| [ dia, ventas.fetch(dia) { Totales.cero }.total - notas.fetch(dia) { Totales.cero }.total ] }
      end
    end

    def total_semana = semana.sum(&:last)

    def diferencias_mes = @diferencias_mes ||= DiferenciasCaja.new(rango: Periodo.mes(fecha), tiendas: tiendas)

    # Cajas activas de las tiendas permitidas con su turno abierto (o nil) y el último cierre.
    def cajas
      @cajas ||= begin
        cajas = Caja.activas.where(tienda_id: tiendas).includes(:tienda).references(:tienda)
                     .order("tiendas.establecimiento", :punto_emision).to_a
        abiertas = SesionCaja.abierta.where(caja_id: cajas.map(&:id)).includes(:usuario).index_by(&:caja_id)
        cerradas = SesionCaja.cerradas.where(caja_id: cajas.map(&:id)).group(:caja_id).maximum(:cerrada_at)
        cajas.map { |caja| { caja: caja, sesion: abiertas[caja.id], ultimo_cierre: cerradas[caja.id] } }
      end
    end

    # Turnos abiertos del usuario (el cajero ve solo el suyo).
    def mis_turnos
      @mis_turnos ||= SesionCaja.abierta.where(usuario: usuario).joins(:caja).where(cajas: { tienda_id: tiendas })
                                .includes(caja: :tienda).order(:abierta_at).to_a
    end

    # Frente caja-chica. Turnos de caja abiertos antes de hoy (hora de Honduras) que siguen abiertos: alguien olvidó
    # cerrar. La vista los pinta con operar_cajas_tienda.
    def turnos_abiertos_desde_ayer
      @turnos_abiertos_desde_ayer ||= SesionCaja.abierta.joins(:caja).where(cajas: { tienda_id: tiendas })
                                                .where(abierta_at: ...Periodo.dia(fecha).begin)
                                                .includes(:usuario, caja: :tienda).order(:abierta_at).to_a
    end

    # Frente caja-chica. Cajas chicas activas con el saldo bajo el 20 % del fondo (CajaChica::Saldos.baja?), con el
    # saldo de todas en una sola consulta. La vista las pinta con usar_caja_chica.
    def cajas_chicas_bajas
      @cajas_chicas_bajas ||= begin
        cajas = CajaChica.where(activa: true, tienda_id: tiendas).includes(:tienda).to_a
        saldos = CajaChica::Saldos.de(cajas)
        cajas.filter_map do |caja|
          { caja_chica: caja, saldo: saldos.fetch(caja.id) } if CajaChica::Saldos.baja?(caja, saldos.fetch(caja.id))
        end
      end
    end

    # Existencias de las bodegas activas de las tiendas permitidas que tienen el módulo inventario.
    def bajo_minimo
      @bajo_minimo ||= begin
        bodegas = Bodega.where(tienda_id: tiendas, activa: true)
        bodegas = bodegas.where(tienda_id: @tiendas_inventario) unless @tiendas_inventario.nil?
        Existencia.joins(:producto).where(bodega_id: bodegas.select(:id), productos: { activo: true })
                  .where("productos.stock_minimo_milesimas > 0")
                  .where("existencias.cantidad_milesimas <= productos.stock_minimo_milesimas")
                  .includes(:producto, :bodega)
                  .order(Arel.sql("existencias.cantidad_milesimas - productos.stock_minimo_milesimas"))
                  .limit(LIMITE_BAJO_MINIMO).to_a
      end
    end

    # Avisos de CAI por caja y tipo de documento: se avisa solo si ningún rango vigente de ese grupo está sano por sí
    # mismo (CaiRango#por_vencer?: < 30 días o < 500 números). Si la caja ya tiene registrado el rango siguiente, el
    # aviso del rango viejo no sale. Un aviso por grupo, con el rango que más dura.
    def cai_por_vencer
      @cai_por_vencer ||= begin
        rangos = CaiRango.vigentes(en: fecha).joins(:caja).where(cajas: { tienda_id: tiendas })
                         .includes(caja: :tienda).to_a
        series = SerieDocumento.where(caja_id: rangos.map(&:caja_id)).index_by { |s| [ s.caja_id, s.tipo_documento ] }
        avisos = rangos.group_by { |rango| [ rango.caja_id, rango.tipo_documento ] }.filter_map do |grupo, del_grupo|
          ultimo = series[grupo]&.ultimo_numero.to_i
          next if del_grupo.any? { |rango| !rango.por_vencer?(ultimo, en: fecha) }

          rango = del_grupo.max_by { |r| [ r.fecha_limite, r.disponibles(ultimo) ] }
          { cai_rango: rango, dias: rango.dias_para_vencer(en: fecha), disponibles: rango.disponibles(ultimo) }
        end
        avisos.sort_by { |aviso| [ aviso[:dias], aviso[:disponibles] ] }
      end
    end
  end
end
