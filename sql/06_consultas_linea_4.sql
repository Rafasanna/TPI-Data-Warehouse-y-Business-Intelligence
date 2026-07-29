\set ON_ERROR_STOP on
\pset pager off
\pset null '(nulo)'

-- Consultas académicas de la Línea 4: Eficiencia operativa y marketing.
--
-- Este archivo es deliberadamente de solo lectura. No crea relaciones entre
-- campañas y ventas, no denomina ROI a medidas no comparables y mantiene
-- separadas la tienda de operación y la tienda asignada al colaborador.

BEGIN TRANSACTION READ ONLY;
SET LOCAL search_path TO dw, public;

\echo 'Q1 - Retorno de campañas: componentes fuente, sin calcular ROI'
-- Clasificación: análisis descriptivo.
-- Limitación: no están confirmadas la unidad de vendas_geradas, las monedas ni
-- una atribución a ventas. Por eso investimento y vendas_geradas se muestran
-- por separado y no se dividen ni restan.
WITH alcances AS (
    SELECT
        'Todas las campañas'::TEXT AS alcance,
        1 AS orden,
        fc.*
    FROM fact_campanias AS fc

    UNION ALL

    SELECT
        'Solo tienda válida'::TEXT AS alcance,
        2 AS orden,
        fc.*
    FROM fact_campanias AS fc
    WHERE fc.es_tienda_valida

    UNION ALL

    SELECT
        'Tienda desconocida (key 0)'::TEXT AS alcance,
        3 AS orden,
        fc.*
    FROM fact_campanias AS fc
    WHERE NOT fc.es_tienda_valida
)
SELECT
    alcance,
    COUNT(*) AS cantidad_campanias,
    COUNT(*) FILTER (WHERE es_campania_sin_ventas) AS campanias_sin_ventas,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE es_campania_sin_ventas)
        / NULLIF(COUNT(*), 0),
        2
    ) AS porcentaje_sin_ventas,
    SUM(investimento) AS investimento_fuente,
    SUM(vendas_geradas) AS vendas_geradas_fuente,
    ROUND(AVG(duracion_dias), 2) AS duracion_promedio_dias
FROM alcances
GROUP BY alcance, orden
ORDER BY orden;

\echo 'Q2 - Efectividad descriptiva por canal de marketing'
-- Clasificación: análisis descriptivo limitado.
-- La suma de investimento y de vendas_geradas conserva los valores fuente.
-- No se interpreta ninguna de las dos como retorno monetario confirmado.
SELECT
    dc.nombre_canal AS canal_marketing,
    COUNT(*) AS cantidad_campanias,
    COUNT(*) FILTER (WHERE fc.es_tienda_valida) AS campanias_tienda_valida,
    COUNT(*) FILTER (WHERE NOT fc.es_tienda_valida)
        AS campanias_tienda_desconocida,
    COUNT(*) FILTER (WHERE fc.es_campania_sin_ventas)
        AS campanias_sin_ventas,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE fc.es_campania_sin_ventas)
        / NULLIF(COUNT(*), 0),
        2
    ) AS porcentaje_sin_ventas,
    SUM(fc.investimento) AS investimento_fuente,
    SUM(fc.vendas_geradas) AS vendas_geradas_fuente,
    ROUND(AVG(fc.duracion_dias), 2) AS duracion_promedio_dias
FROM fact_campanias AS fc
JOIN dim_canal AS dc
    ON dc.canal_key = fc.canal_key
WHERE dc.tipo_canal = 'Marketing'
GROUP BY dc.nombre_canal
ORDER BY dc.nombre_canal;

\echo 'Q2 - Desglose regional permitido: solo campañas con tienda válida'
-- El filtro es obligatorio: tienda_key = 0 no tiene región atribuible.
-- La cobertura resultante es muy pequeña y debe mostrarse junto con el n.
SELECT
    dt.region,
    dc.nombre_canal AS canal_marketing,
    COUNT(*) AS cantidad_campanias,
    SUM(fc.investimento) AS investimento_fuente,
    SUM(fc.vendas_geradas) AS vendas_geradas_fuente
FROM fact_campanias AS fc
JOIN dim_tienda AS dt
    ON dt.tienda_key = fc.tienda_key
JOIN dim_canal AS dc
    ON dc.canal_key = fc.canal_key
WHERE fc.es_tienda_valida
  AND fc.tienda_key <> 0
  AND NOT dt.es_desconocida
  AND dc.tipo_canal = 'Marketing'
GROUP BY dt.region, dc.nombre_canal
ORDER BY dt.region, dc.nombre_canal;

\echo 'Q3 - Coocurrencia temporal campañas-ventas; no es atribución ni causalidad'
-- Clasificación: aproximación exploratoria.
-- Universo: las cinco campañas cuya tienda existe en Dim_Tienda.
-- Se comparan las ventas de la tienda operativa durante la ventana de campaña
-- con la ventana inmediatamente anterior de igual duración. No se enlaza una
-- venta individual con una campaña ni se usan los canales como equivalentes.
WITH campanias_validas AS (
    SELECT
        fc.campania_hecho_key,
        fc.campanha_id_original,
        fc.nombre_campania,
        fc.tienda_key,
        fc.fecha_hora_inicio,
        fc.fecha_hora_fin,
        fc.vendas_geradas,
        dt.nombre AS tienda,
        dc.nombre_canal AS canal_marketing,
        cobertura_ventas.primera_venta_tienda,
        cobertura_ventas.ultima_venta_tienda
    FROM fact_campanias AS fc
    JOIN dim_tienda AS dt
        ON dt.tienda_key = fc.tienda_key
    JOIN dim_canal AS dc
        ON dc.canal_key = fc.canal_key
    CROSS JOIN LATERAL (
        SELECT
            MIN(fv.fecha_hora_venta) AS primera_venta_tienda,
            MAX(fv.fecha_hora_venta) AS ultima_venta_tienda
        FROM fact_ventas AS fv
        WHERE fv.tienda_operacion_key = fc.tienda_key
    ) AS cobertura_ventas
    WHERE fc.es_tienda_valida
      AND fc.tienda_key <> 0
      AND NOT dt.es_desconocida
      AND dc.tipo_canal = 'Marketing'
),
comparacion AS (
    SELECT
        cv.*,
        durante.cantidad_operaciones AS operaciones_durante,
        durante.unidades AS unidades_durante,
        durante.ingreso_bruto_fuente AS ingreso_bruto_durante,
        previo.cantidad_operaciones AS operaciones_previas,
        previo.unidades AS unidades_previas,
        previo.ingreso_bruto_fuente AS ingreso_bruto_previo
    FROM campanias_validas AS cv
    CROSS JOIN LATERAL (
        SELECT
            COUNT(*) AS cantidad_operaciones,
            COALESCE(SUM(fv.quantidade), 0) AS unidades,
            COALESCE(SUM(fv.ingreso_bruto), 0) AS ingreso_bruto_fuente
        FROM fact_ventas AS fv
        WHERE fv.tienda_operacion_key = cv.tienda_key
          AND fv.fecha_hora_venta >= cv.fecha_hora_inicio
          AND fv.fecha_hora_venta < cv.fecha_hora_fin
    ) AS durante
    CROSS JOIN LATERAL (
        SELECT
            COUNT(*) AS cantidad_operaciones,
            COALESCE(SUM(fv.quantidade), 0) AS unidades,
            COALESCE(SUM(fv.ingreso_bruto), 0) AS ingreso_bruto_fuente
        FROM fact_ventas AS fv
        WHERE fv.tienda_operacion_key = cv.tienda_key
          AND fv.fecha_hora_venta
              >= cv.fecha_hora_inicio
                 - (cv.fecha_hora_fin - cv.fecha_hora_inicio)
          AND fv.fecha_hora_venta < cv.fecha_hora_inicio
    ) AS previo
)
SELECT
    campanha_id_original,
    nombre_campania,
    tienda,
    canal_marketing,
    fecha_hora_inicio,
    fecha_hora_fin,
    vendas_geradas AS resultado_informado_fuente,
    (vendas_geradas = unidades_durante)
        AS resultado_informado_coincide_unidades_observadas,
    (
        fecha_hora_inicio - (fecha_hora_fin - fecha_hora_inicio)
        >= primera_venta_tienda
    ) AS ventana_previa_completa,
    (fecha_hora_fin <= ultima_venta_tienda) AS ventana_campania_completa,
    (
        fecha_hora_inicio - (fecha_hora_fin - fecha_hora_inicio)
            >= primera_venta_tienda
        AND fecha_hora_fin <= ultima_venta_tienda
    ) AS comparacion_temporal_completa,
    operaciones_previas,
    operaciones_durante,
    CASE
        WHEN (
            fecha_hora_inicio - (fecha_hora_fin - fecha_hora_inicio)
                >= primera_venta_tienda
            AND fecha_hora_fin <= ultima_venta_tienda
        )
        THEN operaciones_durante - operaciones_previas
    END AS diferencia_operaciones,
    CASE
        WHEN (
            fecha_hora_inicio - (fecha_hora_fin - fecha_hora_inicio)
                >= primera_venta_tienda
            AND fecha_hora_fin <= ultima_venta_tienda
        )
        THEN ROUND(
            100.0 * (operaciones_durante - operaciones_previas)
            / NULLIF(operaciones_previas, 0),
            2
        )
    END AS variacion_operaciones_porcentaje,
    unidades_previas,
    unidades_durante,
    ingreso_bruto_previo,
    ingreso_bruto_durante
FROM comparacion
ORDER BY campanha_id_original;

\echo 'Q4 - Relación descriptiva entre colaboradores y resultados comerciales'
-- Clasificación: análisis descriptivo.
-- Las métricas de desempeño no tienen fecha ni período conocido. Se presentan
-- junto con ventas calculadas, pero no como si pertenecieran al mismo período.
WITH ventas_colaborador AS (
    SELECT
        fv.colaborador_key,
        COUNT(*) AS cantidad_operaciones,
        SUM(fv.quantidade) AS unidades,
        SUM(fv.ingreso_bruto) AS ingreso_bruto_fuente,
        COUNT(*) FILTER (
            WHERE fv.es_tienda_colaborador_coincidente
        ) AS operaciones_tienda_coincidente,
        COUNT(*) FILTER (
            WHERE NOT fv.es_tienda_colaborador_coincidente
        ) AS operaciones_otra_tienda,
        COUNT(DISTINCT fv.tienda_operacion_key) AS tiendas_operadas
    FROM fact_ventas AS fv
    GROUP BY fv.colaborador_key
),
perfil AS (
    SELECT
        dc.colaborador_id_original,
        dc.nombre AS colaborador,
        dc.funcion,
        dt.nombre AS tienda_asignada,
        vc.cantidad_operaciones,
        vc.unidades,
        vc.ingreso_bruto_fuente,
        vc.operaciones_tienda_coincidente,
        vc.operaciones_otra_tienda,
        vc.tiendas_operadas,
        fd.horas_trabajadas_semanales,
        fd.evaluacion_desempeno,
        fd.vendas_realizadas_fuente,
        fd.periodo_referencia_conocido,
        ROW_NUMBER() OVER (
            ORDER BY vc.cantidad_operaciones DESC, dc.colaborador_id_original
        ) AS posicion_por_operaciones
    FROM dim_colaborador AS dc
    JOIN ventas_colaborador AS vc
        ON vc.colaborador_key = dc.colaborador_key
    JOIN fact_desempeno_colaborador AS fd
        ON fd.colaborador_key = dc.colaborador_key
    JOIN dim_tienda AS dt
        ON dt.tienda_key = fd.tienda_asignada_key
    WHERE dc.colaborador_key <> 0
      AND NOT dc.es_desconocido
)
SELECT
    posicion_por_operaciones,
    colaborador_id_original,
    colaborador,
    funcion,
    tienda_asignada,
    cantidad_operaciones,
    unidades,
    ingreso_bruto_fuente,
    operaciones_tienda_coincidente,
    operaciones_otra_tienda,
    tiendas_operadas,
    horas_trabajadas_semanales,
    evaluacion_desempeno,
    vendas_realizadas_fuente,
    periodo_referencia_conocido
FROM perfil
WHERE posicion_por_operaciones <= 15
ORDER BY posicion_por_operaciones;

\echo 'Q4 - Asociaciones estadísticas globales, sin interpretación causal'
-- corr() describe asociación lineal. La falta de período común impide
-- interpretar estas correlaciones como productividad o efecto causal.
WITH ventas_colaborador AS (
    SELECT
        fv.colaborador_key,
        COUNT(*)::NUMERIC AS cantidad_operaciones,
        SUM(fv.quantidade)::NUMERIC AS unidades,
        SUM(fv.ingreso_bruto)::NUMERIC AS ingreso_bruto_fuente
    FROM fact_ventas AS fv
    GROUP BY fv.colaborador_key
)
SELECT
    COUNT(*) AS colaboradores_comparados,
    ROUND(
        CORR(fd.evaluacion_desempeno, vc.cantidad_operaciones)::NUMERIC,
        4
    ) AS corr_evaluacion_operaciones,
    ROUND(
        CORR(fd.horas_trabajadas_semanales, vc.cantidad_operaciones)::NUMERIC,
        4
    ) AS corr_horas_operaciones,
    ROUND(
        CORR(fd.vendas_realizadas_fuente, vc.cantidad_operaciones)::NUMERIC,
        4
    ) AS corr_metrica_fuente_operaciones,
    ROUND(
        CORR(fd.evaluacion_desempeno, vc.unidades)::NUMERIC,
        4
    ) AS corr_evaluacion_unidades,
    ROUND(
        CORR(fd.evaluacion_desempeno, vc.ingreso_bruto_fuente)::NUMERIC,
        4
    ) AS corr_evaluacion_ingreso_fuente
FROM fact_desempeno_colaborador AS fd
JOIN ventas_colaborador AS vc
    ON vc.colaborador_key = fd.colaborador_key;

\echo 'Q5 - Cobertura temporal de ventas y costos por sucursal'
-- Clasificación: control previo obligatorio.
-- Un mes de costo "completo" exigiría observar los cuatro tipos existentes.
-- La consulta no presupone que una fila con Valor Mensal cubra todo el mes.
WITH meses_ventas AS (
    SELECT DISTINCT
        fv.tienda_operacion_key AS tienda_key,
        DATE_TRUNC('month', fv.fecha_hora_venta)::DATE AS mes
    FROM fact_ventas AS fv
),
costos_mes AS (
    SELECT
        fco.tienda_key,
        DATE_TRUNC('month', fco.fecha_hora_costo)::DATE AS mes,
        COUNT(*) AS registros_costo,
        COUNT(DISTINCT fco.tipo_costo_key) AS tipos_costo
    FROM fact_costos_operativos AS fco
    GROUP BY
        fco.tienda_key,
        DATE_TRUNC('month', fco.fecha_hora_costo)::DATE
),
resumen_ventas AS (
    SELECT
        tienda_key,
        COUNT(*) AS meses_con_ventas
    FROM meses_ventas
    GROUP BY tienda_key
),
resumen_costos AS (
    SELECT
        tienda_key,
        COUNT(*) AS meses_con_costos,
        COUNT(*) FILTER (WHERE tipos_costo = 4)
            AS meses_con_cuatro_tipos,
        MIN(tipos_costo) AS minimo_tipos_por_mes,
        MAX(tipos_costo) AS maximo_tipos_por_mes
    FROM costos_mes
    GROUP BY tienda_key
),
meses_comunes AS (
    SELECT
        mv.tienda_key,
        COUNT(*) AS meses_con_ventas_y_costos
    FROM meses_ventas AS mv
    JOIN costos_mes AS cm
        ON cm.tienda_key = mv.tienda_key
       AND cm.mes = mv.mes
    GROUP BY mv.tienda_key
)
SELECT
    dt.nombre AS tienda,
    rv.meses_con_ventas,
    rc.meses_con_costos,
    COALESCE(mc.meses_con_ventas_y_costos, 0)
        AS meses_con_ventas_y_costos,
    rc.meses_con_cuatro_tipos,
    rc.minimo_tipos_por_mes,
    rc.maximo_tipos_por_mes,
    (rc.meses_con_cuatro_tipos > 0) AS existe_mes_costo_completo
FROM dim_tienda AS dt
JOIN resumen_ventas AS rv
    ON rv.tienda_key = dt.tienda_key
JOIN resumen_costos AS rc
    ON rc.tienda_key = dt.tienda_key
LEFT JOIN meses_comunes AS mc
    ON mc.tienda_key = dt.tienda_key
WHERE dt.tienda_key <> 0
  AND NOT dt.es_desconocida
ORDER BY dt.tienda_key;

\echo 'Q5 - Componentes comerciales y de costos, sin ratio de productividad'
-- Los totales pertenecen a coberturas temporales distintas y sus monedas no
-- están confirmadas. Se muestran lado a lado, no se restan ni dividen.
WITH ventas_tienda AS (
    SELECT
        fv.tienda_operacion_key AS tienda_key,
        COUNT(*) AS cantidad_operaciones,
        SUM(fv.quantidade) AS unidades,
        SUM(fv.ingreso_bruto) AS ingreso_bruto_fuente,
        MIN(fv.fecha_hora_venta)::DATE AS primera_venta,
        MAX(fv.fecha_hora_venta)::DATE AS ultima_venta
    FROM fact_ventas AS fv
    GROUP BY fv.tienda_operacion_key
),
costos_tienda AS (
    SELECT
        fco.tienda_key,
        COUNT(*) AS registros_costo,
        COUNT(DISTINCT DATE_TRUNC('month', fco.fecha_hora_costo))
            AS meses_con_costos,
        SUM(fco.valor_mensual) AS valor_costos_fuente,
        MIN(fco.fecha_hora_costo)::DATE AS primer_costo,
        MAX(fco.fecha_hora_costo)::DATE AS ultimo_costo
    FROM fact_costos_operativos AS fco
    GROUP BY fco.tienda_key
)
SELECT
    dt.nombre AS tienda,
    dt.region,
    dt.tipo,
    vt.cantidad_operaciones,
    vt.unidades,
    vt.ingreso_bruto_fuente,
    vt.primera_venta,
    vt.ultima_venta,
    ct.registros_costo,
    ct.meses_con_costos,
    ct.valor_costos_fuente,
    ct.primer_costo,
    ct.ultimo_costo
FROM dim_tienda AS dt
JOIN ventas_tienda AS vt
    ON vt.tienda_key = dt.tienda_key
JOIN costos_tienda AS ct
    ON ct.tienda_key = dt.tienda_key
WHERE dt.tienda_key <> 0
  AND NOT dt.es_desconocida
ORDER BY vt.cantidad_operaciones DESC, dt.tienda_key;

\echo 'Q6 - Factores asociados a diferencias entre sucursales'
-- Clasificación: análisis descriptivo multivariable.
-- Cada CTE se agrega antes de unirse para impedir multiplicación de filas.
-- La columna de tienda operativa describe dónde ocurrió la venta; la columna
-- de equipo asignado describe a qué tienda pertenece el colaborador fuente.
WITH operacion AS (
    SELECT
        fv.tienda_operacion_key AS tienda_key,
        COUNT(*) AS operaciones_en_tienda,
        SUM(fv.quantidade) AS unidades_en_tienda,
        SUM(fv.ingreso_bruto) AS ingreso_bruto_fuente,
        ROUND(AVG(fv.quantidade), 2) AS unidades_promedio_operacion,
        COUNT(*) FILTER (
            WHERE NOT fv.es_tienda_colaborador_coincidente
        ) AS operaciones_por_colaboradores_de_otra_tienda,
        ROUND(
            100.0 * COUNT(*) FILTER (
                WHERE dc.nombre_canal = 'Online'
                  AND dc.tipo_canal = 'Venta'
            )
            / NULLIF(COUNT(*), 0),
            2
        ) AS porcentaje_operaciones_online
    FROM fact_ventas AS fv
    JOIN dim_canal AS dc
        ON dc.canal_key = fv.canal_key
    GROUP BY fv.tienda_operacion_key
),
equipo AS (
    SELECT
        fv.tienda_asignada_colaborador_key AS tienda_key,
        COUNT(*) AS operaciones_de_colaboradores_asignados,
        COUNT(*) FILTER (
            WHERE fv.es_tienda_colaborador_coincidente
        ) AS operaciones_del_equipo_en_su_tienda,
        COUNT(*) FILTER (
            WHERE NOT fv.es_tienda_colaborador_coincidente
        ) AS operaciones_del_equipo_en_otra_tienda
    FROM fact_ventas AS fv
    GROUP BY fv.tienda_asignada_colaborador_key
),
contexto_equipo AS (
    SELECT
        fd.tienda_asignada_key AS tienda_key,
        COUNT(*) AS colaboradores_asignados,
        ROUND(AVG(fd.horas_trabajadas_semanales), 2)
            AS horas_semanales_promedio_fuente,
        ROUND(AVG(fd.evaluacion_desempeno), 2)
            AS evaluacion_promedio_fuente,
        SUM(fd.vendas_realizadas_fuente) AS vendas_realizadas_fuente
    FROM fact_desempeno_colaborador AS fd
    GROUP BY fd.tienda_asignada_key
),
costos AS (
    SELECT
        fco.tienda_key,
        COUNT(*) AS registros_costo,
        COUNT(DISTINCT DATE_TRUNC('month', fco.fecha_hora_costo))
            AS meses_con_costos,
        SUM(fco.valor_mensual) AS valor_costos_fuente
    FROM fact_costos_operativos AS fco
    GROUP BY fco.tienda_key
)
SELECT
    dt.nombre AS tienda,
    dt.region,
    dt.tipo,
    o.operaciones_en_tienda,
    o.unidades_en_tienda,
    o.ingreso_bruto_fuente,
    o.unidades_promedio_operacion,
    o.porcentaje_operaciones_online,
    o.operaciones_por_colaboradores_de_otra_tienda,
    e.operaciones_de_colaboradores_asignados,
    e.operaciones_del_equipo_en_su_tienda,
    e.operaciones_del_equipo_en_otra_tienda,
    ce.colaboradores_asignados,
    ce.horas_semanales_promedio_fuente,
    ce.evaluacion_promedio_fuente,
    ce.vendas_realizadas_fuente,
    c.registros_costo,
    c.meses_con_costos,
    c.valor_costos_fuente
FROM dim_tienda AS dt
JOIN operacion AS o
    ON o.tienda_key = dt.tienda_key
JOIN equipo AS e
    ON e.tienda_key = dt.tienda_key
JOIN contexto_equipo AS ce
    ON ce.tienda_key = dt.tienda_key
JOIN costos AS c
    ON c.tienda_key = dt.tienda_key
WHERE dt.tienda_key <> 0
  AND NOT dt.es_desconocida
ORDER BY o.operaciones_en_tienda DESC, dt.tienda_key;

\echo 'Q6 - Distribución por función dentro de cada equipo asignado'
-- El ranking describe operaciones de los colaboradores asignados, incluso
-- cuando la venta ocurrió en otra tienda. No equivale a ventas de la sucursal.
WITH funcion_equipo AS (
    SELECT
        fv.tienda_asignada_colaborador_key AS tienda_key,
        dc.funcion,
        COUNT(DISTINCT fv.colaborador_key) AS colaboradores_con_ventas,
        COUNT(*) AS cantidad_operaciones,
        SUM(fv.quantidade) AS unidades,
        COUNT(*) FILTER (
            WHERE fv.es_tienda_colaborador_coincidente
        ) AS operaciones_en_tienda_asignada,
        COUNT(*) FILTER (
            WHERE NOT fv.es_tienda_colaborador_coincidente
        ) AS operaciones_en_otra_tienda
    FROM fact_ventas AS fv
    JOIN dim_colaborador AS dc
        ON dc.colaborador_key = fv.colaborador_key
    GROUP BY fv.tienda_asignada_colaborador_key, dc.funcion
)
SELECT
    dt.nombre AS tienda_asignada,
    fe.funcion,
    fe.colaboradores_con_ventas,
    fe.cantidad_operaciones,
    fe.unidades,
    fe.operaciones_en_tienda_asignada,
    fe.operaciones_en_otra_tienda
FROM funcion_equipo AS fe
JOIN dim_tienda AS dt
    ON dt.tienda_key = fe.tienda_key
WHERE dt.tienda_key <> 0
  AND NOT dt.es_desconocida
ORDER BY dt.tienda_key, fe.cantidad_operaciones DESC, fe.funcion;

\echo 'Control técnico - cardinalidades de las bases analíticas'
-- Estas cardinalidades comprueban que las agregaciones previas a los joins no
-- multiplicaron campañas, colaboradores o tiendas.
SELECT
    (SELECT COUNT(*) FROM fact_campanias WHERE es_tienda_valida)
        AS campanias_validas,
    (
        SELECT COUNT(*)
        FROM fact_campanias AS fc
        WHERE fc.es_tienda_valida
          AND fc.fecha_hora_inicio
              - (fc.fecha_hora_fin - fc.fecha_hora_inicio)
              >= (
                  SELECT MIN(fv.fecha_hora_venta)
                  FROM fact_ventas AS fv
                  WHERE fv.tienda_operacion_key = fc.tienda_key
              )
          AND fc.fecha_hora_fin <= (
              SELECT MAX(fv.fecha_hora_venta)
              FROM fact_ventas AS fv
              WHERE fv.tienda_operacion_key = fc.tienda_key
          )
    ) AS campanias_comparacion_temporal_completa,
    (
        SELECT COUNT(*)
        FROM fact_campanias AS fc
        WHERE fc.es_tienda_valida
          AND fc.vendas_geradas = (
              SELECT COALESCE(SUM(fv.quantidade), 0)
              FROM fact_ventas AS fv
              WHERE fv.tienda_operacion_key = fc.tienda_key
                AND fv.fecha_hora_venta >= fc.fecha_hora_inicio
                AND fv.fecha_hora_venta < fc.fecha_hora_fin
          )
    ) AS campanias_resultado_coincide_unidades,
    (
        SELECT COUNT(DISTINCT colaborador_key)
        FROM fact_ventas
    ) AS colaboradores_con_ventas,
    (
        SELECT COUNT(*)
        FROM dim_tienda
        WHERE tienda_key <> 0
          AND NOT es_desconocida
    ) AS tiendas_reales,
    (
        SELECT COUNT(*)
        FROM fact_campanias
        WHERE tienda_key = 0
    ) AS campanias_tienda_desconocida;

\echo 'Control técnico - conservación de filas al agregar'
-- Cada total debe volver a la cantidad de filas de su hecho de origen. Las
-- distintas perspectivas de tienda no se unen entre sí antes de agregarse.
WITH campanias_canal AS (
    SELECT
        canal_key,
        COUNT(*) AS cantidad
    FROM fact_campanias
    GROUP BY canal_key
),
ventas_colaborador AS (
    SELECT
        colaborador_key,
        COUNT(*) AS cantidad
    FROM fact_ventas
    GROUP BY colaborador_key
),
ventas_tienda_operacion AS (
    SELECT
        tienda_operacion_key,
        COUNT(*) AS cantidad
    FROM fact_ventas
    GROUP BY tienda_operacion_key
),
ventas_tienda_asignada AS (
    SELECT
        tienda_asignada_colaborador_key,
        COUNT(*) AS cantidad
    FROM fact_ventas
    GROUP BY tienda_asignada_colaborador_key
),
ventas_funcion_equipo AS (
    SELECT
        fv.tienda_asignada_colaborador_key,
        dc.funcion,
        COUNT(*) AS cantidad
    FROM fact_ventas AS fv
    JOIN dim_colaborador AS dc
        ON dc.colaborador_key = fv.colaborador_key
    GROUP BY fv.tienda_asignada_colaborador_key, dc.funcion
)
SELECT
    (SELECT SUM(cantidad) FROM campanias_canal)
        AS campanias_reconciliadas,
    (SELECT SUM(cantidad) FROM ventas_colaborador)
        AS ventas_por_colaborador_reconciliadas,
    (SELECT SUM(cantidad) FROM ventas_tienda_operacion)
        AS ventas_por_tienda_operacion_reconciliadas,
    (SELECT SUM(cantidad) FROM ventas_tienda_asignada)
        AS ventas_por_tienda_asignada_reconciliadas,
    (SELECT SUM(cantidad) FROM ventas_funcion_equipo)
        AS ventas_por_funcion_reconciliadas;

COMMIT;
