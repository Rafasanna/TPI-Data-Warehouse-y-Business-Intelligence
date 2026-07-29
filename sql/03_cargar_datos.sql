\set ON_ERROR_STOP on

SET search_path TO dw, public;
SET client_encoding TO 'UTF8';

BEGIN;

-- Primero se cargan las siete dimensiones.
\copy dim_fecha (fecha_key, fecha, anio, trimestre, mes_num, mes_nombre, dia_mes, dia_semana, es_fin_semana) FROM '/data/clean/Dim_Fecha.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8', NULL '')
\copy dim_tienda (tienda_key, loja_id_original, nombre, region, ciudad, tipo, es_desconocida) FROM '/data/clean/Dim_Tienda.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8', NULL '')
\copy dim_producto (producto_key, produto_id_original, nombre, categoria, color, descripcion, tamanio, precio_lista, costo_adquisicion, imagen, moneda_precio_costo_confirmada, es_desconocido) FROM '/data/clean/Dim_Producto.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8', NULL '')
\copy dim_cliente (cliente_key, cliente_id_original, nombre, edad, genero, ciudad, canal_compra_fuente, total_compras_fuente, imagen, moneda_total_compras_confirmada, periodo_total_compras_conocido, es_desconocido) FROM '/data/clean/Dim_Cliente.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8', NULL '')
\copy dim_colaborador (colaborador_key, colaborador_id_original, loja_id_asignada_original, nombre, funcion, naturalidad, imagen, es_desconocido) FROM '/data/clean/Dim_Colaborador.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8', NULL '')
\copy dim_canal (canal_key, nombre_canal, tipo_canal, es_desconocido) FROM '/data/clean/Dim_Canal.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8', NULL '')
\copy dim_tipo_costo (tipo_costo_key, tipo_costo_original, es_desconocido) FROM '/data/clean/Dim_Tipo_Costo.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8', NULL '')

-- Después se cargan los cuatro hechos.
\copy fact_ventas (venta_key, fuente_origen, venda_id_original, fecha_key, fecha_hora_venta, tienda_operacion_key, loja_id_operacion_original, tienda_asignada_colaborador_key, producto_key, cliente_key, colaborador_key, canal_key, quantidade, preco_unitario, ingreso_bruto, es_tienda_operacion_valida, es_tienda_asignada_valida, es_producto_valido, es_cliente_valido, es_colaborador_valido, es_tienda_colaborador_coincidente, es_id_venta_compartido_entre_fuentes, moneda_precio_confirmada) FROM '/data/clean/Fact_Ventas.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8', NULL '')
\copy fact_campanias (campania_hecho_key, campanha_id_original, nombre_campania, fecha_inicio_key, fecha_fin_key, fecha_hora_inicio, fecha_hora_fin, tienda_key, loja_id_original, canal_key, investimento, vendas_geradas, duracion_dias, es_tienda_valida, es_campania_sin_ventas, unidad_vendas_geradas_conocida, moneda_investimento_confirmada, atribucion_campania_disponible) FROM '/data/clean/Fact_Campanias.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8', NULL '')
\copy fact_costos_operativos (costo_operativo_key, custo_id_original, fecha_key, fecha_hora_costo, tienda_key, loja_id_original, tipo_costo_key, valor_mensual, es_tienda_valida, moneda_valor_confirmada, cobertura_temporal_confirmada) FROM '/data/clean/Fact_Costos_Operativos.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8', NULL '')
\copy fact_desempeno_colaborador (desempeno_key, colaborador_key, colaborador_id_original, tienda_asignada_key, loja_id_original, horas_trabajadas_semanales, evaluacion_desempeno, vendas_realizadas_fuente, es_tienda_asignada_valida, periodo_referencia_conocido, es_vendas_realizadas_reconciliada) FROM '/data/clean/Fact_Desempeno_Colaborador.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8', NULL '')

COMMIT;
