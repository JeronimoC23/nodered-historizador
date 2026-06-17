# Metodología de análisis de datos

Tres metodologías de análisis sobre el histórico de InfluxDB para usar los datos y analizar el
desempeño de la máquina/proceso: **detección de anomalías**, **análisis de tendencia** y
**correlación entre variables**.

Implementación: dashboard de Grafana **"Pulso · Análisis"** (`grafana/provisioning/dashboards/json/analisis.json`),
provisionado automáticamente junto a los de monitoreo e indicadores.

---

## 1. Qué es una metodología de análisis y por qué

Historizar variables en una base de datos no agrega valor por sí solo: el valor aparece cuando
**transformamos los datos crudos en conocimiento accionable** para tomar decisiones de operación y
mantenimiento. Una *metodología de análisis* es un procedimiento sistemático que aplica una técnica
estadística sobre los datos históricos para **responder una pregunta concreta del negocio**.

Esto se apoya en las *"6 grandes pérdidas"* y el indicador
**OEE = Disponibilidad × Velocidad × Calidad**: para reducir pérdidas primero hay que poder
*medirlas y explicarlas* con datos. Las tres metodologías propuestas apuntan a eso.

| Metodología | Pregunta que responde | Pérdida que ayuda a atacar |
|-------------|-----------------------|----------------------------|
| Detección de anomalías | ¿Esta lectura es anormal aunque no cruce un umbral fijo? | Fallas / paradas no planificadas (Disponibilidad) |
| Análisis de tendencia | ¿El desempeño mejora o empeora con el tiempo? ¿Hay desgaste? | Degradación / micro-paros (Velocidad) |
| Correlación entre variables | ¿Qué variables se mueven juntas? ¿Qué explica las pérdidas? | Causa raíz (todas) |

---

## 2. Metodologías propuestas e implementación

### 2.1 Detección de anomalías — banda estadística μ ± 2σ

**Pregunta:** ¿hay valores anormales más allá del umbral fijo configurado en las alertas?

**Técnica:** para cada variable crítica (con el equipo encendido) se calcula la media (μ) y el
desvío estándar (σ) sobre la ventana visible y se construye una **banda de control** `μ ± 2σ`.
Bajo una distribución normal, ~95 % de las lecturas caen dentro de la banda; **todo punto fuera es
una anomalía estadística**. Es más fino que el umbral fijo: detecta desviaciones relativas al
comportamiento reciente, no solo cruces de un número absoluto.

```
banda_superior = μ + 2σ
banda_inferior = μ − 2σ
anomalía ⟺ valor < μ − 2σ  ó  valor > μ + 2σ
```

**Paneles:** HORNO temperatura, COMPRESOR temperatura, CINTA velocidad.
**Cómo se calcula en Flux:** `mean()` y `stddev()` sobre el rango (extraídos como escalares con
`findRecord`), y la serie cruda más tres líneas (`media`, `μ+2σ`, `μ−2σ`) combinadas con `union`.

**Demostrable en vivo:** el botón *"DEMO: Forzar dato fuera de umbral"* (200 °C) y los picos
naturales del HORNO por encima de 184 °C aparecen claramente **por encima de la línea roja `μ+2σ`**.

> Complementa —no reemplaza— a la alerta por umbral fijo + Telegram que ya existe en el flow.

### 2.2 Análisis de tendencia — media móvil

**Pregunta:** ¿el indicador se degrada o mejora a lo largo del tiempo (desgaste, deriva)?

**Técnica:** sobre el indicador agregado por `$ventana` (eficiencia del horno, disponibilidad de la
cinta) se superpone una **media móvil** (n = 3) que suaviza el ruido y deja ver la dirección de la
serie. Una media móvil con pendiente negativa sostenida indicaría degradación (candidato a
mantenimiento preventivo); con pendiente positiva, mejora.

**Paneles:** HORNO eficiencia media + media móvil; CINTA disponibilidad + media móvil.
**Cómo se calcula en Flux:** `aggregateWindow(every: ${ventana}, fn: mean)` + `movingAverage(n: 3)`.

**Lectura honesta esperada:** como los datos se simulan sin deriva (ver §3), la tendencia se
mantiene **aproximadamente plana**. Esa es una conclusión operativa válida: *"el proceso es estable,
no se detecta degradación en la ventana analizada"*. Para ejercitar la detección de desgaste real
habría que introducir una deriva lenta en el simulador (ver §4, mejora futura).

### 2.3 Correlación entre variables — dispersión + coeficiente de Pearson

**Pregunta:** ¿qué variables están relacionadas? Útil para encontrar la **causa raíz** de un
problema (p. ej. si la eficiencia cae cuando sube la temperatura).

**Técnica:** **coeficiente de correlación de Pearson** `r ∈ [−1, 1]` entre dos variables, más una
**tabla de pares ordenable** con los valores crudos `(x, y)` como evidencia visual:

```
r = [ n·Σxy − Σx·Σy ] / [ √(n·Σx² − (Σx)²) · √(n·Σy² − (Σy)²) ]
```

`r ≈ 1` correlación positiva fuerte · `r ≈ 0` sin correlación lineal · `r ≈ −1` negativa fuerte.

**Paneles (dos casos contrastantes a propósito):**

| Par analizado | r esperado | Por qué |
|---------------|-----------|---------|
| **CINTA:** `peso_carga` vs `unidades_transportadas` | **alto (≈ 0,8–0,9)** | Hay dependencia física: `unidades = (peso_carga × velocidad)/800 × factor` |
| **HORNO:** `temperatura` vs `eficiencia` | **≈ 0** | Variables generadas con `Math.random()` independiente |

**Cómo se calcula en Flux:** `pivot` de los dos campos por `_time` para armar los pares (x, y);
el coeficiente se calcula con `reduce` (acumulando Σx, Σy, Σxy, Σx², Σy²) y `math.sqrt`, y se
muestra en un panel *Stat*. La tabla de pares se muestra en un panel *Table* ordenable: al
ordenar por la columna X se ve (o no) si la columna Y acompaña.

> Nota técnica: inicialmente se intentó un panel de dispersión (*XY Chart*), pero en Grafana
> 11.2 ese panel con mapeo manual falla al cargarse desde un dashboard provisionado (JSON).
> La tabla ordenable + el coeficiente de Pearson cumplen el mismo objetivo de forma robusta.

---

## 3. Limitación declarada

Los datos **no provienen de sensores reales**: se generan por simulación en las funciones de
Node-RED (`node-red/data/flows.json`, pestañas *HORNO / COMPRESOR / CINTA*). Cada variable se
produce de forma **independiente** con la forma `base + Math.random() × rango`. Por ejemplo, en el
horno:

```javascript
temp       = 180 + (Math.random() * 6);
eficiencia = 95  + (Math.random() * 5);   // independiente de temp
```

**Consecuencia:** entre variables independientes **no existe correlación lineal**, por lo que el
panel del HORNO da `r ≈ 0`. Esto **no es un error del análisis**: es el resultado correcto, y
muestra que la metodología es honesta (no inventa relaciones que no existen). La **única correlación
real** del conjunto es la de la CINTA, porque `unidades_transportadas` se deriva matemáticamente de
`peso_carga` y `velocidad`; ahí el método sí detecta `r` alto.

Este contraste **CINTA (r alto) vs HORNO (r ≈ 0)** es justamente la evidencia de que la técnica
funciona: detecta correlación donde la hay y la descarta donde no la hay.

---

## 4. Mejora futura propuesta

Para escenarios de **mantenimiento predictivo** más ricos, el simulador podría evolucionar para:

- Introducir **correlaciones físicas** (p. ej. en el compresor, que la `vibración` y la `corriente`
  crezcan juntas; en el horno, que la `eficiencia` baje cuando sube la `temperatura`).
- Agregar una **deriva lenta** (desgaste) para que el análisis de tendencia muestre una pendiente
  real y la banda de anomalías se desplace con el tiempo.
- Completar el **OEE** con el factor de Calidad (Q) modelando rechazo/scrap, hoy ausente (el
  dashboard de indicadores usa un proxy A×P).

---

## 5. Cómo leer los paneles

1. **Anomalías:** apretar el botón demo de 200 °C en Node-RED → el punto salta por encima de la
   línea roja `μ+2σ` del panel del HORNO. "Detectamos la anomalía estadísticamente, no solo por umbral."
2. **Tendencia:** cambiar `$ventana` (Hora → Día) → la media móvil se mantiene plana. "El proceso es
   estable; si hubiera desgaste, esta línea caería."
3. **Correlación:** comparar los dos coeficientes. CINTA `r ≈ 0,85` (alto) vs HORNO `r ≈ 0`.
   Ordenar la tabla de la CINTA por `peso_carga`: se ve que `unidades_transportadas` sube con él.
   Ordenar la del HORNO por `temperatura`: la `eficiencia` no sigue ningún patrón. "El método
   detecta la relación real y descarta la inexistente; la ausencia se explica porque los datos se
   generan con random independiente."
