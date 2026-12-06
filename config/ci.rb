# Run using bin/ci (o bin/qa, que es lo mismo; bin/qa --final agrega QA_FINAL=1).
# .github/workflows/ci.yml corre bin/qa --final con QA_SIN_RENDIMIENTO=1: CI y local hacen exactamente estos pasos
# (en CI se saltan solo las pruebas de rendimiento).

CI.run do
  step "Setup", "bin/setup --skip-server"

  step "Style: Ruby", "bin/rubocop"

  step "Security: Gem audit", "bin/bundler-audit"
  step "Security: Importmap vulnerability audit", "bin/importmap audit"
  step "Security: Brakeman code analysis", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
  step "Zeitwerk", "bin/rails zeitwerk:check"
  step "Tests: Rails", "bin/rails test"
  step "Tests: System", "bin/rails test:system"
  step "Tests: Seeds", "env RAILS_ENV=test bin/rails db:seed:replant"
  step "QA: Criterios de aprobación", "bin/rails qa:criterios"
  step "QA: Salidas del tenant", "bin/rails qa:tenant"
end
