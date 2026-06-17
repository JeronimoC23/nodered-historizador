# Pulso i4.0 — Stack de monitoreo industrial 100% local

Stack de historización y monitoreo de procesos industriales que corre entero en
contenedores: **Node-RED** adquiere y simula datos de planta, **InfluxDB** los
historiza como series temporales y **Grafana** los visualiza. Las alertas y reportes
llegan al celular por **Telegram**. No depende de InfluxDB Cloud ni Grafana Cloud:
se levanta con un solo comando y migra a la nube cambiando un único nodo.

## Arquitectura

```
Node-RED (:1881)  ──escribe──>  InfluxDB v2 local (:8086)  ──lee──>  Grafana local (:3000)
   HORNO / COMPRESOR / CINTA     bucket "industrial", org "pulso"     dashboards provisionados
```

| Servicio    | Qué es                          | URL / Puerto              | Login                       |
|-------------|---------------------------------|---------------------------|-----------------------------|
| `node-red`  | Editor + runtime de flujos      | http://localhost:1881     | —                           |
| `influxdb`  | Base de series temporales       | http://localhost:8086     | admin / pulso-dev-password  |
| `grafana`   | Tableros de control             | http://localhost:3000     | admin / admin               |

> Las credenciales del compose son valores de **desarrollo local**. Cambialas antes de
> exponer el stack fuera de tu máquina.

## Cómo levantarlo

```bash
docker compose up -d --build
```

La primera vez tarda (construye la imagen de Node-RED e instala los nodos, y baja
InfluxDB y Grafana). Para ver logs:

```bash
docker compose logs -f node-red
```

Frenar todo (se conservan los datos en los volúmenes):

```bash
docker compose down
```

Frenar **y borrar todos los datos** (Influx + Grafana):

```bash
docker compose down -v
```

## Qué hace el flow

`node-red/data/flows.json` tiene 3 máquinas activas, cada una con un `inject` que
dispara, una `function` que simula 5 variables y un nodo `influxdb out`:

| Pestaña Node-RED | measurement        | Variables simuladas                                   |
|------------------|--------------------|-------------------------------------------------------|
| HORNO            | `motor_horno`      | temperatura, presion, oxigeno, gas, eficiencia, encendido |
| COMPRESOR        | `motor_compresor`  | temperatura, presion, caudal, corriente, **vibracion**, encendido |
| CINTA            | `motor_cinta`      | velocidad, corriente, temperatura, peso_carga, **unidades_transportadas**, encendido, estado |
| ALERTAS          | `alertas`          | enruta alertas a InfluxDB y **notifica al celular por Telegram** (reporte + alertas) |

Cada equipo simula sus 5 variables medibles. La medición automática corre cada
**180 s (3 min)**.

El **token de InfluxDB** ya está pre-cargado en `node-red/data/flows_cred.json`
(coincide con el `DOCKER_INFLUXDB_INIT_ADMIN_TOKEN` del compose), así no hay que
pegarlo a mano. Esto funciona porque `settings.js` usa `credentialSecret: false`
(credenciales en texto plano — sólo para entorno local).

## Dónde ver cada cosa

- **Editor de flujos:** http://localhost:1881
- **Dashboards:** http://localhost:3000 → *"Monitoreo - 3 Maquinas"* (variables en tiempo real),
  *"Indicadores (Hora/Turno/Dia/Semana)"* (indicadores con selector de ventana) y
  *"Análisis (Tendencia/Correlación/Anomalías)"* (metodología de análisis, ver más abajo).
- **Datos crudos:** http://localhost:8086 → Data Explorer → bucket `industrial`

## Indicadores (dashboard "Indicadores")

Selector **Ventana** arriba del dashboard: Hora (1h) / Turno (8h) / Día (1d) / Semana (7d).
Al menos 2 indicadores por equipo, medibles por hora/turno/día/semana:

| Equipo    | Indicadores |
|-----------|-------------|
| CINTA     | Disponibilidad (%) · Unidades transportadas (suma) · Índice A×P (proxy OEE) |
| HORNO     | Disponibilidad (%) · Eficiencia media (%) |
| COMPRESOR | Disponibilidad (%) · Caudal medio · Vibración media |

*Disponibilidad* = % de tiempo con `encendido = true` en la ventana.
*Índice A×P* = Disponibilidad × (velocidad/1500). Falta el factor Calidad (Q) para un
OEE completo; se puede sumar cuando se modele rechazo/scrap.

## Metodología de análisis (dashboard "Análisis")

Tres técnicas de análisis, una por fila del dashboard:

| Metodología | Qué hace | Paneles |
|-------------|----------|---------|
| **Detección de anomalías** | Banda estadística `μ ± 2σ`: marca lecturas anormales más allá del umbral fijo | HORNO temp · COMPRESOR temp · CINTA velocidad |
| **Análisis de tendencia** | Media móvil (n=3) sobre indicadores para ver degradación/mejora | HORNO eficiencia · CINTA disponibilidad |
| **Correlación** | Coeficiente de Pearson `r` + tabla de pares ordenable | CINTA peso↔unidades (r≈0.85, real) · HORNO temp↔eficiencia (r≈0) |

> Los datos se simulan con `Math.random()` independiente, así que **no hay correlación**
> salvo `unidades_transportadas` de la CINTA, que sí deriva de `peso_carga × velocidad`.
> El contraste CINTA (r alto) vs HORNO (r≈0) demuestra que el método detecta correlación
> real y descarta la inexistente. Detalle completo en
> **[`docs/metodologia-analisis.md`](docs/metodologia-analisis.md)**.

## Notificaciones por Telegram (reporte + alertas al celular)

El reporte/alerta se resuelve con **Telegram** (gratis, llega al celular al instante, sin
SMTP ni app password). Todo vive en la pestaña **ALERTAS** y usa el paquete
`node-red-contrib-telegrambot` (ya incluido en `node-red/Dockerfile`).

### Qué incluye

| Elemento | Qué hace |
|----------|----------|
| **Informe diario** | `inject` con cron `00 08 * * *` → arma un resumen de promedios de las últimas 24 h de los 3 equipos y lo envía. |
| **Alerta por umbral** | La función *Evaluador de Alertas* revisa cada medición y, si supera el límite (HORNO >184 °C, COMPRESOR >85 °C, CINTA >1480 RPM / >75 °C / >14 A), manda una alerta automática. |
| **DEMO: Forzar dato fuera de umbral** | Botón `inject` que inyecta un dato de 200 °C → dispara la alerta de forma garantizada en vivo. |
| **DEMO: Enviar informe AHORA** | Botón `inject` que envía el informe al instante (sin esperar las 08:00). |

### Configuración (una sola vez)

1. **Crear el bot:** en Telegram, hablale a **@BotFather** → `/newbot` → copiá el **token**.
2. **Pegar el token:** en `node-red/data/flows_cred.json`, reemplazá
   `REEMPLAZA_CON_TU_TOKEN_DE_BOTFATHER` por el token del bot
   *(o desde la UI: doble clic en el nodo `telegram sender` → editar el bot → campo Token).*
3. **Obtener tu chat id:** hablale a **@userinfobot** (te devuelve tu id), o abrí
   `https://api.telegram.org/bot<TOKEN>/getUpdates` después de escribirle a tu bot.
4. **Pegar el chat id:** en Node-RED, propiedades de la pestaña **ALERTAS** →
   variable de entorno `TELEGRAM_CHAT_ID` → reemplazá `REEMPLAZA_CON_TU_CHAT_ID` por tu id.
   *(O en `node-red/data/flows.json`, en el `env` del tab `ALERTAS`.)*
5. **Importante:** escribile algo a tu bot al menos una vez (un `/start`), si no Telegram
   no permite que el bot te escriba primero.

### Aplicar los cambios

Como se agregó un nodo nuevo, hay que reconstruir la imagen de Node-RED:

```bash
docker compose up -d --build node-red
```

### Probar (demo)

1. Abrí http://localhost:1881 → pestaña **ALERTAS**.
2. Clic en el botón **DEMO: Enviar informe AHORA** → te llega el 📊 informe al celular.
3. Clic en el botón **DEMO: Forzar dato fuera de umbral** → te llega la 🚨 alerta.
4. El panel de *debug* (derecha) muestra lo que se envía y la respuesta de Telegram.

> Nota: con la simulación normal, HORNO supera 184 °C bastante seguido, así que las
> alertas también se disparan solas cada pocos ciclos. Si molesta para la demo, podés
> desactivar temporalmente el cable entre `link in 2` y *Evaluador de Alertas*.

## Migrar a la nube (más adelante)

En Node-RED, nodo de configuración InfluxDB `InfluxDB_Local_v2`: cambiar la URL
`http://influxdb:8086` por la de InfluxDB Cloud y pegar el token cloud. El resto del
flow queda igual.

## Licencia

[MIT](LICENSE).
