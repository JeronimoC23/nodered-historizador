# Imagen base de Node-RED (coincide con la version local 4.1.x)
FROM nodered/node-red:4.1

# Nodos extra que usa el flow (ver nodo global-config del flows.json):
#  - node-red-contrib-influxdb    : escribir/leer en InfluxDB 2.x (Flux)
#  - node-red-node-email          : envio de alertas por correo (pestaña ALERTAS, alternativa pausada)
#  - node-red-contrib-telegrambot : envio de reportes/alertas al celular por Telegram (pestaña ALERTAS)
RUN npm install --no-audit --no-fund --no-update-notifier \
    node-red-contrib-influxdb@0.7.0 \
    node-red-node-email@5.2.3 \
    node-red-contrib-telegrambot@17.4.16
