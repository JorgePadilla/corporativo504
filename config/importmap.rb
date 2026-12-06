# Pin npm packages by running ./bin/importmap

pin "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"
pin "apexcharts" # @8.10.0
pin "apexcharts/core", to: "apexcharts--core.js" # @8.10.0
# Flowbite: bundle de Turbo (UMD, se inicializa solo en turbo:load). Solo markup + JS;
# el plugin de Tailwind de Flowbite necesita Node y no se usa.
pin "flowbite", to: "flowbite.turbo.min.js" # @5.0.0
