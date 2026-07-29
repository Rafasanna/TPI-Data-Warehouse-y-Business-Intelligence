\set ON_ERROR_STOP on
\pset pager off

-- Capa de consumo para Tableau Desktop.
--
-- Las vistas no modifican el modelo físico, no relacionan ventas individuales
-- con campañas y conservan las granularidades validadas en el SQL 06.

DO $$
BEGIN
    IF current_database() <> 'tpi_dw' THEN
        RAISE EXCEPTION
            'Destino incorrecto: se esperaba tpi_dw y la conexión usa %',
            current_database();
    END IF;
END
$$;

BEGIN;
SET LOCAL search_path TO dw, public;

-- Una sola fila para tarjetas de alcance y calidad.
CREATE OR REPLACE VIEW dw.vw_tableau_resumen_general AS
WITH costos_mes AS (
    SELECT
        fco.tienda_key,
        DATE_TRUNC('month', fco.fecha_hora_costo)::DATE AS mes,
        COUNT(DISTINCT fco.tipo_costo_key) AS tipos_costo
    FROM dw.fact_costos_operativos AS fco
    GROUP BY
        fco.tienda_key,
        DATE_TRUNC('month', fco.fecha_hora_costo)::DATE
)
SELECT
    (SELECT COUNT(*) FROM dw.fact_ventas) AS ventas,
    (SELECT COUNT(*) FROM dw.fact_campanias) AS campanias,
    (
        SELECT COUNT(*)
        FROM dw.fact_campanias
        WHERE es_tienda_valida
    ) AS campanias_tienda_valida,
    (
        SELECT COUNT(*)
        FROM dw.fact_campanias
        WHERE tienda_key = 0
    ) AS campanias_tienda_desconocida,
    (
        SELECT COUNT(*)
        FROM dw.fact_campanias
        WHERE es_campania_sin_ventas
    ) AS campanias_sin_ventas_informadas,
    (
        SELECT COUNT(*)
        FROM dw.fact_campanias AS fc
        WHERE fc.es_tienda_valida
          AND fc.fecha_hora_inicio
              - (fc.fecha_hora_fin - fc.fecha_hora_inicio)
              >= (
                  SELECT MIN(fv.fecha_hora_venta)
                  FROM dw.fact_ventas AS fv
                  WHERE fv.tienda_operacion_key = fc.tienda_key
              )
          AND fc.fecha_hora_fin <= (
              SELECT MAX(fv.fecha_hora_venta)
              FROM dw.fact_ventas AS fv
              WHERE fv.tienda_operacion_key = fc.tienda_key
          )
    ) AS campanias_comparacion_temporal_completa,
    (
        SELECT COUNT(*)
        FROM dw.fact_campanias AS fc
        WHERE fc.es_tienda_valida
          AND fc.vendas_geradas = (
              SELECT COALESCE(SUM(fv.quantidade), 0)
              FROM dw.fact_ventas AS fv
              WHERE fv.tienda_operacion_key = fc.tienda_key
                AND fv.fecha_hora_venta >= fc.fecha_hora_inicio
                AND fv.fecha_hora_venta < fc.fecha_hora_fin
          )
    ) AS campanias_resultado_coincide_unidades,
    (
        SELECT COUNT(*)
        FROM dw.fact_ventas
        WHERE es_tienda_colaborador_coincidente
    ) AS ventas_tienda_coincidente,
    (
        SELECT COUNT(*)
        FROM dw.fact_ventas
        WHERE NOT es_tienda_colaborador_coincidente
    ) AS ventas_tienda_diferente,
    (
        SELECT COUNT(*)
        FROM dw.dim_colaborador
        WHERE colaborador_key <> 0
          AND NOT es_desconocido
    ) AS colaboradores,
    (
        SELECT COUNT(*)
        FROM dw.dim_tienda
        WHERE tienda_key <> 0
          AND NOT es_desconocida
    ) AS tiendas,
    (
        SELECT COUNT(*)
        FROM dw.fact_costos_operativos
    ) AS registros_costo,
    (SELECT COUNT(*) FROM costos_mes) AS pares_tienda_mes_con_costos,
    (
        SELECT COUNT(*)
        FROM costos_mes
        WHERE tipos_costo = 4
    ) AS pares_tienda_mes_con_cuatro_tipos,
    (
        SELECT MIN(fecha_hora_venta)::DATE
        FROM dw.fact_ventas
    ) AS primera_fecha_venta,
    (
        SELECT MAX(fecha_hora_venta)::DATE
        FROM dw.fact_ventas
    ) AS ultima_fecha_venta;

COMMENT ON VIEW dw.vw_tableau_resumen_general IS
'Una fila de alcance y calidad. No contiene ROI ni productividad.';

-- Una fila por campaña. Incluye las 1.994 campañas con tienda desconocida.
CREATE OR REPLACE VIEW dw.vw_tableau_campanias AS
SELECT
    fc.campania_hecho_key,
    fc.campanha_id_original,
    fc.nombre_campania,
    fc.fecha_hora_inicio,
    fc.fecha_hora_fin,
    fc.fecha_hora_inicio::DATE AS fecha_inicio,
    fc.fecha_hora_fin::DATE AS fecha_fin,
    df_inicio.anio AS anio_inicio,
    df_inicio.trimestre AS trimestre_inicio,
    df_inicio.mes_num AS mes_inicio,
    fc.duracion_dias,
    fc.tienda_key,
    fc.loja_id_original,
    dt.nombre AS tienda,
    dt.region,
    dt.ciudad,
    dt.tipo AS tipo_tienda,
    CASE
        WHEN fc.es_tienda_valida THEN 'Tienda válida'
        ELSE 'Tienda desconocida (key 0)'
    END AS alcance_tienda,
    fc.es_tienda_valida,
    dc.nombre_canal AS canal_marketing,
    fc.investimento AS investimento_fuente,
    fc.vendas_geradas AS vendas_geradas_fuente,
    fc.es_campania_sin_ventas,
    fc.unidad_vendas_geradas_conocida,
    fc.moneda_investimento_confirmada,
    fc.atribucion_campania_disponible
FROM dw.fact_campanias AS fc
JOIN dw.dim_fecha AS df_inicio
    ON df_inicio.fecha_key = fc.fecha_inicio_key
JOIN dw.dim_tienda AS dt
    ON dt.tienda_key = fc.tienda_key
JOIN dw.dim_canal AS dc
    ON dc.canal_key = fc.canal_key
WHERE dc.tipo_canal = 'Marketing';

COMMENT ON VIEW dw.vw_tableau_campanias IS
'Una fila por campaña; conserva tienda desconocida y medidas fuente separadas.';

-- Una fila por campaña con tienda válida. La comparación es temporal y
-- exploratoria: no atribuye una venta individual a una campaña.
CREATE OR REPLACE VIEW dw.vw_tableau_campanias_coocurrencia AS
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
        dt.region,
        dt.ciudad,
        dc.nombre_canal AS canal_marketing,
        cobertura_ventas.primera_venta_tienda,
        cobertura_ventas.ultima_venta_tienda
    FROM dw.fact_campanias AS fc
    JOIN dw.dim_tienda AS dt
        ON dt.tienda_key = fc.tienda_key
    JOIN dw.dim_canal AS dc
        ON dc.canal_key = fc.canal_key
    CROSS JOIN LATERAL (
        SELECT
            MIN(fv.fecha_hora_venta) AS primera_venta_tienda,
            MAX(fv.fecha_hora_venta) AS ultima_venta_tienda
        FROM dw.fact_ventas AS fv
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
        FROM dw.fact_ventas AS fv
        WHERE fv.tienda_operacion_key = cv.tienda_key
          AND fv.fecha_hora_venta >= cv.fecha_hora_inicio
          AND fv.fecha_hora_venta < cv.fecha_hora_fin
    ) AS durante
    CROSS JOIN LATERAL (
        SELECT
            COUNT(*) AS cantidad_operaciones,
            COALESCE(SUM(fv.quantidade), 0) AS unidades,
            COALESCE(SUM(fv.ingreso_bruto), 0) AS ingreso_bruto_fuente
        FROM dw.fact_ventas AS fv
        WHERE fv.tienda_operacion_key = cv.tienda_key
          AND fv.fecha_hora_venta
              >= cv.fecha_hora_inicio
                 - (cv.fecha_hora_fin - cv.fecha_hora_inicio)
          AND fv.fecha_hora_venta < cv.fecha_hora_inicio
    ) AS previo
)
SELECT
    campania_hecho_key,
    campanha_id_original,
    nombre_campania,
    tienda_key,
    tienda,
    region,
    ciudad,
    canal_marketing,
    fecha_hora_inicio,
    fecha_hora_fin,
    fecha_hora_inicio::DATE AS fecha_inicio,
    fecha_hora_fin::DATE AS fecha_fin,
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
    ingreso_bruto_durante,
    'Coocurrencia temporal exploratoria; no atribución ni causalidad'
        ::TEXT AS advertencia_analitica
FROM comparacion;

COMMENT ON VIEW dw.vw_tableau_campanias_coocurrencia IS
'Cinco campañas válidas; cuatro comparaciones completas; no atribución causal.';

-- Una fila por colaborador. Las ventas se agregan antes de unir el desempeño.
CREATE OR REPLACE VIEW dw.vw_tableau_colaboradores AS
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
        COUNT(DISTINCT fv.tienda_operacion_key) AS tiendas_operadas,
        MIN(fv.fecha_hora_venta)::DATE AS primera_venta,
        MAX(fv.fecha_hora_venta)::DATE AS ultima_venta
    FROM dw.fact_ventas AS fv
    GROUP BY fv.colaborador_key
)
SELECT
    dc.colaborador_key,
    dc.colaborador_id_original,
    dc.nombre AS colaborador,
    dc.funcion,
    fd.tienda_asignada_key,
    dt.nombre AS tienda_asignada,
    dt.region AS region_tienda_asignada,
    dt.tipo AS tipo_tienda_asignada,
    COALESCE(vc.cantidad_operaciones, 0) AS cantidad_operaciones,
    COALESCE(vc.unidades, 0) AS unidades,
    COALESCE(vc.ingreso_bruto_fuente, 0) AS ingreso_bruto_fuente,
    COALESCE(vc.operaciones_tienda_coincidente, 0)
        AS operaciones_tienda_coincidente,
    COALESCE(vc.operaciones_otra_tienda, 0) AS operaciones_otra_tienda,
    COALESCE(vc.tiendas_operadas, 0) AS tiendas_operadas,
    vc.primera_venta,
    vc.ultima_venta,
    fd.horas_trabajadas_semanales,
    fd.evaluacion_desempeno,
    fd.vendas_realizadas_fuente,
    fd.periodo_referencia_conocido,
    fd.es_vendas_realizadas_reconciliada,
    ROW_NUMBER() OVER (
        ORDER BY
            COALESCE(vc.cantidad_operaciones, 0) DESC,
            dc.colaborador_id_original
    ) AS posicion_por_operaciones,
    'Desempeño sin período común con las ventas'::TEXT
        AS advertencia_analitica
FROM dw.dim_colaborador AS dc
JOIN dw.fact_desempeno_colaborador AS fd
    ON fd.colaborador_key = dc.colaborador_key
JOIN dw.dim_tienda AS dt
    ON dt.tienda_key = fd.tienda_asignada_key
LEFT JOIN ventas_colaborador AS vc
    ON vc.colaborador_key = dc.colaborador_key
WHERE dc.colaborador_key <> 0
  AND NOT dc.es_desconocido;

COMMENT ON VIEW dw.vw_tableau_colaboradores IS
'Una fila por colaborador; separa resultados comerciales y desempeño sin fecha.';

-- Una fila con asociaciones lineales globales. No implican causalidad.
CREATE OR REPLACE VIEW dw.vw_tableau_correlaciones_colaboradores AS
SELECT
    COUNT(*) AS colaboradores_comparados,
    ROUND(
        CORR(evaluacion_desempeno, cantidad_operaciones)::NUMERIC,
        4
    ) AS corr_evaluacion_operaciones,
    ROUND(
        CORR(horas_trabajadas_semanales, cantidad_operaciones)::NUMERIC,
        4
    ) AS corr_horas_operaciones,
    ROUND(
        CORR(vendas_realizadas_fuente, cantidad_operaciones)::NUMERIC,
        4
    ) AS corr_metrica_fuente_operaciones,
    ROUND(
        CORR(evaluacion_desempeno, unidades)::NUMERIC,
        4
    ) AS corr_evaluacion_unidades,
    ROUND(
        CORR(evaluacion_desempeno, ingreso_bruto_fuente)::NUMERIC,
        4
    ) AS corr_evaluacion_ingreso_fuente,
    'Asociación descriptiva sin período común; no causalidad'::TEXT
        AS advertencia_analitica
FROM dw.vw_tableau_colaboradores;

COMMENT ON VIEW dw.vw_tableau_correlaciones_colaboradores IS
'Una fila de correlaciones descriptivas calculadas sobre 500 colaboradores.';

-- Una fila por tienda asignada y función. No equivale a ventas ocurridas en la
-- sucursal porque conserva por separado las operaciones en otras tiendas.
CREATE OR REPLACE VIEW dw.vw_tableau_funciones_equipo AS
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
    FROM dw.fact_ventas AS fv
    JOIN dw.dim_colaborador AS dc
        ON dc.colaborador_key = fv.colaborador_key
    GROUP BY fv.tienda_asignada_colaborador_key, dc.funcion
)
SELECT
    fe.tienda_key AS tienda_asignada_key,
    dt.nombre AS tienda_asignada,
    dt.region AS region_tienda_asignada,
    fe.funcion,
    fe.colaboradores_con_ventas,
    fe.cantidad_operaciones,
    fe.unidades,
    fe.operaciones_en_tienda_asignada,
    fe.operaciones_en_otra_tienda,
    'Tienda asignada del equipo; no tienda operativa de la venta'::TEXT
        AS advertencia_analitica
FROM funcion_equipo AS fe
JOIN dw.dim_tienda AS dt
    ON dt.tienda_key = fe.tienda_key
WHERE dt.tienda_key <> 0
  AND NOT dt.es_desconocida;

COMMENT ON VIEW dw.vw_tableau_funciones_equipo IS
'Una fila por tienda asignada y función; 20 combinaciones observadas.';

-- Una fila por sucursal real. Cada proceso se agrega antes de la unión.
CREATE OR REPLACE VIEW dw.vw_tableau_sucursales AS
WITH meses_ventas AS (
    SELECT DISTINCT
        fv.tienda_operacion_key AS tienda_key,
        DATE_TRUNC('month', fv.fecha_hora_venta)::DATE AS mes
    FROM dw.fact_ventas AS fv
),
costos_mes AS (
    SELECT
        fco.tienda_key,
        DATE_TRUNC('month', fco.fecha_hora_costo)::DATE AS mes,
        COUNT(*) AS registros_costo,
        COUNT(DISTINCT fco.tipo_costo_key) AS tipos_costo
    FROM dw.fact_costos_operativos AS fco
    GROUP BY
        fco.tienda_key,
        DATE_TRUNC('month', fco.fecha_hora_costo)::DATE
),
operacion AS (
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
        ) AS porcentaje_operaciones_online,
        MIN(fv.fecha_hora_venta)::DATE AS primera_venta,
        MAX(fv.fecha_hora_venta)::DATE AS ultima_venta
    FROM dw.fact_ventas AS fv
    JOIN dw.dim_canal AS dc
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
    FROM dw.fact_ventas AS fv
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
    FROM dw.fact_desempeno_colaborador AS fd
    GROUP BY fd.tienda_asignada_key
),
costos AS (
    SELECT
        fco.tienda_key,
        COUNT(*) AS registros_costo,
        COUNT(DISTINCT DATE_TRUNC('month', fco.fecha_hora_costo))
            AS meses_con_costos,
        SUM(fco.valor_mensual) AS valor_costos_fuente,
        MIN(fco.fecha_hora_costo)::DATE AS primer_costo,
        MAX(fco.fecha_hora_costo)::DATE AS ultimo_costo
    FROM dw.fact_costos_operativos AS fco
    GROUP BY fco.tienda_key
),
cobertura AS (
    SELECT
        mv.tienda_key,
        COUNT(*) AS meses_con_ventas,
        COUNT(*) FILTER (WHERE cm.mes IS NOT NULL)
            AS meses_con_ventas_y_costos
    FROM meses_ventas AS mv
    LEFT JOIN costos_mes AS cm
        ON cm.tienda_key = mv.tienda_key
       AND cm.mes = mv.mes
    GROUP BY mv.tienda_key
),
cobertura_costos AS (
    SELECT
        tienda_key,
        COUNT(*) FILTER (WHERE tipos_costo = 4)
            AS meses_con_cuatro_tipos,
        MIN(tipos_costo) AS minimo_tipos_por_mes,
        MAX(tipos_costo) AS maximo_tipos_por_mes
    FROM costos_mes
    GROUP BY tienda_key
)
SELECT
    dt.tienda_key,
    dt.loja_id_original,
    dt.nombre AS tienda,
    dt.region,
    dt.ciudad,
    dt.tipo AS tipo_tienda,
    o.operaciones_en_tienda,
    o.unidades_en_tienda,
    o.ingreso_bruto_fuente,
    o.unidades_promedio_operacion,
    o.porcentaje_operaciones_online,
    o.operaciones_por_colaboradores_de_otra_tienda,
    o.primera_venta,
    o.ultima_venta,
    e.operaciones_de_colaboradores_asignados,
    e.operaciones_del_equipo_en_su_tienda,
    e.operaciones_del_equipo_en_otra_tienda,
    ce.colaboradores_asignados,
    ce.horas_semanales_promedio_fuente,
    ce.evaluacion_promedio_fuente,
    ce.vendas_realizadas_fuente,
    c.registros_costo,
    c.meses_con_costos,
    c.valor_costos_fuente,
    c.primer_costo,
    c.ultimo_costo,
    cob.meses_con_ventas,
    cob.meses_con_ventas_y_costos,
    cc.meses_con_cuatro_tipos,
    cc.minimo_tipos_por_mes,
    cc.maximo_tipos_por_mes,
    (cc.meses_con_cuatro_tipos > 0) AS existe_mes_costo_completo,
    'Ventas y costos son componentes de coberturas distintas; no ratio'
        ::TEXT AS advertencia_analitica
FROM dw.dim_tienda AS dt
JOIN operacion AS o
    ON o.tienda_key = dt.tienda_key
JOIN equipo AS e
    ON e.tienda_key = dt.tienda_key
JOIN contexto_equipo AS ce
    ON ce.tienda_key = dt.tienda_key
JOIN costos AS c
    ON c.tienda_key = dt.tienda_key
JOIN cobertura AS cob
    ON cob.tienda_key = dt.tienda_key
JOIN cobertura_costos AS cc
    ON cc.tienda_key = dt.tienda_key
WHERE dt.tienda_key <> 0
  AND NOT dt.es_desconocida;

COMMENT ON VIEW dw.vw_tableau_sucursales IS
'Una fila por sucursal; ventas, equipo y costos agregados antes de la unión.';

-- Fallar la instalación si una vista pierde su granularidad esperada o si una
-- perspectiva deja de reconciliar con los hechos de origen.
DO $$
DECLARE
    resumen_filas BIGINT;
    campanias_filas BIGINT;
    campanias_desconocidas BIGINT;
    campanias_coocurrencia BIGINT;
    campanias_completas BIGINT;
    campanias_coincidentes BIGINT;
    colaboradores_filas BIGINT;
    correlaciones_filas BIGINT;
    funciones_filas BIGINT;
    sucursales_filas BIGINT;
    ventas_colaborador BIGINT;
    ventas_funcion BIGINT;
    ventas_sucursal BIGINT;
BEGIN
    SELECT COUNT(*) INTO resumen_filas
    FROM dw.vw_tableau_resumen_general;

    SELECT COUNT(*), COUNT(*) FILTER (WHERE tienda_key = 0)
    INTO campanias_filas, campanias_desconocidas
    FROM dw.vw_tableau_campanias;

    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE comparacion_temporal_completa),
        COUNT(*) FILTER (
            WHERE resultado_informado_coincide_unidades_observadas
        )
    INTO
        campanias_coocurrencia,
        campanias_completas,
        campanias_coincidentes
    FROM dw.vw_tableau_campanias_coocurrencia;

    SELECT COUNT(*), SUM(cantidad_operaciones)
    INTO colaboradores_filas, ventas_colaborador
    FROM dw.vw_tableau_colaboradores;

    SELECT COUNT(*) INTO correlaciones_filas
    FROM dw.vw_tableau_correlaciones_colaboradores;

    SELECT COUNT(*), SUM(cantidad_operaciones)
    INTO funciones_filas, ventas_funcion
    FROM dw.vw_tableau_funciones_equipo;

    SELECT COUNT(*), SUM(operaciones_en_tienda)
    INTO sucursales_filas, ventas_sucursal
    FROM dw.vw_tableau_sucursales;

    IF resumen_filas <> 1
       OR campanias_filas <> 1999
       OR campanias_desconocidas <> 1994
       OR campanias_coocurrencia <> 5
       OR campanias_completas <> 4
       OR campanias_coincidentes <> 5
       OR colaboradores_filas <> 500
       OR correlaciones_filas <> 1
       OR funciones_filas <> 20
       OR sucursales_filas <> 5
       OR ventas_colaborador <> 20000
       OR ventas_funcion <> 20000
       OR ventas_sucursal <> 20000
    THEN
        RAISE EXCEPTION
            'Falló la validación de cardinalidades de las vistas Tableau';
    END IF;
END
$$;

COMMIT;

\echo 'Vistas Tableau creadas y validadas.'
SELECT
    table_name AS vista,
    CASE table_name
        WHEN 'vw_tableau_resumen_general' THEN
            (SELECT COUNT(*) FROM dw.vw_tableau_resumen_general)
        WHEN 'vw_tableau_campanias' THEN
            (SELECT COUNT(*) FROM dw.vw_tableau_campanias)
        WHEN 'vw_tableau_campanias_coocurrencia' THEN
            (SELECT COUNT(*) FROM dw.vw_tableau_campanias_coocurrencia)
        WHEN 'vw_tableau_colaboradores' THEN
            (SELECT COUNT(*) FROM dw.vw_tableau_colaboradores)
        WHEN 'vw_tableau_correlaciones_colaboradores' THEN
            (SELECT COUNT(*) FROM dw.vw_tableau_correlaciones_colaboradores)
        WHEN 'vw_tableau_funciones_equipo' THEN
            (SELECT COUNT(*) FROM dw.vw_tableau_funciones_equipo)
        WHEN 'vw_tableau_sucursales' THEN
            (SELECT COUNT(*) FROM dw.vw_tableau_sucursales)
    END AS filas
FROM information_schema.views
WHERE table_schema = 'dw'
  AND table_name LIKE 'vw_tableau_%'
ORDER BY table_name;
