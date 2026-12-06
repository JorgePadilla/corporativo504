# Frente dueño: admin (docs/CONTRATOS.md). Lo que ese frente agrega a CaiRango (alta de rangos CAI y su estado),
# para no editar app/models/cai_rango.rb.
#
# Las validaciones con on: :administracion corren al guardar desde la pantalla de administración
# (registrar_con_serie / save(context: :administracion)). El CAI y el rango se validan con invoicehn
# (Invoicehn::Authorization): la app no adivina el formato del CAI.
module CaiRango::Administracion
  extend ActiveSupport::Concern

  # Tipos que se dan de alta desde la administración: Factura (01) y Nota de crédito (06).
  TIPOS_ADMINISTRADOS = %w[factura nota_credito].freeze
  ESTADOS = %i[vigente por_vencer agotado vencido inactivo].freeze

  included do
    normalizes :cai, with: ->(cai) { cai.to_s.strip }

    validates :tipo_documento, inclusion: { in: TIPOS_ADMINISTRADOS }, on: :administracion
    # Al registrar y al cambiar la fecha; corregir otro dato de un rango ya vencido no exige tocarla.
    validate :fecha_limite_no_vencida, on: :administracion, if: -> { new_record? || will_save_change_to_fecha_limite? }
    validate :caja_de_la_empresa, on: :administracion
    validate :autorizacion_valida, on: :administracion
    validate :sin_traslape, on: :administracion
  end

  # Guarda el rango y asegura su serie (caja + tipo) en la misma transacción, como los seeds.
  # La serie la lee y avanza fiscal (SerieDocumento::Numeracion); aquí solo se crea si falta.
  # Con el primer CAI de la caja y tipo, la serie arranca en rango_inicial - 1: un CAI 501..1000 (porque 1..500 se
  # usaron en otro sistema) emite primero el 501. Corregir ese rango antes de vender vuelve a alinear la serie.
  # Una serie con documentos de ese tipo no se mueve nunca.
  def registrar_con_serie
    guardado = self.class.transaction do
      raise ActiveRecord::Rollback unless save(context: :administracion)

      serie = SerieDocumento.find_or_create_by!(caja_id: caja_id, tipo_documento: tipo_documento)
      alinear_serie_al_primer_rango!(serie)
      true
    end
    guardado == true
  end

  # ¿Ya se emitió algún documento con este rango? (entonces sus datos ya no se corrigen). Una lista puede fijarlo
  # de antemano para todos sus rangos con CaiRango.marcar_con_documentos(rangos): una consulta, no una por fila.
  def con_documentos?
    @con_documentos = facturas.exists? if @con_documentos.nil?
    @con_documentos
  end

  attr_writer :con_documentos

  class_methods do
    # Fija con_documentos? en cada rango de la lista con una sola consulta a facturas.
    def marcar_con_documentos(rangos)
      usados = Factura.where(cai_rango_id: rangos.map(&:id)).distinct.pluck(:cai_rango_id).to_set
      rangos.each { |rango| rango.con_documentos = usados.include?(rango.id) }
    end
  end

  # Último número emitido en la serie de su caja y tipo (0 si la serie aún no existe).
  def ultimo_numero_serie
    SerieDocumento.where(caja_id: caja_id, tipo_documento: tipo_documento).pick(:ultimo_numero) || 0
  end

  # :vigente | :por_vencer | :agotado | :vencido | :inactivo
  def estado_administracion(ultimo_numero = ultimo_numero_serie, en: Date.current)
    return :inactivo unless activo?
    return :vencido if vencido?(en: en)
    return :agotado if disponibles(ultimo_numero).zero?
    return :por_vencer if por_vencer?(ultimo_numero, en: en)

    :vigente
  end

  # La autorización tal como la entiende invoicehn (CAI, rango con su identificador y fecha límite).
  def autorizacion_invoicehn
    Invoicehn::Authorization.new(cai: cai, range_start: correlativo(rango_inicial), range_end: correlativo(rango_final),
                                 limit_date: fecha_limite)
  end

  private
    # Mientras este sea el único rango de la caja y tipo y no haya ningún documento de ese tipo en la caja, la serie
    # queda en rango_inicial - 1 (puede ser 0): al registrar el primer CAI y también al corregirlo antes de vender
    # (501..1000 → 1..1000 vuelve la serie a 0; → 601..1000 la deja en 600). Con documentos ya no se mueve.
    def alinear_serie_al_primer_rango!(serie)
      return if serie.ultimo_numero == rango_inicial - 1
      return if self.class.where(caja_id: caja_id, tipo_documento: tipo_documento).where.not(id: id).exists?

      # UPDATE condicionado al valor leído y a que no haya documentos: si una emisión avanzó la serie o guardó un
      # documento mientras tanto, no se toca.
      documentos = Factura.where(sesion_caja_id: SesionCaja.where(caja_id: caja_id).select(:id), tipo_documento: tipo_documento)
      SerieDocumento.where(id: serie.id, ultimo_numero: serie.ultimo_numero).where.not(documentos.arel.exists)
                    .update_all([ "ultimo_numero = ?, updated_at = ?", rango_inicial - 1, Time.current ])
    end

    def correlativo(numero)
      Invoicehn::Correlative.new(establishment: caja.tienda.establecimiento, emission_point: caja.punto_emision,
                                 document_type: self.class.tipo_documentos.fetch(tipo_documento), sequence: numero)
    end

    def fecha_limite_no_vencida
      errors.add(:fecha_limite, "ya pasó: el SAR no permite emitir con un CAI vencido") if fecha_limite && fecha_limite < Date.current
    end

    def caja_de_la_empresa
      errors.add(:caja, :invalid) if caja && caja.empresa_id != empresa_id
    end

    def autorizacion_valida
      return if caja.nil? || caja.empresa_id != empresa_id || caja.tienda.nil? || cai.blank? || fecha_limite.nil? || tipo_documento.nil?
      return unless rango_inicial.is_a?(Integer) && rango_final.is_a?(Integer) && rango_inicial.positive?

      autorizacion_invoicehn
    rescue Invoicehn::ValidationError => e
      errors.add(:base, "El SAR no aceptaría este rango: #{e.message}")
    end

    # Dos rangos de la misma caja y tipo no pueden cubrir el mismo número.
    def sin_traslape
      return unless caja_id && tipo_documento && rango_inicial.is_a?(Integer) && rango_final.is_a?(Integer)

      otros = self.class.where(caja_id: caja_id, tipo_documento: tipo_documento)
                  .where(rango_inicial: ..rango_final).where(rango_final: rango_inicial..)
      otros = otros.where.not(id: id) if persisted?
      errors.add(:rango_inicial, "se traslapa con otro rango CAI de la misma caja y tipo") if otros.exists?
    end
end
