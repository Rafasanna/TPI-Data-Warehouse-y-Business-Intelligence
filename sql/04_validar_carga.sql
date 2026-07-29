\set ON_ERROR_STOP on

SET search_path TO dw, public;

-- 1. Estructura: tablas, columnas, tipos y nulabilidad exactos.
DO $$
DECLARE
    tablas_reales TEXT[];
    esperado RECORD;
    firma_real TEXT[];
BEGIN
    SELECT array_agg(table_name ORDER BY table_name)
    INTO tablas_reales
    FROM information_schema.tables
    WHERE table_schema = 'dw' AND table_type = 'BASE TABLE';

    IF tablas_reales IS DISTINCT FROM ARRAY[
        'dim_canal', 'dim_cliente', 'dim_colaborador', 'dim_fecha',
        'dim_producto', 'dim_tienda', 'dim_tipo_costo',
        'fact_campanias', 'fact_costos_operativos',
        'fact_desempeno_colaborador', 'fact_ventas'
    ] THEN
        RAISE EXCEPTION 'Las tablas de dw no coinciden con las once aprobadas';
    END IF;

    FOR esperado IN
        SELECT * FROM (VALUES
            ('dim_fecha', ARRAY[
                'fecha_key:integer:NO', 'fecha:date:NO', 'anio:smallint:NO',
                'trimestre:smallint:NO', 'mes_num:smallint:NO',
                'mes_nombre:varchar(15):NO', 'dia_mes:smallint:NO',
                'dia_semana:varchar(15):NO', 'es_fin_semana:boolean:NO'
            ]),
            ('dim_tienda', ARRAY[
                'tienda_key:bigint:NO', 'loja_id_original:bigint:YES',
                'nombre:varchar(255):NO', 'region:varchar(100):NO',
                'ciudad:varchar(150):NO', 'tipo:varchar(50):NO',
                'es_desconocida:boolean:NO'
            ]),
            ('dim_producto', ARRAY[
                'producto_key:bigint:NO', 'produto_id_original:bigint:YES',
                'nombre:varchar(255):NO', 'categoria:varchar(100):NO',
                'color:varchar(50):NO', 'descripcion:text:NO',
                'tamanio:varchar(20):NO', 'precio_lista:numeric(14,2):NO',
                'costo_adquisicion:numeric(14,2):NO', 'imagen:text:NO',
                'moneda_precio_costo_confirmada:boolean:NO',
                'es_desconocido:boolean:NO'
            ]),
            ('dim_cliente', ARRAY[
                'cliente_key:bigint:NO', 'cliente_id_original:bigint:YES',
                'nombre:varchar(255):NO', 'edad:smallint:NO',
                'genero:varchar(20):NO', 'ciudad:varchar(150):NO',
                'canal_compra_fuente:varchar(50):NO',
                'total_compras_fuente:numeric(14,2):NO', 'imagen:text:NO',
                'moneda_total_compras_confirmada:boolean:NO',
                'periodo_total_compras_conocido:boolean:NO',
                'es_desconocido:boolean:NO'
            ]),
            ('dim_colaborador', ARRAY[
                'colaborador_key:bigint:NO',
                'colaborador_id_original:bigint:YES',
                'loja_id_asignada_original:bigint:YES',
                'nombre:varchar(255):NO', 'funcion:varchar(100):NO',
                'naturalidad:varchar(150):NO', 'imagen:text:NO',
                'es_desconocido:boolean:NO'
            ]),
            ('dim_canal', ARRAY[
                'canal_key:bigint:NO', 'nombre_canal:varchar(100):NO',
                'tipo_canal:varchar(20):NO', 'es_desconocido:boolean:NO'
            ]),
            ('dim_tipo_costo', ARRAY[
                'tipo_costo_key:bigint:NO',
                'tipo_costo_original:varchar(100):YES',
                'es_desconocido:boolean:NO'
            ]),
            ('fact_ventas', ARRAY[
                'venta_key:bigint:NO', 'fuente_origen:varchar(40):NO',
                'venda_id_original:bigint:NO', 'fecha_key:integer:NO',
                'fecha_hora_venta:timestamp:NO',
                'tienda_operacion_key:bigint:NO',
                'loja_id_operacion_original:bigint:NO',
                'tienda_asignada_colaborador_key:bigint:NO',
                'producto_key:bigint:NO', 'cliente_key:bigint:NO',
                'colaborador_key:bigint:NO', 'canal_key:bigint:NO',
                'quantidade:integer:NO', 'preco_unitario:numeric(14,2):NO',
                'ingreso_bruto:numeric(18,2):NO',
                'es_tienda_operacion_valida:boolean:NO',
                'es_tienda_asignada_valida:boolean:NO',
                'es_producto_valido:boolean:NO',
                'es_cliente_valido:boolean:NO',
                'es_colaborador_valido:boolean:NO',
                'es_tienda_colaborador_coincidente:boolean:NO',
                'es_id_venta_compartido_entre_fuentes:boolean:NO',
                'moneda_precio_confirmada:boolean:NO'
            ]),
            ('fact_campanias', ARRAY[
                'campania_hecho_key:bigint:NO',
                'campanha_id_original:bigint:NO',
                'nombre_campania:varchar(255):NO',
                'fecha_inicio_key:integer:NO', 'fecha_fin_key:integer:NO',
                'fecha_hora_inicio:timestamp:NO',
                'fecha_hora_fin:timestamp:NO', 'tienda_key:bigint:NO',
                'loja_id_original:bigint:NO', 'canal_key:bigint:NO',
                'investimento:numeric(14,2):NO', 'vendas_geradas:bigint:NO',
                'duracion_dias:integer:NO', 'es_tienda_valida:boolean:NO',
                'es_campania_sin_ventas:boolean:NO',
                'unidad_vendas_geradas_conocida:boolean:NO',
                'moneda_investimento_confirmada:boolean:NO',
                'atribucion_campania_disponible:boolean:NO'
            ]),
            ('fact_costos_operativos', ARRAY[
                'costo_operativo_key:bigint:NO',
                'custo_id_original:bigint:NO', 'fecha_key:integer:NO',
                'fecha_hora_costo:timestamp:NO', 'tienda_key:bigint:NO',
                'loja_id_original:bigint:NO', 'tipo_costo_key:bigint:NO',
                'valor_mensual:numeric(14,2):NO',
                'es_tienda_valida:boolean:NO',
                'moneda_valor_confirmada:boolean:NO',
                'cobertura_temporal_confirmada:boolean:NO'
            ]),
            ('fact_desempeno_colaborador', ARRAY[
                'desempeno_key:bigint:NO', 'colaborador_key:bigint:NO',
                'colaborador_id_original:bigint:NO',
                'tienda_asignada_key:bigint:NO',
                'loja_id_original:bigint:NO',
                'horas_trabajadas_semanales:integer:NO',
                'evaluacion_desempeno:numeric(4,2):NO',
                'vendas_realizadas_fuente:integer:NO',
                'es_tienda_asignada_valida:boolean:NO',
                'periodo_referencia_conocido:boolean:NO',
                'es_vendas_realizadas_reconciliada:boolean:NO'
            ])
        ) AS contrato(tabla, firma)
    LOOP
        SELECT array_agg(
            column_name || ':' ||
            CASE
                WHEN data_type = 'character varying'
                    THEN 'varchar(' || character_maximum_length || ')'
                WHEN data_type = 'numeric'
                    THEN 'numeric(' || numeric_precision || ',' ||
                        numeric_scale || ')'
                WHEN data_type = 'timestamp without time zone'
                    THEN 'timestamp'
                ELSE data_type
            END || ':' || is_nullable
            ORDER BY ordinal_position
        )
        INTO firma_real
        FROM information_schema.columns
        WHERE table_schema = 'dw' AND table_name = esperado.tabla;

        IF firma_real IS DISTINCT FROM esperado.firma THEN
            RAISE EXCEPTION
                'Contrato de columnas diferente en %. Esperado %, real %',
                esperado.tabla, esperado.firma, firma_real;
        END IF;
    END LOOP;
END $$;

-- 2. Restricciones físicas y ausencia de relaciones inventadas.
DO $$
DECLARE
    cantidad INTEGER;
BEGIN
    SELECT count(*) INTO cantidad
    FROM pg_constraint c
    JOIN pg_namespace n ON n.oid = c.connamespace
    WHERE n.nspname = 'dw' AND c.contype = 'p';
    IF cantidad <> 11 THEN
        RAISE EXCEPTION 'Se esperaban 11 claves primarias y hay %', cantidad;
    END IF;

    SELECT count(*) INTO cantidad
    FROM pg_constraint c
    JOIN pg_namespace n ON n.oid = c.connamespace
    WHERE n.nspname = 'dw' AND c.contype = 'u';
    IF cantidad <> 12 THEN
        RAISE EXCEPTION 'Se esperaban 12 restricciones únicas y hay %', cantidad;
    END IF;

    SELECT count(*) INTO cantidad
    FROM pg_constraint c
    JOIN pg_namespace n ON n.oid = c.connamespace
    WHERE n.nspname = 'dw' AND c.contype = 'f';
    IF cantidad <> 16 THEN
        RAISE EXCEPTION 'Se esperaban 16 claves foráneas y hay %', cantidad;
    END IF;

    SELECT count(*) INTO cantidad
    FROM information_schema.columns
    WHERE table_schema = 'dw'
      AND table_name = 'fact_desempeno_colaborador'
      AND column_name LIKE '%fecha%';
    IF cantidad <> 0 THEN
        RAISE EXCEPTION 'Desempeño contiene una fecha no aprobada';
    END IF;

    SELECT count(*) INTO cantidad
    FROM information_schema.columns
    WHERE table_schema = 'dw'
      AND table_name = 'fact_ventas'
      AND column_name LIKE '%camp%';
    IF cantidad <> 0 THEN
        RAISE EXCEPTION 'Ventas contiene una columna de campaña no aprobada';
    END IF;

    SELECT count(*) INTO cantidad
    FROM pg_constraint c
    JOIN pg_class origen ON origen.oid = c.conrelid
    JOIN pg_class destino ON destino.oid = c.confrelid
    JOIN pg_namespace n ON n.oid = c.connamespace
    WHERE n.nspname = 'dw'
      AND c.contype = 'f'
      AND (
          (origen.relname = 'fact_ventas'
              AND destino.relname = 'fact_campanias')
          OR
          (origen.relname = 'fact_campanias'
              AND destino.relname = 'fact_ventas')
      );
    IF cantidad <> 0 THEN
        RAISE EXCEPTION 'Existe una relación no aprobada entre ventas y campañas';
    END IF;
END $$;

-- 3. Cantidades exactas de los CSV aprobados.
DO $$
DECLARE
    esperado RECORD;
    cantidad BIGINT;
BEGIN
    FOR esperado IN
        SELECT * FROM (VALUES
            ('dim_fecha', 4091::BIGINT),
            ('dim_tienda', 6::BIGINT),
            ('dim_producto', 1001::BIGINT),
            ('dim_cliente', 1001::BIGINT),
            ('dim_colaborador', 501::BIGINT),
            ('dim_canal', 8::BIGINT),
            ('dim_tipo_costo', 5::BIGINT),
            ('fact_ventas', 20000::BIGINT),
            ('fact_campanias', 1999::BIGINT),
            ('fact_costos_operativos', 100::BIGINT),
            ('fact_desempeno_colaborador', 500::BIGINT)
        ) AS cantidades(tabla, filas)
    LOOP
        EXECUTE format('SELECT count(*) FROM dw.%I', esperado.tabla)
        INTO cantidad;
        IF cantidad <> esperado.filas THEN
            RAISE EXCEPTION
                'Cantidad incorrecta en %: esperada %, real %',
                esperado.tabla, esperado.filas, cantidad;
        END IF;
    END LOOP;
END $$;

-- 4. Integridad de PK, identificadores y FK.
DO $$
DECLARE
    esperado RECORD;
    nulos BIGINT;
    duplicados BIGINT;
    huerfanos BIGINT;
BEGIN
    FOR esperado IN
        SELECT * FROM (VALUES
            ('dim_fecha', 'fecha_key'),
            ('dim_tienda', 'tienda_key'),
            ('dim_producto', 'producto_key'),
            ('dim_cliente', 'cliente_key'),
            ('dim_colaborador', 'colaborador_key'),
            ('dim_canal', 'canal_key'),
            ('dim_tipo_costo', 'tipo_costo_key'),
            ('fact_ventas', 'venta_key'),
            ('fact_campanias', 'campania_hecho_key'),
            ('fact_costos_operativos', 'costo_operativo_key'),
            ('fact_desempeno_colaborador', 'desempeno_key')
        ) AS claves(tabla, columna)
    LOOP
        EXECUTE format(
            'SELECT count(*) - count(%1$I), ' ||
            'count(%1$I) - count(DISTINCT %1$I) FROM dw.%2$I',
            esperado.columna, esperado.tabla
        ) INTO nulos, duplicados;
        IF nulos <> 0 OR duplicados <> 0 THEN
            RAISE EXCEPTION
                'PK inválida en %: nulos %, duplicados %',
                esperado.tabla, nulos, duplicados;
        END IF;
    END LOOP;

    FOR esperado IN
        SELECT * FROM (VALUES
            ('fact_ventas', 'venda_id_original'),
            ('fact_campanias', 'campanha_id_original'),
            ('fact_costos_operativos', 'custo_id_original'),
            ('fact_desempeno_colaborador', 'colaborador_id_original')
        ) AS naturales(tabla, columna)
    LOOP
        EXECUTE format(
            'SELECT count(*) - count(%1$I), ' ||
            'count(%1$I) - count(DISTINCT %1$I) FROM dw.%2$I',
            esperado.columna, esperado.tabla
        ) INTO nulos, duplicados;
        IF nulos <> 0 OR duplicados <> 0 THEN
            RAISE EXCEPTION
                'Identificador original inválido en %: nulos %, duplicados %',
                esperado.tabla, nulos, duplicados;
        END IF;
    END LOOP;

    SELECT sum(cantidad) INTO huerfanos
    FROM (
        SELECT count(*) AS cantidad FROM fact_ventas f
            LEFT JOIN dim_fecha d ON d.fecha_key = f.fecha_key
            WHERE d.fecha_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_ventas f
            LEFT JOIN dim_tienda d
                ON d.tienda_key = f.tienda_operacion_key
            WHERE d.tienda_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_ventas f
            LEFT JOIN dim_tienda d
                ON d.tienda_key = f.tienda_asignada_colaborador_key
            WHERE d.tienda_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_ventas f
            LEFT JOIN dim_producto d ON d.producto_key = f.producto_key
            WHERE d.producto_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_ventas f
            LEFT JOIN dim_cliente d ON d.cliente_key = f.cliente_key
            WHERE d.cliente_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_ventas f
            LEFT JOIN dim_colaborador d
                ON d.colaborador_key = f.colaborador_key
            WHERE d.colaborador_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_ventas f
            LEFT JOIN dim_canal d ON d.canal_key = f.canal_key
            WHERE d.canal_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_campanias f
            LEFT JOIN dim_fecha d ON d.fecha_key = f.fecha_inicio_key
            WHERE d.fecha_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_campanias f
            LEFT JOIN dim_fecha d ON d.fecha_key = f.fecha_fin_key
            WHERE d.fecha_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_campanias f
            LEFT JOIN dim_tienda d ON d.tienda_key = f.tienda_key
            WHERE d.tienda_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_campanias f
            LEFT JOIN dim_canal d ON d.canal_key = f.canal_key
            WHERE d.canal_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_costos_operativos f
            LEFT JOIN dim_fecha d ON d.fecha_key = f.fecha_key
            WHERE d.fecha_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_costos_operativos f
            LEFT JOIN dim_tienda d ON d.tienda_key = f.tienda_key
            WHERE d.tienda_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_costos_operativos f
            LEFT JOIN dim_tipo_costo d
                ON d.tipo_costo_key = f.tipo_costo_key
            WHERE d.tipo_costo_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_desempeno_colaborador f
            LEFT JOIN dim_colaborador d
                ON d.colaborador_key = f.colaborador_key
            WHERE d.colaborador_key IS NULL
        UNION ALL
        SELECT count(*) FROM fact_desempeno_colaborador f
            LEFT JOIN dim_tienda d
                ON d.tienda_key = f.tienda_asignada_key
            WHERE d.tienda_key IS NULL
    ) AS controles_fk;

    IF huerfanos <> 0 THEN
        RAISE EXCEPTION 'Se encontraron % claves foráneas huérfanas', huerfanos;
    END IF;
END $$;

-- 5. Filas desconocidas y hallazgos conservados.
DO $$
BEGIN
    IF (SELECT count(*) FROM dim_tienda
        WHERE tienda_key = 0 AND es_desconocida) <> 1
    OR (SELECT count(*) FROM dim_producto
        WHERE producto_key = 0 AND es_desconocido) <> 1
    OR (SELECT count(*) FROM dim_cliente
        WHERE cliente_key = 0 AND es_desconocido) <> 1
    OR (SELECT count(*) FROM dim_colaborador
        WHERE colaborador_key = 0 AND es_desconocido) <> 1
    OR (SELECT count(*) FROM dim_canal
        WHERE canal_key = 0 AND es_desconocido) <> 1
    OR (SELECT count(*) FROM dim_tipo_costo
        WHERE tipo_costo_key = 0 AND es_desconocido) <> 1
    THEN
        RAISE EXCEPTION 'Falta una fila Desconocido o está duplicada';
    END IF;

    IF (SELECT count(*) FROM fact_campanias WHERE tienda_key = 0) <> 1994
    OR (SELECT count(*) FROM fact_campanias
        WHERE vendas_geradas = 0 AND es_campania_sin_ventas) <> 1994
    OR (SELECT count(*) FROM fact_ventas
        WHERE NOT es_tienda_colaborador_coincidente) <> 16018
    OR (SELECT count(*) FROM fact_ventas
        WHERE es_tienda_colaborador_coincidente) <> 3982
    OR (SELECT count(*) FROM fact_ventas
        WHERE es_id_venta_compartido_entre_fuentes) <> 10000
    THEN
        RAISE EXCEPTION 'No se conservaron los hallazgos cuantificados';
    END IF;
END $$;

-- 6. Controles numéricos calculados directamente sobre los once CSV.
DO $$
BEGIN
    IF NOT (SELECT
        count(*) = 4091 AND min(fecha_key) = 20140101
        AND max(fecha_key) = 20251218 AND sum(fecha_key) = 82605131185
        FROM dim_fecha) THEN
        RAISE EXCEPTION 'Control numérico falló en dim_fecha';
    END IF;

    IF NOT (SELECT
        count(*) = 6 AND min(tienda_key) = 0
        AND max(tienda_key) = 5 AND sum(tienda_key) = 15
        FROM dim_tienda) THEN
        RAISE EXCEPTION 'Control numérico falló en dim_tienda';
    END IF;

    IF NOT (SELECT
        count(*) = 1001 AND min(producto_key) = 0
        AND max(producto_key) = 1000 AND sum(producto_key) = 500500
        AND sum(precio_lista) = 60213.67
        AND sum(costo_adquisicion) = 30211.60
        FROM dim_producto) THEN
        RAISE EXCEPTION 'Control numérico falló en dim_producto';
    END IF;

    IF NOT (SELECT
        count(*) = 1001 AND min(cliente_key) = 0
        AND max(cliente_key) = 1000 AND sum(cliente_key) = 500500
        AND sum(edad) = 44519
        AND sum(total_compras_fuente) = 548812.59
        FROM dim_cliente) THEN
        RAISE EXCEPTION 'Control numérico falló en dim_cliente';
    END IF;

    IF NOT (SELECT
        count(*) = 501 AND min(colaborador_key) = 0
        AND max(colaborador_key) = 500 AND sum(colaborador_key) = 125250
        FROM dim_colaborador) THEN
        RAISE EXCEPTION 'Control numérico falló en dim_colaborador';
    END IF;

    IF NOT (SELECT
        count(*) = 8 AND min(canal_key) = 0
        AND max(canal_key) = 7 AND sum(canal_key) = 28
        FROM dim_canal) THEN
        RAISE EXCEPTION 'Control numérico falló en dim_canal';
    END IF;

    IF NOT (SELECT
        count(*) = 5 AND min(tipo_costo_key) = 0
        AND max(tipo_costo_key) = 4 AND sum(tipo_costo_key) = 10
        FROM dim_tipo_costo) THEN
        RAISE EXCEPTION 'Control numérico falló en dim_tipo_costo';
    END IF;

    IF NOT (SELECT
        count(*) = 20000 AND min(venta_key) = 1
        AND max(venta_key) = 20000 AND sum(venta_key) = 200010000
        AND min(venda_id_original) = 1 AND max(venda_id_original) = 20000
        AND sum(venda_id_original) = 200010000
        AND sum(quantidade) = 1009021
        AND sum(preco_unitario) = 10020133.05
        AND sum(ingreso_bruto) = 505159249.56
        FROM fact_ventas) THEN
        RAISE EXCEPTION 'Control numérico falló en fact_ventas';
    END IF;

    IF NOT (SELECT
        count(*) = 1999 AND min(campania_hecho_key) = 1
        AND max(campania_hecho_key) = 1999
        AND sum(campania_hecho_key) = 1999000
        AND min(campanha_id_original) = 1
        AND max(campanha_id_original) = 1999
        AND sum(campanha_id_original) = 1999000
        AND sum(investimento) = 1175996.46
        AND sum(vendas_geradas) = 45370
        AND sum(duracion_dias) = 379217
        FROM fact_campanias) THEN
        RAISE EXCEPTION 'Control numérico falló en fact_campanias';
    END IF;

    IF NOT (SELECT
        count(*) = 100 AND min(costo_operativo_key) = 1
        AND max(costo_operativo_key) = 100
        AND sum(costo_operativo_key) = 5050
        AND min(custo_id_original) = 1 AND max(custo_id_original) = 100
        AND sum(custo_id_original) = 5050
        AND sum(valor_mensual) = 483621.88
        FROM fact_costos_operativos) THEN
        RAISE EXCEPTION 'Control numérico falló en fact_costos_operativos';
    END IF;

    IF NOT (SELECT
        count(*) = 500 AND min(desempeno_key) = 1
        AND max(desempeno_key) = 500 AND sum(desempeno_key) = 125250
        AND min(colaborador_id_original) = 1
        AND max(colaborador_id_original) = 500
        AND sum(colaborador_id_original) = 125250
        AND sum(horas_trabajadas_semanales) = 15094
        AND sum(evaluacion_desempeno) = 1509.96
        AND sum(vendas_realizadas_fuente) = 51501
        FROM fact_desempeno_colaborador) THEN
        RAISE EXCEPTION
            'Control numérico falló en fact_desempeno_colaborador';
    END IF;
END $$;

\echo 'VALIDACIÓN POSTGRESQL: OK'

SELECT 'dim_fecha' AS tabla, count(*) AS filas FROM dim_fecha
UNION ALL SELECT 'dim_tienda', count(*) FROM dim_tienda
UNION ALL SELECT 'dim_producto', count(*) FROM dim_producto
UNION ALL SELECT 'dim_cliente', count(*) FROM dim_cliente
UNION ALL SELECT 'dim_colaborador', count(*) FROM dim_colaborador
UNION ALL SELECT 'dim_canal', count(*) FROM dim_canal
UNION ALL SELECT 'dim_tipo_costo', count(*) FROM dim_tipo_costo
UNION ALL SELECT 'fact_ventas', count(*) FROM fact_ventas
UNION ALL SELECT 'fact_campanias', count(*) FROM fact_campanias
UNION ALL SELECT 'fact_costos_operativos', count(*) FROM fact_costos_operativos
UNION ALL SELECT
    'fact_desempeno_colaborador', count(*) FROM fact_desempeno_colaborador
ORDER BY tabla;
