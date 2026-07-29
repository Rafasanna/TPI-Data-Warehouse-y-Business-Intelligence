\set ON_ERROR_STOP on

SET search_path TO dw, public;

BEGIN;

CREATE TABLE dim_fecha (
    fecha_key INTEGER NOT NULL,
    fecha DATE NOT NULL,
    anio SMALLINT NOT NULL,
    trimestre SMALLINT NOT NULL,
    mes_num SMALLINT NOT NULL,
    mes_nombre VARCHAR(15) NOT NULL,
    dia_mes SMALLINT NOT NULL,
    dia_semana VARCHAR(15) NOT NULL,
    es_fin_semana BOOLEAN NOT NULL,
    CONSTRAINT pk_dim_fecha PRIMARY KEY (fecha_key),
    CONSTRAINT uq_dim_fecha_fecha UNIQUE (fecha),
    CONSTRAINT ck_dim_fecha_key_positiva CHECK (fecha_key > 0)
);

CREATE TABLE dim_tienda (
    tienda_key BIGINT NOT NULL,
    loja_id_original BIGINT,
    nombre VARCHAR(255) NOT NULL,
    region VARCHAR(100) NOT NULL,
    ciudad VARCHAR(150) NOT NULL,
    tipo VARCHAR(50) NOT NULL,
    es_desconocida BOOLEAN NOT NULL,
    CONSTRAINT pk_dim_tienda PRIMARY KEY (tienda_key),
    CONSTRAINT uq_dim_tienda_natural
        UNIQUE NULLS NOT DISTINCT (loja_id_original),
    CONSTRAINT ck_dim_tienda_key_no_negativa CHECK (tienda_key >= 0),
    CONSTRAINT ck_dim_tienda_desconocida CHECK (
        (tienda_key = 0 AND loja_id_original IS NULL AND es_desconocida)
        OR
        (tienda_key <> 0 AND loja_id_original IS NOT NULL AND NOT es_desconocida)
    )
);

CREATE TABLE dim_producto (
    producto_key BIGINT NOT NULL,
    produto_id_original BIGINT,
    nombre VARCHAR(255) NOT NULL,
    categoria VARCHAR(100) NOT NULL,
    color VARCHAR(50) NOT NULL,
    descripcion TEXT NOT NULL,
    tamanio VARCHAR(20) NOT NULL,
    precio_lista NUMERIC(14,2) NOT NULL,
    costo_adquisicion NUMERIC(14,2) NOT NULL,
    imagen TEXT NOT NULL,
    moneda_precio_costo_confirmada BOOLEAN NOT NULL,
    es_desconocido BOOLEAN NOT NULL,
    CONSTRAINT pk_dim_producto PRIMARY KEY (producto_key),
    CONSTRAINT uq_dim_producto_natural
        UNIQUE NULLS NOT DISTINCT (produto_id_original),
    CONSTRAINT ck_dim_producto_key_no_negativa CHECK (producto_key >= 0),
    CONSTRAINT ck_dim_producto_desconocido CHECK (
        (producto_key = 0 AND produto_id_original IS NULL AND es_desconocido)
        OR
        (producto_key <> 0 AND produto_id_original IS NOT NULL
            AND NOT es_desconocido)
    )
);

CREATE TABLE dim_cliente (
    cliente_key BIGINT NOT NULL,
    cliente_id_original BIGINT,
    nombre VARCHAR(255) NOT NULL,
    edad SMALLINT NOT NULL,
    genero VARCHAR(20) NOT NULL,
    ciudad VARCHAR(150) NOT NULL,
    canal_compra_fuente VARCHAR(50) NOT NULL,
    total_compras_fuente NUMERIC(14,2) NOT NULL,
    imagen TEXT NOT NULL,
    moneda_total_compras_confirmada BOOLEAN NOT NULL,
    periodo_total_compras_conocido BOOLEAN NOT NULL,
    es_desconocido BOOLEAN NOT NULL,
    CONSTRAINT pk_dim_cliente PRIMARY KEY (cliente_key),
    CONSTRAINT uq_dim_cliente_natural
        UNIQUE NULLS NOT DISTINCT (cliente_id_original),
    CONSTRAINT ck_dim_cliente_key_no_negativa CHECK (cliente_key >= 0),
    CONSTRAINT ck_dim_cliente_desconocido CHECK (
        (cliente_key = 0 AND cliente_id_original IS NULL AND es_desconocido)
        OR
        (cliente_key <> 0 AND cliente_id_original IS NOT NULL
            AND NOT es_desconocido)
    )
);

CREATE TABLE dim_colaborador (
    colaborador_key BIGINT NOT NULL,
    colaborador_id_original BIGINT,
    loja_id_asignada_original BIGINT,
    nombre VARCHAR(255) NOT NULL,
    funcion VARCHAR(100) NOT NULL,
    naturalidad VARCHAR(150) NOT NULL,
    imagen TEXT NOT NULL,
    es_desconocido BOOLEAN NOT NULL,
    CONSTRAINT pk_dim_colaborador PRIMARY KEY (colaborador_key),
    CONSTRAINT uq_dim_colaborador_natural
        UNIQUE NULLS NOT DISTINCT (colaborador_id_original),
    CONSTRAINT ck_dim_colaborador_key_no_negativa CHECK (colaborador_key >= 0),
    CONSTRAINT ck_dim_colaborador_desconocido CHECK (
        (
            colaborador_key = 0
            AND colaborador_id_original IS NULL
            AND loja_id_asignada_original IS NULL
            AND es_desconocido
        )
        OR
        (
            colaborador_key <> 0
            AND colaborador_id_original IS NOT NULL
            AND loja_id_asignada_original IS NOT NULL
            AND NOT es_desconocido
        )
    )
);

CREATE TABLE dim_canal (
    canal_key BIGINT NOT NULL,
    nombre_canal VARCHAR(100) NOT NULL,
    tipo_canal VARCHAR(20) NOT NULL,
    es_desconocido BOOLEAN NOT NULL,
    CONSTRAINT pk_dim_canal PRIMARY KEY (canal_key),
    CONSTRAINT uq_dim_canal_natural UNIQUE (tipo_canal, nombre_canal),
    CONSTRAINT ck_dim_canal_key_no_negativa CHECK (canal_key >= 0),
    CONSTRAINT ck_dim_canal_desconocido
        CHECK ((canal_key = 0) = es_desconocido)
);

CREATE TABLE dim_tipo_costo (
    tipo_costo_key BIGINT NOT NULL,
    tipo_costo_original VARCHAR(100),
    es_desconocido BOOLEAN NOT NULL,
    CONSTRAINT pk_dim_tipo_costo PRIMARY KEY (tipo_costo_key),
    CONSTRAINT uq_dim_tipo_costo_natural
        UNIQUE NULLS NOT DISTINCT (tipo_costo_original),
    CONSTRAINT ck_dim_tipo_costo_key_no_negativa CHECK (tipo_costo_key >= 0),
    CONSTRAINT ck_dim_tipo_costo_desconocido CHECK (
        (
            tipo_costo_key = 0
            AND tipo_costo_original IS NULL
            AND es_desconocido
        )
        OR
        (
            tipo_costo_key <> 0
            AND tipo_costo_original IS NOT NULL
            AND NOT es_desconocido
        )
    )
);

COMMIT;
