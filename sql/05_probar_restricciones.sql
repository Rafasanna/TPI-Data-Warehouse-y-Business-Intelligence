\set ON_ERROR_STOP on

SET search_path TO dw, public;

-- Todas las pruebas se ejecutan dentro de una transacción que se revierte.
BEGIN;

DO $$
BEGIN
    -- 1. La PK duplicada debe rechazarse.
    BEGIN
        INSERT INTO dim_fecha
        SELECT * FROM dim_fecha WHERE fecha_key = 20140101;
        RAISE EXCEPTION 'La PK duplicada fue aceptada';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'PK duplicada rechazada correctamente';
    END;

    -- 2. Una FK inexistente en un hecho debe rechazarse.
    BEGIN
        INSERT INTO fact_ventas (
            venta_key, fuente_origen, venda_id_original, fecha_key,
            fecha_hora_venta, tienda_operacion_key,
            loja_id_operacion_original, tienda_asignada_colaborador_key,
            producto_key, cliente_key, colaborador_key, canal_key,
            quantidade, preco_unitario, ingreso_bruto,
            es_tienda_operacion_valida, es_tienda_asignada_valida,
            es_producto_valido, es_cliente_valido, es_colaborador_valido,
            es_tienda_colaborador_coincidente,
            es_id_venta_compartido_entre_fuentes,
            moneda_precio_confirmada
        )
        SELECT
            999999, fuente_origen, 999999, -1,
            fecha_hora_venta, tienda_operacion_key,
            loja_id_operacion_original, tienda_asignada_colaborador_key,
            producto_key, cliente_key, colaborador_key, canal_key,
            quantidade, preco_unitario, ingreso_bruto,
            es_tienda_operacion_valida, es_tienda_asignada_valida,
            es_producto_valido, es_cliente_valido, es_colaborador_valido,
            es_tienda_colaborador_coincidente,
            es_id_venta_compartido_entre_fuentes,
            moneda_precio_confirmada
        FROM fact_ventas
        WHERE venta_key = 1;
        RAISE EXCEPTION 'La FK inexistente fue aceptada';
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'FK inexistente rechazada correctamente';
    END;

    -- 3. Una clave natural duplicada debe rechazarse.
    BEGIN
        INSERT INTO dim_tienda (
            tienda_key, loja_id_original, nombre, region, ciudad, tipo,
            es_desconocida
        )
        SELECT
            999999, loja_id_original, nombre, region, ciudad, tipo,
            es_desconocida
        FROM dim_tienda
        WHERE tienda_key = 1;
        RAISE EXCEPTION 'La clave natural duplicada fue aceptada';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'Clave natural duplicada rechazada correctamente';
    END;
END $$;

ROLLBACK;

\echo 'PRUEBAS DE RESTRICCIONES: OK; transacción revertida'
