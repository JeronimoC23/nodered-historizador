# Pulso i4.0
### *El latido de tu planta, en datos.*

Documento descriptivo del producto: historización y monitoreo de procesos industriales con
Node-RED, InfluxDB, Grafana y notificaciones por Telegram.

---

## 1. ¿Qué es Pulso i4.0?

**Pulso i4.0** es un **servicio de historización y monitoreo de procesos industriales**: toma las variables
que producen los equipos de una planta, las registra de forma continua en una base de datos de series
temporales y las transforma en tableros, indicadores y alertas que ayudan a operar y mantener mejor.

La idea de fondo es avanzar hacia **"la única fuente de la verdad"** de la
planta. Hoy, en muchas operaciones, los datos están dispersos (planillas, PLCs aislados, memoria de los
operadores) y por eso las decisiones se toman tarde o a ciegas. Pulso i4.0 centraliza esa información en un
único lugar consultable y la pone a trabajar.

**Problema que resuelve.** Sin historización no se pueden responder preguntas básicas de producción: *¿cuál
es el desempeño actual frente a los objetivos? ¿se están usando los activos de forma efectiva? ¿qué capacidad
está inactiva? ¿cuánto se pierde por ineficiencias?* Estas preguntas sólo se
contestan si los datos están **disponibles, ordenados y analizables**.

**Propuesta de valor.**

- **Historización automática** de variables, sin intervención manual.
- **Visibilidad en tiempo real** mediante tableros de control.
- **Indicadores** medibles por hora, turno, día y semana.
- **Alertas y reportes** que llegan al celular del responsable.
- **Análisis de los datos** (anomalías, tendencia, correlación) para encontrar causas, no sólo síntomas.

**Alcance del PMV (Producto Mínimo Viable).** Esta entrega es un PMV funcional y autocontenido que demuestra
el ciclo completo *captura → historización → visualización → análisis → alerta* sobre **3 equipos** (horno,
compresor y cinta transportadora), cada uno con **5 variables**, midiendo cada **3 minutos**.

> **Deuda documentada — datos simulados.** El PMV **no se conecta a sensores reales**: las variables se
> generan por simulación en Node-RED. Esto es deliberado para poder desarrollar y validar el sistema de
> forma aislada. La consecuencia principal (ausencia de correlaciones físicas entre variables) está
> explicada en la sección 7. Migrar a sensores reales no cambia la arquitectura: sólo se reemplaza el nodo
> de entrada de cada flow.

---

## 2. ¿De qué se compone?

Pulso i4.0 se arma con cuatro piezas de software libre, cada una con un rol claro y comunicadas entre sí:

```mermaid
flowchart LR
    NR["Node-RED<br/>(captura)"] -->|escribe| IDB["InfluxDB v2<br/>(historiza)"]
    IDB -->|lee| GRA["Grafana<br/>(visualiza)"]
    NR -->|alertas / reporte| TG["Telegram<br/>(al celular del responsable)"]
```

![Arquitectura de Pulso i4.0](<imagenes/arquitectura mermaid.png>)
*Arquitectura: captura (Node-RED) → historización (InfluxDB) → visualización (Grafana), con notificación al celular por Telegram.*

| Componente | Rol | Por qué se eligió |
|------------|-----|-------------------|
| **Node-RED** | Captura y procesamiento de los datos; orquesta alertas y reportes. | Programación visual por flujos, muy usada en automatización e IoT industrial. |
| **InfluxDB v2** | Base de datos de **series temporales** donde se historizan todas las mediciones. | Optimizada para datos con marca de tiempo; consultas potentes con lenguaje Flux. |
| **Grafana** | Tableros de control: monitoreo, indicadores y análisis. | Estándar de facto para visualización de series temporales; se conecta nativamente a InfluxDB. |
| **Telegram** | Canal de notificación al celular (alertas + informe diario). | Gratis, instantáneo y sin necesidad de servidor de correo (SMTP). Reemplazó al correo (ver nota abajo). |

Todo el sistema corre **en contenedores Docker** (un `docker-compose.yml` levanta las tres piezas y las
deja conectadas), lo que hace el PMV reproducible en cualquier máquina con un solo comando.

> **Por qué Telegram y no e-mail (decisión de diseño).** En una primera versión las notificaciones las
> resolvimos **por correo electrónico** (nodos `node-red-node-email`). En la práctica esto nos trajo dos
> problemas: **generaba mucho spam** —cada alerta era un mail, la casilla se llenaba rápido y los avisos
> importantes se perdían entre el ruido— y resultaba **difícil de manejar** (requería *app password* de
> Gmail, configuración SMTP y el correo no es un canal pensado para avisos inmediatos). Por eso **migramos a
> Telegram**: llega al celular al instante, es gratis, no necesita SMTP y permite separar mejor las alertas
> del informe diario. La rama de e-mail quedó **preparada pero pausada** en la pestaña *CONFIGURACIÓN
> GENERAL* como alternativa, por si en el futuro se quisiera reactivar.

---

## 3. Captura de datos — Flows de Node-RED

El editor de Node-RED organiza el trabajo en **pestañas (flows)**: una por equipo (HORNO, COMPRESOR,
CINTA), una de ALERTAS y una de configuración general.

La **frecuencia de medición es de 180 segundos (3 minutos)**, dentro de un rango típico de 2–5 min.
Cada equipo tiene la misma estructura de flujo: un nodo `inject` (dispara el ciclo) → un nodo `function`
(simula las 5 variables) → un nodo `influxdb out` (escribe en la base).

### 3.1 Flow `HORNO`
Simula un **horno de proceso** (encendido el ~90 % del tiempo). Escribe en el measurement `motor_horno`.

| Variable | Campo en Influx | Rango simulado |
|----------|-----------------|----------------|
| Temperatura | `temperatura` | 180–186 °C |
| Presión | `presion` | 1.2–1.4 bar |
| Oxígeno | `oxigeno` | 21–23 % |
| Gas | `gas` | 15–17 |
| Eficiencia | `eficiencia` | 95–100 % |
| *(estado)* | `encendido` | true / false |

Genera una **alerta** cuando `temperatura > 184 °C`.

![Flow HORNO en Node-RED](<imagenes/flujo horno.png>)
*Flow `HORNO`: inject (cada 3 min) → function (simula las 5 variables) → influxdb out.*

### 3.2 Flow `COMPRESOR`
Simula un **compresor** (encendido ~85 %). Escribe en `motor_compresor`.

| Variable | Campo en Influx | Rango simulado |
|----------|-----------------|----------------|
| Temperatura | `temperatura` | 70–90 °C |
| Presión | `presion` | 6.5–8.0 bar |
| Caudal | `caudal` | 120–135 |
| Corriente | `corriente` | 45–50 A |
| Vibración | `vibracion` | 2–5 mm/s |
| *(estado)* | `encendido` | true / false |

Genera una **alerta** cuando `temperatura > 85 °C`.

![Flow COMPRESOR en Node-RED](<imagenes/flujo compresor.png>)
*Flow `COMPRESOR`: misma estructura, escribe en el measurement `motor_compresor`.*

### 3.3 Flow `CINTA`
Simula una **cinta transportadora** (encendida ~80 %). Escribe en `motor_cinta`.

| Variable | Campo en Influx | Rango simulado |
|----------|-----------------|----------------|
| Velocidad | `velocidad` | 1400–1500 RPM |
| Corriente | `corriente` | 10–15 A |
| Temperatura | `temperatura` | 50–80 °C |
| Peso de carga | `peso_carga` | 15–25 t/h |
| Unidades transportadas | `unidades_transportadas` | derivada (ver nota) |
| *(estado)* | `encendido`, `estado` | true/false + texto |

> **Nota clave (correlación buscada):** `unidades_transportadas` **no** es independiente; se calcula como
> `(peso_carga × velocidad) / 800 × factor`. Es decir, **deriva físicamente** de otras dos variables. Esto es
> a propósito: es el único par con correlación real del sistema y nos sirve para demostrar el análisis (ver §7.4).

Genera alertas cuando `velocidad > 1480 RPM`, `temperatura > 75 °C` o `corriente > 14 A`.

![Flow CINTA en Node-RED](<imagenes/flujo cinta.png>)
*Flow `CINTA`: además de simular, calcula `unidades_transportadas` a partir de `peso_carga` y `velocidad`.*

### 3.4 Flow `ALERTAS`
Concentra la comunicación con el celular vía Telegram. Contiene:

- **Evaluador de Alertas:** recibe cada medición y, si supera el umbral del equipo, envía una alerta automática.
- **Informe diario:** un `inject` con cron `00 08 * * *` arma un resumen de los promedios de las últimas 24 h
  de los 3 equipos (consulta Flux + función "Armar informe") y lo envía.
- **Botones de demo:** *"Forzar dato fuera de umbral"* (inyecta 200 °C para disparar la alerta en vivo) y
  *"Enviar informe AHORA"* (manda el informe sin esperar las 08:00).

![Flow ALERTAS en Node-RED](<imagenes/flujo alertas.png>)
*Flow `ALERTAS`: evaluador de umbrales, informe diario (cron 08:00) y botones de demo, todo hacia Telegram.*

![Alerta recibida por Telegram](<imagenes/alerta telegram.png>)
*Alerta automática por umbral, recibida en el celular vía Telegram.*

![Informe diario recibido por Telegram](<imagenes/informe telegram.png>)
*Informe diario (08:00) con los promedios de las últimas 24 h de los 3 equipos.*

### 3.5 Flow `CONFIGURACION GENERAL`
Pestaña auxiliar con la rama de notificación por **e-mail** (alternativa pausada, ver §2) y nodos de soporte.

> **Deuda documentada — datos por `Math.random()`.** Cada variable se genera con la forma
> `base + Math.random() × rango`, de manera **independiente** entre sí (salvo la excepción de la cinta). Esto
> determina los resultados de tendencia y correlación de la sección 7 y está asumido conscientemente.

---

## 4. Historización — InfluxDB

Todas las mediciones se guardan en una base **InfluxDB v2**, optimizada para series temporales.

| Concepto | Valor | Qué es |
|----------|-------|--------|
| **Organización** | `pulso` | Espacio de trabajo de la organización. |
| **Bucket** | `industrial` | "Contenedor" donde viven todos los datos historizados. |
| **Measurements** | `motor_horno`, `motor_compresor`, `motor_cinta`, `alertas` | Equivalen a "tablas": uno por equipo + uno para alertas. |
| **Fields** | las variables de cada equipo (ver §3) | Las columnas de medición, cada una con su marca de tiempo. |

Cada vez que un flow de Node-RED dispara (cada 3 min), inserta un punto con la marca de tiempo y los valores
de las 5 variables del equipo. Así se construye el **histórico** que después leen Grafana y los análisis.

![Data Explorer de InfluxDB](<imagenes/imagen data explorer influx.png>)
*Data Explorer de InfluxDB: el bucket `industrial` con una serie historizada a lo largo del tiempo.*

> **Deuda documentada — retención infinita.** El bucket está configurado con retención `0s` (los datos **no
> se borran nunca**). Es cómodo para el PMV, pero en producción habría que definir una política de retención
> (p. ej. crudo 30 días + agregados de largo plazo) para no crecer sin control.

---

## 5. Visualización — Dashboards de Grafana

Grafana lee el histórico de InfluxDB y lo presenta en **tres tableros**, ya provisionados automáticamente.

### 5.1 `Pulso · Monitoreo 3 Máquinas`
Variables **en tiempo real** de los 3 equipos: velocidad/corriente/temperatura de la cinta, temperatura y
eficiencia del horno, presión y caudal del compresor. Es la vista de "qué está pasando ahora".

![Monitoreo HORNO](<imagenes/dashboard horno (monitoreo).png>)
*Monitoreo — HORNO (temperatura y eficiencia en tiempo real).*

![Monitoreo COMPRESOR](<imagenes/dashboard compresor (monitoreo).png>)
*Monitoreo — COMPRESOR (presión y caudal).*

![Monitoreo CINTA](<imagenes/dashboard cinta (monitoreo).png>)
*Monitoreo — CINTA (velocidad, corriente y temperatura).*

### 5.2 `Pulso · Indicadores (Hora/Turno/Día/Semana)`
Indicadores agregados con un **selector de ventana** ($ventana = 1h / 8h / 1d / 7d). Cumple el requisito de
**≥2 indicadores por equipo medibles por hora/turno/día/semana**:

| Equipo | Indicadores |
|--------|-------------|
| **CINTA** | Disponibilidad (%) · Unidades transportadas (suma) · Índice A×P (proxy OEE) |
| **HORNO** | Disponibilidad (%) · Eficiencia media (%) |
| **COMPRESOR** | Disponibilidad (%) · Caudal medio · Vibración media (mm/s) |

*Disponibilidad* = % de tiempo con `encendido = true` en la ventana elegida.

![Indicadores HORNO](<imagenes/dashboard orno (indicadores).png>)
*Indicadores — HORNO (disponibilidad y eficiencia media por ventana).*

![Indicadores COMPRESOR](<imagenes/dashboard compresor (indicadores).png>)
*Indicadores — COMPRESOR (disponibilidad, caudal medio y vibración media).*

![Indicadores CINTA](<imagenes/dashboard cinta (indicadores).png>)
*Indicadores — CINTA (disponibilidad, unidades transportadas e índice A×P).*

### 5.3 `Pulso · Análisis (Tendencia/Correlación/Anomalías)`
Implementa la metodología de análisis (detalle en la sección 7). Una fila por técnica.

*Las capturas de cada técnica de este dashboard (anomalías, tendencia y correlación) se muestran en la sección 7.*

> **Deuda documentada — OEE incompleto.** El indicador estrella de la industria es el
> **OEE = Disponibilidad × Velocidad × Calidad (A×P×Q)**. Hoy calculamos un **proxy A×P**
> (Disponibilidad × velocidad/1500) porque **falta el factor Calidad (Q)**: no modelamos rechazo ni scrap.
> Para un OEE completo habría que simular unidades defectuosas y sumarlas al cálculo.

---

## 6. Cómo se relacionan las piezas (flujo de un dato)

Para fijar ideas, el recorrido de **una sola medición**:

1. En Node-RED, el `inject` del HORNO dispara (cada 3 min).
2. La `function` simula las 5 variables y arma el punto `motor_horno`.
3. El nodo `influxdb out` lo escribe en el bucket `industrial`.
4. En paralelo, si la temperatura superó 184 °C, el flow de **alertas** manda un mensaje a Telegram.
5. Grafana, al refrescar, **lee** ese punto y lo dibuja en el tablero de monitoreo, lo agrega en el de
   indicadores y lo procesa en el de análisis.
6. A las 08:00, el **informe diario** resume los promedios de las últimas 24 h y los envía al celular.

---

## 7. Análisis descriptivo de los datos

Historizar no agrega valor por sí solo: el valor aparece cuando **transformamos los datos en conocimiento
accionable**. Pulso i4.0 propone cuatro miradas de análisis, todas sobre el histórico de InfluxDB y
visibles en el dashboard *Pulso · Análisis*.

### 7.1 Estadística descriptiva (la base)
Antes de cualquier técnica, miramos lo elemental de cada variable en la ventana de tiempo: **mínimo, máximo,
media y desvío estándar**, además de conteos (p. ej. % de tiempo encendido). Esto resume "cómo se comporta
normalmente" cada equipo y es el insumo de las técnicas que siguen (la media y el desvío, por ejemplo,
alimentan directamente la detección de anomalías).

### 7.2 Detección de anomalías — banda estadística μ ± 2σ
**Pregunta que responde:** *¿esta lectura es anormal, aunque no cruce un umbral fijo?*

Para cada variable crítica se calcula la **media (μ)** y el **desvío estándar (σ)** de la ventana y se arma
una banda de control `μ ± 2σ`. Bajo una distribución normal, ~95 % de las lecturas caen dentro de la banda;
**todo punto por fuera es una anomalía estadística**. Es más fino que el umbral fijo de las alertas porque
detecta desviaciones relativas al comportamiento reciente, no sólo cruces de un número absoluto.

**Dónde se ve:** HORNO temperatura, COMPRESOR temperatura, CINTA velocidad.
**Demo en vivo:** el botón "Forzar dato fuera de umbral" (200 °C) hace saltar el punto por encima de la línea
roja `μ+2σ`.

![Detección de anomalías μ±2σ](<imagenes/dashboard deteccion de anomalias.png>)
*Detección de anomalías: serie cruda contra la banda `μ ± 2σ`; los puntos fuera de la banda roja son anomalías.*

### 7.3 Análisis de tendencia — media móvil
**Pregunta que responde:** *¿el desempeño mejora o empeora con el tiempo? ¿hay desgaste?*

Sobre un indicador agregado por ventana (eficiencia del horno, disponibilidad de la cinta) se superpone una
**media móvil (n = 3)** que suaviza el ruido y deja ver la dirección de la serie. Una pendiente negativa
sostenida sugeriría degradación (candidata a mantenimiento preventivo); una positiva, mejora.

**Dónde se ve:** HORNO eficiencia + tendencia; CINTA disponibilidad + tendencia.

> **Deuda documentada — tendencia plana.** Como los datos se simulan **sin deriva** (§3.5), la media móvil
> sale **aproximadamente plana**. Es una conclusión operativa válida ("el proceso es estable, no hay
> degradación en la ventana"), pero para ejercitar la detección de desgaste real habría que introducir una
> deriva lenta en el simulador.

![Análisis de tendencia con media móvil](<imagenes/dashboard analisis de tendencia.png>)
*Análisis de tendencia: indicador agregado por ventana con su media móvil (n = 3) superpuesta.*

### 7.4 Correlación entre variables — coeficiente de Pearson
**Pregunta que responde:** *¿qué variables se mueven juntas? ¿qué explica las pérdidas (causa raíz)?*

Se calcula el **coeficiente de correlación de Pearson** `r ∈ [−1, 1]` entre dos variables y se acompaña con
una **tabla de pares (x, y)** ordenable como evidencia visual. `r ≈ 1`: correlación positiva fuerte;
`r ≈ 0`: sin correlación lineal; `r ≈ −1`: negativa fuerte.

Elegimos **dos casos a propósito contrastantes**, y esto es lo central del análisis:

| Par analizado | Qué **esperamos** | Por qué |
|---------------|-------------------|---------|
| **CINTA:** `peso_carga` ↔ `unidades_transportadas` | **r ALTO (≈ 0,85)** — **SÍ hay correlación** | Existe una **dependencia física real**: las unidades se calculan a partir del peso de carga y la velocidad (`unidades = peso_carga × velocidad / 800 × factor`). Si una sube, la otra acompaña. |
| **HORNO:** `temperatura` ↔ `eficiencia` | **r ≈ 0 — NO hay correlación** | Ambas se generan con `Math.random()` **independiente**: no comparten ninguna relación, así que no se mueven juntas. |

**Por qué este contraste es la prueba de que el método funciona:** un buen método de correlación tiene que
**detectar la relación donde existe y descartarla donde no existe**. En la **cinta esperamos `r` alto**
porque la relación es matemática y verdadera; en el **horno esperamos `r ≈ 0`** porque las variables son
independientes por construcción. Que el horno dé ≈ 0 **no es un error ni un fallo del análisis**: es el
resultado correcto, y demuestra que la técnica es **honesta** (no inventa relaciones que no existen). Si el
horno diera `r` alto, sospecharíamos del método; que dé ≈ 0 nos da confianza en que el `r` alto de la cinta
es real.

![Tablas de correlación y coeficientes de Pearson](<imagenes/tablas de correlacion.png>)
*Correlación: coeficiente de Pearson + tabla de pares. CINTA `peso↔unidades` con `r` alto vs HORNO `temp↔eficiencia` con `r ≈ 0`.*

> **Deuda documentada — falta correlación física rica.** Como los datos son independientes, la **única**
> correlación real del sistema es la de la cinta. Una mejora futura es simular relaciones físicas (p. ej. que
> en el compresor la vibración y la corriente crezcan juntas, o que en el horno la eficiencia baje cuando
> sube la temperatura) para tener más casos de causa raíz que analizar.

---

## 8. Resumen de faltantes / deudas documentadas

Consolidado de todo lo señalado en el documento. Son límites asumidos del PMV y candidatos a
trabajo futuro.

| # | Deuda / faltante | Sección | Por qué está así | Cómo se resolvería |
|---|------------------|---------|------------------|--------------------|
| 1 | **Datos simulados**, no sensores reales | §1, §3.5 | Permite desarrollar y validar el PMV de forma aislada. | Reemplazar el nodo de entrada de cada flow por la lectura del sensor/PLC real. |
| 2 | **Notificación por e-mail pausada** | §2, §3.5 | Requiere *app password* de Gmail (SMTP). | Configurar credenciales y reactivar la rama de e-mail. |
| 3 | **Retención de datos infinita** (`0s`) | §4 | Cómodo para el PMV. | Definir política de retención + agregados de largo plazo. |
| 4 | **OEE incompleto** (proxy A×P, falta Q) | §5.3 | No modelamos rechazo/scrap. | Simular unidades defectuosas y calcular `OEE = A×P×Q`. |
| 5 | **Tendencia plana** (sin deriva) | §7.3 | Datos sin desgaste simulado. | Introducir una deriva lenta en el simulador. |
| 6 | **Correlación física limitada** (sólo la cinta) | §7.4 | Variables generadas independientes. | Simular relaciones físicas entre variables de un mismo equipo. |

---

## 9. Cómo levantar el PMV (referencia rápida)

```bash
docker compose up -d --build
```

| Servicio | URL | Acceso |
|----------|-----|--------|
| Node-RED (editor de flows) | http://localhost:1881 | — |
| InfluxDB (datos crudos) | http://localhost:8086 | admin / pulso-dev-password |
| Grafana (tableros) | http://localhost:3000 | admin / admin |

![docker compose corriendo](<imagenes/docker up funcionando.png>)
*Los servicios del PMV levantados con Docker.*
