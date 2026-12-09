# Correo con Resend (docs/DECISIONES.md, 9 de diciembre de 2026): invitaciones con estado "Pendiente" y avisos de
# suscripción sin repetir. Solo agrega columnas que aceptan NULL: compatible con la versión anterior.
class CorreoInvitacionesAvisos < ActiveRecord::Migration[8.1]
  def up
    add_column :usuarios, :clave_creada_at, :datetime # NULL = invitación pendiente (nunca creó su contraseña)
    add_column :usuarios, :invitado_at, :datetime     # última invitación enviada: límite de reenvío
    add_column :suscripciones, :ultimo_aviso, :string # clave del último aviso enviado, p. ej. "2026-12-31:7"

    # Ya crearon su contraseña: los usuarios plataforma (crear_usuario la pide) y quien ya entró alguna vez.
    execute <<~SQL.squish
      UPDATE usuarios SET clave_creada_at = created_at
      WHERE plataforma = 1 OR ultimo_acceso_at IS NOT NULL
         OR EXISTS (SELECT 1 FROM sesiones_usuario s WHERE s.usuario_id = usuarios.id)
    SQL
  end

  def down
    remove_column :suscripciones, :ultimo_aviso
    remove_column :usuarios, :invitado_at
    remove_column :usuarios, :clave_creada_at
  end
end
