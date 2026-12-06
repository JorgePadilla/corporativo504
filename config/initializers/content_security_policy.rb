# Política de seguridad de contenido (CSP). Activa en todos los ambientes para que las pruebas de sistema
# la ejerzan igual que producción.
#
# - Scripts: solo los del propio dominio (importmap vendorizado) y los <script> en línea con nonce
#   (`javascript_tag nonce: true`; javascript_importmap_tags lo pone solo). Nada de onclick="..." en las vistas.
# - Estilos: del dominio, Google Fonts y en línea. ApexCharts, Flowbite y Turbo inyectan estilos en línea; por eso
#   style-src no usa nonce (con nonce el navegador ignoraría 'unsafe-inline').
# - Imágenes: del dominio y data: (ilustraciones SVG). Fuentes: del dominio y Google Fonts.
Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.base_uri    :self
    policy.form_action :self
    policy.frame_ancestors :none
    policy.object_src  :none
    policy.script_src  :self
    policy.style_src   :self, :unsafe_inline, "https://fonts.googleapis.com"
    policy.font_src    :self, :data, "https://fonts.gstatic.com"
    policy.img_src     :self, :data, :blob
    policy.connect_src :self
  end

  # Nonce estable durante la sesión del navegador: Turbo inserta los <script> de la página nueva con el nonce de la
  # página que cargó primero (la política que el navegador aplica es la de esa primera respuesta). Se guarda en la
  # cookie de sesión porque antes del login la sesión todavía no tiene id.
  config.content_security_policy_nonce_generator = ->(request) { request.session[:nonce_csp] ||= SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src]
  config.content_security_policy_nonce_auto = true
end
