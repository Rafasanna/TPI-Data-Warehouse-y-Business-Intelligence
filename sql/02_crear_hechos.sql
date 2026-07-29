\set ON_ERROR_STOP on

SET search_path TO dw, public;

BEGIN;

CREATE TABLE fact_ventas (
    venta_key BIGINT NOT NULL,
    fuente_origen VARCHAR(40) NOT NULL,
    venda_id_original BIGINT NOT NULL,
    fecha_key INTEGER NOT NULL,
    fecha_hora_venta TIMESTAMP WITHOUT TIME ZONE NOT NULL,
    tienda_operacion_key BIGINT NOT NULL,
    loja_id_operacion_original BIGINT NOT NULL,
    tienda_asignada_colaborador_key BIGINT NOT NULL,
    producto_key BIGINT NOT NULL,
    cliente_key BIGINT NOT NULL,
    colaborador_key BIGINT NOT NULL,
    canal_key BIGINT NOT NULL,
    quantidade INTEGER NOT NULL,
    preco_unitario NUMERIC(14,2) NOT NULL,
    ingreso_bruto NUMERIC(18,2) NOT NULL,
    es_tienda_operacion_valida BOOLEAN NOT NULL,
    es_tienda_asignada_valida BOOLEAN NOT NULL,
    es_producto_valido BOOLEAN NOT NULL,
    es_cliente_valido BOOLEAN NOT NULL,
    es_colaborador_valido BOOLEAN NOT NULL,
    es_tienda_colaborador_coincidente BOOLEAN NOT NULL,
    es_id_venta_compartido_entre_fuentes BOOLEAN NOT NULL,
    moneda_precio_confirmada BOOLEAN NOT NULL,
    CONSTRAINT pk_fact_ventas PRIMARY KEY (venta_key),
    CONSTRAINT uq_fact_ventas_id_original UNIQUE (venda_id_original),
    CONSTRAINT fk_fact_ventas_fecha
        FOREIGN KEY (fecha_key) REFERENCES dim_fecha (fecha_key),
    CONSTRAINT fk_fact_ventas_tienda_operacion
        FOREIGN KEY (tienda_operacion_key) REFERENCES dim_tienda (tienda_key),
    CONSTRAINT fk_fact_ventas_tienda_asignada
        FOREIGN KEY (tienda_asignada_colaborador_key)
        REFERENCES dim_tienda (tienda_key),
    CONSTRAINT fk_fact_ventas_producto
        FOREIGN KEY (producto_key) REFERENCES dim_producto (producto_key),
    CONSTRAINT fk_fact_ventas_cliente
        FOREIGN KEY (cliente_key) REFERENCES dim_cliente (cliente_key),
    CONSTRAINT fk_fact_ventas_colaborador
        FOREIGN KEY (colaborador_key)
        REFERENCES dim_colaborador (colaborador_key),
    CONSTRAINT fk_fact_ventas_canal
        FOREIGN KEY (canal_key) REFERENCES dim_canal (canal_key),
    CONSTRAINT ck_fact_ventas_key_positiva CHECK (venta_key > 0),
    CONSTRAINT ck_fact_ventas_fuente CHECK (fuente_origen = 'Vendas.csv'),
    CONSTRAINT ck_fact_ventas_tienda_operacion_valida CHECK (
        es_tienda_operacion_valida = (tienda_operacion_key <> 0)
    ),
    CONSTRAINT ck_fact_ventas_tienda_asignada_valida CHECK (
        es_tienda_asignada_valida = (tienda_asignada_colaborador_key <> 0)
    ),
    CONSTRAINT ck_fact_ventas_producto_valido CHECK (
        es_producto_valido = (producto_key <> 0)
    ),
    CONSTRAINT ck_fact_ventas_cliente_valido CHECK (
        es_cliente_valido = (cliente_key <> 0)
    ),
    CONSTRAINT ck_fact_ventas_colaborador_valido CHECK (
        es_colaborador_valido = (colaborador_key <> 0)
    ),
    CONSTRAINT ck_fact_ventas_tienda_coincidente CHECK (
        es_tienda_colaborador_coincidente = (
            tienda_operacion_key = tienda_asignada_colaborador_key
            AND colaborador_key <> 0
        )
    )
);

CREATE TABLE fact_campanias (
    campania_hecho_key BIGINT NOT NULL,
    campanha_id_original BIGINT NOT NULL,
    nombre_campania VARCHAR(255) NOT NULL,
    fecha_inicio_key INTEGER NOT NULL,
    fecha_fin_key INTEGER NOT NULL,
    fecha_hora_inicio TIMESTAMP WITHOUT TIME ZONE NOT NULL,
    fecha_hora_fin TIMESTAMP WITHOUT TIME ZONE NOT NULL,
    tienda_key BIGINT NOT NULL,
    loja_id_original BIGINT NOT NULL,
    canal_key BIGINT NOT NULL,
    investimento NUMERIC(14,2) NOT NULL,
    vendas_geradas BIGINT NOT NULL,
    duracion_dias INTEGER NOT NULL,
    es_tienda_valida BOOLEAN NOT NULL,
    es_campania_sin_ventas BOOLEAN NOT NULL,
    unidad_vendas_geradas_conocida BOOLEAN NOT NULL,
    moneda_investimento_confirmada BOOLEAN NOT NULL,
    atribucion_campania_disponible BOOLEAN NOT NULL,
    CONSTRAINT pk_fact_campanias PRIMARY KEY (campania_hecho_key),
    CONSTRAINT uq_fact_campanias_id_original UNIQUE (campanha_id_original),
    CONSTRAINT fk_fact_campanias_fecha_inicio
        FOREIGN KEY (fecha_inicio_key) REFERENCES dim_fecha (fecha_key),
    CONSTRAINT fk_fact_campanias_fecha_fin
        FOREIGN KEY (fecha_fin_key) REFERENCES dim_fecha (fecha_key),
    CONSTRAINT fk_fact_campanias_tienda
        FOREIGN KEY (tienda_key) REFERENCES dim_tienda (tienda_key),
    CONSTRAINT fk_fact_campanias_canal
        FOREIGN KEY (canal_key) REFERENCES dim_canal (canal_key),
    CONSTRAINT ck_fact_campanias_key_positiva CHECK (campania_hecho_key > 0),
    CONSTRAINT ck_fact_campanias_duracion CHECK (duracion_dias >= 0),
    CONSTRAINT ck_fact_campanias_tienda_valida CHECK (
        es_tienda_valida = (tienda_key <> 0)
    ),
    CONSTRAINT ck_fact_campanias_sin_ventas CHECK (
        es_campania_sin_ventas = (vendas_geradas = 0)
    )
);

CREATE TABLE fact_costos_operativos (
    costo_operativo_key BIGINT NOT NULL,
    custo_id_original BIGINT NOT NULL,
    fecha_key INTEGER NOT NULL,
    fecha_hora_costo TIMESTAMP WITHOUT TIME ZONE NOT NULL,
    tienda_key BIGINT NOT NULL,
    loja_id_original BIGINT NOT NULL,
    tipo_costo_key BIGINT NOT NULL,
    valor_mensual NUMERIC(14,2) NOT NULL,
    es_tienda_valida BOOLEAN NOT NULL,
    moneda_valor_confirmada BOOLEAN NOT NULL,
    cobertura_temporal_confirmada BOOLEAN NOT NULL,
    CONSTRAINT pk_fact_costos_operativos PRIMARY KEY (costo_operativo_key),
    CONSTRAINT uq_fact_costos_id_original UNIQUE (custo_id_original),
    CONSTRAINT fk_fact_costos_fecha
        FOREIGN KEY (fecha_key) REFERENCES dim_fecha (fecha_key),
    CONSTRAINT fk_fact_costos_tienda
        FOREIGN KEY (tienda_key) REFERENCES dim_tienda (tienda_key),
    CONSTRAINT fk_fact_costos_tipo
        FOREIGN KEY (tipo_costo_key)
        REFERENCES dim_tipo_costo (tipo_costo_key),
    CONSTRAINT ck_fact_costos_key_positiva CHECK (costo_operativo_key > 0),
    CONSTRAINT ck_fact_costos_tienda_valida CHECK (
        es_tienda_valida = (tienda_key <> 0)
    )
);

CREATE TABLE fact_desempeno_colaborador (
    desempeno_key BIGINT NOT NULL,
    colaborador_key BIGINT NOT NULL,
    colaborador_id_original BIGINT NOT NULL,
    tienda_asignada_key BIGINT NOT NULL,
    loja_id_original BIGINT NOT NULL,
    horas_trabajadas_semanales INTEGER NOT NULL,
    evaluacion_desempeno NUMERIC(4,2) NOT NULL,
    vendas_realizadas_fuente INTEGER NOT NULL,
    es_tienda_asignada_valida BOOLEAN NOT NULL,
    periodo_referencia_conocido BOOLEAN NOT NULL,
    es_vendas_realizadas_reconciliada BOOLEAN NOT NULL,
    CONSTRAINT pk_fact_desempeno PRIMARY KEY (desempeno_key),
    CONSTRAINT uq_fact_desempeno_id_original UNIQUE (colaborador_id_original),
    CONSTRAINT uq_fact_desempeno_colaborador UNIQUE (colaborador_key),
    CONSTRAINT fk_fact_desempeno_colaborador
        FOREIGN KEY (colaborador_key)
        REFERENCES dim_colaborador (colaborador_key),
    CONSTRAINT fk_fact_desempeno_tienda
        FOREIGN KEY (tienda_asignada_key) REFERENCES dim_tienda (tienda_key),
    CONSTRAINT ck_fact_desempeno_key_positiva CHECK (desempeno_key > 0),
    CONSTRAINT ck_fact_desempeno_tienda_valida CHECK (
        es_tienda_asignada_valida = (tienda_asignada_key <> 0)
    )
);

COMMIT;
