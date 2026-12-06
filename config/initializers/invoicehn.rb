# Fecha fiscal en hora de Honduras. invoicehn usa Invoicehn.today para la fecha de emisión, la vigencia del CAI
# (fecha límite) y la anulación; por omisión sería Date.today, que lee la zona del proceso (TZ del servidor, UTC
# en el contenedor): de 6:00 p. m. a medianoche de Honduras ya sería "mañana". Date.current usa
# config.time_zone ("America/Tegucigalpa").
Invoicehn.configure { |c| c.today = -> { Date.current } }
