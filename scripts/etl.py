#!/usr/bin/env python3
"""Genera el núcleo dimensional aprobado a partir de los CSV originales."""

from __future__ import annotations

import hashlib
import tempfile
from pathlib import Path

try:
    import pandas as pd
except ModuleNotFoundError:
    print("Falta Pandas. Ejecutá: python -m pip install -r requirements.txt")
    raise SystemExit(1)

from diagnostico import leer_csv


RAIZ = Path(__file__).resolve().parents[1]
RAW = RAIZ / "datos" / "raw"
CLEAN = RAIZ / "datos" / "clean"

# Solo estas fuentes forman el núcleo aprobado. El histórico se consulta
# únicamente para marcar IDs compartidos; sus filas no se integran.
COLUMNAS_REQUERIDAS = {
    "Vendas.csv": [
        "Venda_ID", "Loja_ID", "Produto_ID", "Cliente_ID", "Colaborador_ID",
        "Quantidade", "Preço Unitário", "Data da Venda", "Canal de Venda",
    ],
    "Campanhas.csv": [
        "Campanha_ID", "Loja_ID", "Nome", "Canal", "Investimento",
        "Vendas Geradas", "Data de Início", "Data de Fim",
    ],
    "Clientes.csv": [
        "Cliente_ID", "Nome", "Idade", "Género", "Cidade",
        "Canal de Compra", "Total de Compras", "Imagem",
    ],
    "Colaboradores.csv": [
        "Colaborador_ID", "Loja_ID", "Nome", "Função",
        "Horas Trabalhadas Semanais", "Avaliação de Desempenho",
        "Vendas Realizadas", "Naturalidade", "Imagem",
    ],
    "Custos_Operacionais.csv": [
        "Custo_ID", "Loja_ID", "Tipo de Custo", "Valor Mensal", "Data",
    ],
    "Lojas.csv": ["Loja_ID", "Nome", "Região", "Cidade", "Tipo"],
    "Produtos.csv": [
        "Produto_ID", "Nome", "Categoria", "Cor", "Descrição", "Tamanho",
        "Preço", "Custo_Aquisição", "Imagem",
    ],
    "Historico_Vendas.csv": ["Venda_ID"],
}

COLUMNAS_SALIDA = {
    "Dim_Fecha": [
        "fecha_key", "fecha", "anio", "trimestre", "mes_num", "mes_nombre",
        "dia_mes", "dia_semana", "es_fin_semana",
    ],
    "Dim_Tienda": [
        "tienda_key", "loja_id_original", "nombre", "region", "ciudad",
        "tipo", "es_desconocida",
    ],
    "Dim_Producto": [
        "producto_key", "produto_id_original", "nombre", "categoria", "color",
        "descripcion", "tamanio", "precio_lista", "costo_adquisicion", "imagen",
        "moneda_precio_costo_confirmada", "es_desconocido",
    ],
    "Dim_Cliente": [
        "cliente_key", "cliente_id_original", "nombre", "edad", "genero",
        "ciudad", "canal_compra_fuente", "total_compras_fuente", "imagen",
        "moneda_total_compras_confirmada", "periodo_total_compras_conocido",
        "es_desconocido",
    ],
    "Dim_Colaborador": [
        "colaborador_key", "colaborador_id_original",
        "loja_id_asignada_original", "nombre", "funcion", "naturalidad",
        "imagen", "es_desconocido",
    ],
    "Dim_Canal": [
        "canal_key", "nombre_canal", "tipo_canal", "es_desconocido",
    ],
    "Dim_Tipo_Costo": [
        "tipo_costo_key", "tipo_costo_original", "es_desconocido",
    ],
    "Fact_Ventas": [
        "venta_key", "fuente_origen", "venda_id_original", "fecha_key",
        "fecha_hora_venta", "tienda_operacion_key",
        "loja_id_operacion_original", "tienda_asignada_colaborador_key",
        "producto_key", "cliente_key", "colaborador_key", "canal_key",
        "quantidade", "preco_unitario", "ingreso_bruto",
        "es_tienda_operacion_valida", "es_tienda_asignada_valida",
        "es_producto_valido", "es_cliente_valido", "es_colaborador_valido",
        "es_tienda_colaborador_coincidente",
        "es_id_venta_compartido_entre_fuentes",
        "moneda_precio_confirmada",
    ],
    "Fact_Campanias": [
        "campania_hecho_key", "campanha_id_original", "nombre_campania",
        "fecha_inicio_key", "fecha_fin_key", "fecha_hora_inicio",
        "fecha_hora_fin", "tienda_key", "loja_id_original", "canal_key",
        "investimento", "vendas_geradas", "duracion_dias",
        "es_tienda_valida", "es_campania_sin_ventas",
        "unidad_vendas_geradas_conocida",
        "moneda_investimento_confirmada",
        "atribucion_campania_disponible",
    ],
    "Fact_Costos_Operativos": [
        "costo_operativo_key", "custo_id_original", "fecha_key",
        "fecha_hora_costo", "tienda_key", "loja_id_original",
        "tipo_costo_key", "valor_mensual", "es_tienda_valida",
        "moneda_valor_confirmada", "cobertura_temporal_confirmada",
    ],
    "Fact_Desempeno_Colaborador": [
        "desempeno_key", "colaborador_key", "colaborador_id_original",
        "tienda_asignada_key", "loja_id_original",
        "horas_trabajadas_semanales", "evaluacion_desempeno",
        "vendas_realizadas_fuente", "es_tienda_asignada_valida",
        "periodo_referencia_conocido",
        "es_vendas_realizadas_reconciliada",
    ],
}

MESES = [
    "", "enero", "febrero", "marzo", "abril", "mayo", "junio",
    "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre",
]
DIAS = [
    "lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo",
]


class ErrorETL(RuntimeError):
    """Error crítico que impide aceptar o escribir las salidas."""


def comprobar(condicion: bool, mensaje: str) -> None:
    if not condicion:
        raise ErrorETL(mensaje)


def entero(serie: pd.Series, nombre: str) -> pd.Series:
    """Convierte a entero y falla si el valor no es entero o está vacío."""
    numeros = pd.to_numeric(serie, errors="coerce")
    comprobar(numeros.notna().all(), f"{nombre}: contiene enteros inválidos")
    comprobar((numeros % 1 == 0).all(), f"{nombre}: contiene decimales")
    return numeros.astype("int64")


def decimal(serie: pd.Series, nombre: str) -> pd.Series:
    """Convierte una medida decimal sin asignarle moneda."""
    numeros = pd.to_numeric(serie, errors="coerce")
    comprobar(numeros.notna().all(), f"{nombre}: contiene números inválidos")
    return numeros.astype("float64").round(2)


def fecha_hora(serie: pd.Series, nombre: str) -> pd.Series:
    """Interpreta una fecha; no inventa valores para errores."""
    fechas = pd.to_datetime(serie, errors="coerce")
    comprobar(fechas.notna().all(), f"{nombre}: contiene fechas inválidas")
    return fechas


def leer_fuentes() -> dict[str, pd.DataFrame]:
    """Extrae las fuentes y comprueba que el contrato de columnas se mantenga."""
    fuentes: dict[str, pd.DataFrame] = {}
    for archivo, columnas in COLUMNAS_REQUERIDAS.items():
        ruta = RAW / archivo
        comprobar(ruta.exists(), f"No existe la fuente requerida: {archivo}")
        dataframe, _, _ = leer_csv(ruta)
        faltantes = [columna for columna in columnas if columna not in dataframe]
        comprobar(not faltantes, f"{archivo}: faltan columnas {faltantes}")
        fuentes[archivo] = dataframe[columnas].copy()
    return fuentes


def validar_clave_natural(
    dataframe: pd.DataFrame, columna: str, archivo: str
) -> None:
    """Una dimensión o hecho aprobado debe tener una clave natural única."""
    comprobar(dataframe[columna].notna().all(), f"{archivo}.{columna}: hay nulos")
    comprobar(
        not dataframe[columna].duplicated().any(),
        f"{archivo}.{columna}: hay valores repetidos",
    )


def agregar_desconocido(
    dataframe: pd.DataFrame, fila: dict[str, object]
) -> pd.DataFrame:
    """Agrega una única fila técnica con clave sustituta cero."""
    desconocido = pd.DataFrame(
        [[fila.get(columna, pd.NA) for columna in dataframe.columns]],
        columns=dataframe.columns,
    )
    return pd.concat([desconocido, dataframe], ignore_index=True)


def crear_dimensiones(
    fuentes: dict[str, pd.DataFrame],
) -> dict[str, pd.DataFrame]:
    """Transforma los maestros y valores categóricos en siete dimensiones."""
    lojas = fuentes["Lojas.csv"]
    produtos = fuentes["Produtos.csv"]
    clientes = fuentes["Clientes.csv"]
    colaboradores = fuentes["Colaboradores.csv"]
    vendas = fuentes["Vendas.csv"]
    campanhas = fuentes["Campanhas.csv"]
    custos = fuentes["Custos_Operacionais.csv"]

    validar_clave_natural(lojas, "Loja_ID", "Lojas.csv")
    validar_clave_natural(produtos, "Produto_ID", "Produtos.csv")
    validar_clave_natural(clientes, "Cliente_ID", "Clientes.csv")
    validar_clave_natural(
        colaboradores, "Colaborador_ID", "Colaboradores.csv"
    )

    # Dimensión fecha: unión de días realmente observados, sin completar huecos.
    fechas = pd.concat(
        [
            fecha_hora(vendas["Data da Venda"], "Vendas.csv.Data da Venda"),
            fecha_hora(
                campanhas["Data de Início"], "Campanhas.csv.Data de Início"
            ),
            fecha_hora(campanhas["Data de Fim"], "Campanhas.csv.Data de Fim"),
            fecha_hora(custos["Data"], "Custos_Operacionais.csv.Data"),
        ],
        ignore_index=True,
    ).dt.normalize().drop_duplicates().sort_values().reset_index(drop=True)
    dim_fecha = pd.DataFrame({"fecha": fechas})
    dim_fecha.insert(
        0, "fecha_key", dim_fecha["fecha"].dt.strftime("%Y%m%d").astype("int64")
    )
    dim_fecha["anio"] = dim_fecha["fecha"].dt.year.astype("int64")
    dim_fecha["trimestre"] = dim_fecha["fecha"].dt.quarter.astype("int64")
    dim_fecha["mes_num"] = dim_fecha["fecha"].dt.month.astype("int64")
    dim_fecha["mes_nombre"] = dim_fecha["mes_num"].map(
        dict(enumerate(MESES))
    )
    dim_fecha["dia_mes"] = dim_fecha["fecha"].dt.day.astype("int64")
    dim_fecha["dia_semana"] = dim_fecha["fecha"].dt.dayofweek.map(
        dict(enumerate(DIAS))
    )
    dim_fecha["es_fin_semana"] = dim_fecha["fecha"].dt.dayofweek.ge(5)

    dim_tienda = lojas.rename(
        columns={
            "Loja_ID": "loja_id_original",
            "Nome": "nombre",
            "Região": "region",
            "Cidade": "ciudad",
            "Tipo": "tipo",
        }
    ).sort_values("loja_id_original").reset_index(drop=True)
    dim_tienda.insert(0, "tienda_key", range(1, len(dim_tienda) + 1))
    dim_tienda["es_desconocida"] = False
    dim_tienda = agregar_desconocido(
        dim_tienda,
        {
            "tienda_key": 0,
            "nombre": "Desconocido",
            "region": "Desconocido",
            "ciudad": "Desconocido",
            "tipo": "Desconocido",
            "es_desconocida": True,
        },
    )

    dim_producto = produtos.rename(
        columns={
            "Produto_ID": "produto_id_original",
            "Nome": "nombre",
            "Categoria": "categoria",
            "Cor": "color",
            "Descrição": "descripcion",
            "Tamanho": "tamanio",
            "Preço": "precio_lista",
            "Custo_Aquisição": "costo_adquisicion",
            "Imagem": "imagen",
        }
    ).sort_values("produto_id_original").reset_index(drop=True)
    dim_producto.insert(0, "producto_key", range(1, len(dim_producto) + 1))
    dim_producto["precio_lista"] = decimal(
        dim_producto["precio_lista"], "Produtos.csv.Preço"
    )
    dim_producto["costo_adquisicion"] = decimal(
        dim_producto["costo_adquisicion"], "Produtos.csv.Custo_Aquisição"
    )
    dim_producto["moneda_precio_costo_confirmada"] = False
    dim_producto["es_desconocido"] = False
    dim_producto = agregar_desconocido(
        dim_producto,
        {
            "producto_key": 0,
            "nombre": "Desconocido",
            "categoria": "Desconocido",
            "color": "Desconocido",
            "descripcion": "Desconocido",
            "tamanio": "Desconocido",
            "precio_lista": 0.0,
            "costo_adquisicion": 0.0,
            "imagen": "Desconocido",
            "moneda_precio_costo_confirmada": False,
            "es_desconocido": True,
        },
    )

    dim_cliente = clientes.rename(
        columns={
            "Cliente_ID": "cliente_id_original",
            "Nome": "nombre",
            "Idade": "edad",
            "Género": "genero",
            "Cidade": "ciudad",
            "Canal de Compra": "canal_compra_fuente",
            "Total de Compras": "total_compras_fuente",
            "Imagem": "imagen",
        }
    ).sort_values("cliente_id_original").reset_index(drop=True)
    dim_cliente.insert(0, "cliente_key", range(1, len(dim_cliente) + 1))
    dim_cliente["edad"] = entero(dim_cliente["edad"], "Clientes.csv.Idade")
    dim_cliente["total_compras_fuente"] = decimal(
        dim_cliente["total_compras_fuente"], "Clientes.csv.Total de Compras"
    )
    dim_cliente["moneda_total_compras_confirmada"] = False
    dim_cliente["periodo_total_compras_conocido"] = False
    dim_cliente["es_desconocido"] = False
    dim_cliente = agregar_desconocido(
        dim_cliente,
        {
            "cliente_key": 0,
            "nombre": "Desconocido",
            "edad": 0,
            "genero": "Desconocido",
            "ciudad": "Desconocido",
            "canal_compra_fuente": "Desconocido",
            "total_compras_fuente": 0.0,
            "imagen": "Desconocido",
            "moneda_total_compras_confirmada": False,
            "periodo_total_compras_conocido": False,
            "es_desconocido": True,
        },
    )

    dim_colaborador = colaboradores[
        ["Colaborador_ID", "Loja_ID", "Nome", "Função", "Naturalidade", "Imagem"]
    ].rename(
        columns={
            "Colaborador_ID": "colaborador_id_original",
            "Loja_ID": "loja_id_asignada_original",
            "Nome": "nombre",
            "Função": "funcion",
            "Naturalidade": "naturalidad",
            "Imagem": "imagen",
        }
    ).sort_values("colaborador_id_original").reset_index(drop=True)
    dim_colaborador.insert(
        0, "colaborador_key", range(1, len(dim_colaborador) + 1)
    )
    dim_colaborador["es_desconocido"] = False
    dim_colaborador = agregar_desconocido(
        dim_colaborador,
        {
            "colaborador_key": 0,
            "nombre": "Desconocido",
            "funcion": "Desconocido",
            "naturalidad": "Desconocido",
            "imagen": "Desconocido",
            "es_desconocido": True,
        },
    )

    canales = pd.concat(
        [
            pd.DataFrame(
                {
                    "nombre_canal": vendas["Canal de Venda"],
                    "tipo_canal": "Venta",
                }
            ),
            pd.DataFrame(
                {
                    "nombre_canal": campanhas["Canal"],
                    "tipo_canal": "Marketing",
                }
            ),
        ],
        ignore_index=True,
    ).drop_duplicates().sort_values(
        ["tipo_canal", "nombre_canal"]
    ).reset_index(drop=True)
    canales.insert(0, "canal_key", range(1, len(canales) + 1))
    canales["es_desconocido"] = False
    dim_canal = agregar_desconocido(
        canales,
        {
            "canal_key": 0,
            "nombre_canal": "Desconocido",
            "tipo_canal": "Desconocido",
            "es_desconocido": True,
        },
    )

    tipos = (
        custos[["Tipo de Custo"]]
        .drop_duplicates()
        .rename(columns={"Tipo de Custo": "tipo_costo_original"})
        .sort_values("tipo_costo_original")
        .reset_index(drop=True)
    )
    tipos.insert(0, "tipo_costo_key", range(1, len(tipos) + 1))
    tipos["es_desconocido"] = False
    dim_tipo_costo = agregar_desconocido(
        tipos,
        {
            "tipo_costo_key": 0,
            "tipo_costo_original": pd.NA,
            "es_desconocido": True,
        },
    )

    return {
        "Dim_Fecha": dim_fecha,
        "Dim_Tienda": dim_tienda,
        "Dim_Producto": dim_producto,
        "Dim_Cliente": dim_cliente,
        "Dim_Colaborador": dim_colaborador,
        "Dim_Canal": dim_canal,
        "Dim_Tipo_Costo": dim_tipo_costo,
    }


def mapa(
    dimension: pd.DataFrame, natural: str, sustituta: str
) -> dict[object, int]:
    """Crea un lookup único excluyendo la fila desconocida."""
    reales = dimension.loc[dimension[sustituta] != 0, [natural, sustituta]]
    comprobar(not reales[natural].duplicated().any(), f"{natural}: no es única")
    return dict(zip(reales[natural], reales[sustituta]))


def crear_hechos(
    fuentes: dict[str, pd.DataFrame],
    dimensiones: dict[str, pd.DataFrame],
) -> dict[str, pd.DataFrame]:
    """Transforma los cuatro procesos sin mezclar granularidades."""
    vendas = fuentes["Vendas.csv"].copy()
    campanhas = fuentes["Campanhas.csv"].copy()
    custos = fuentes["Custos_Operacionais.csv"].copy()
    colaboradores = fuentes["Colaboradores.csv"].copy()

    for dataframe, columna, archivo in [
        (vendas, "Venda_ID", "Vendas.csv"),
        (campanhas, "Campanha_ID", "Campanhas.csv"),
        (custos, "Custo_ID", "Custos_Operacionais.csv"),
        (colaboradores, "Colaborador_ID", "Colaboradores.csv"),
    ]:
        validar_clave_natural(dataframe, columna, archivo)

    tienda_map = mapa(
        dimensiones["Dim_Tienda"], "loja_id_original", "tienda_key"
    )
    producto_map = mapa(
        dimensiones["Dim_Producto"], "produto_id_original", "producto_key"
    )
    cliente_map = mapa(
        dimensiones["Dim_Cliente"], "cliente_id_original", "cliente_key"
    )
    colaborador_map = mapa(
        dimensiones["Dim_Colaborador"],
        "colaborador_id_original",
        "colaborador_key",
    )
    tipo_costo_map = mapa(
        dimensiones["Dim_Tipo_Costo"],
        "tipo_costo_original",
        "tipo_costo_key",
    )
    canal_map = {
        (fila.tipo_canal, fila.nombre_canal): fila.canal_key
        for fila in dimensiones["Dim_Canal"].itertuples(index=False)
        if fila.canal_key != 0
    }
    loja_colaborador = dict(
        zip(colaboradores["Colaborador_ID"], colaboradores["Loja_ID"])
    )

    # Ventas: los lookups se hacen con mapas, por lo que una fila no se duplica.
    vendas = vendas.sort_values("Venda_ID").reset_index(drop=True)
    fecha_venda = fecha_hora(
        vendas["Data da Venda"], "Vendas.csv.Data da Venda"
    )
    loja_asignada = vendas["Colaborador_ID"].map(loja_colaborador)
    fact_vendas = pd.DataFrame(
        {
            "venta_key": range(1, len(vendas) + 1),
            "fuente_origen": "Vendas.csv",
            "venda_id_original": entero(
                vendas["Venda_ID"], "Vendas.csv.Venda_ID"
            ),
            "fecha_key": fecha_venda.dt.strftime("%Y%m%d").astype("int64"),
            "fecha_hora_venta": fecha_venda,
            "tienda_operacion_key": vendas["Loja_ID"].map(
                tienda_map
            ).fillna(0).astype("int64"),
            "loja_id_operacion_original": entero(
                vendas["Loja_ID"], "Vendas.csv.Loja_ID"
            ),
            "tienda_asignada_colaborador_key": loja_asignada.map(
                tienda_map
            ).fillna(0).astype("int64"),
            "producto_key": vendas["Produto_ID"].map(
                producto_map
            ).fillna(0).astype("int64"),
            "cliente_key": vendas["Cliente_ID"].map(
                cliente_map
            ).fillna(0).astype("int64"),
            "colaborador_key": vendas["Colaborador_ID"].map(
                colaborador_map
            ).fillna(0).astype("int64"),
            "canal_key": [
                canal_map.get(("Venta", valor), 0)
                for valor in vendas["Canal de Venda"]
            ],
            "quantidade": entero(
                vendas["Quantidade"], "Vendas.csv.Quantidade"
            ),
            "preco_unitario": decimal(
                vendas["Preço Unitário"], "Vendas.csv.Preço Unitário"
            ),
        }
    )
    fact_vendas["ingreso_bruto"] = (
        fact_vendas["quantidade"] * fact_vendas["preco_unitario"]
    ).round(2)
    fact_vendas["es_tienda_operacion_valida"] = (
        fact_vendas["tienda_operacion_key"] != 0
    )
    fact_vendas["es_tienda_asignada_valida"] = (
        fact_vendas["tienda_asignada_colaborador_key"] != 0
    )
    fact_vendas["es_producto_valido"] = fact_vendas["producto_key"] != 0
    fact_vendas["es_cliente_valido"] = fact_vendas["cliente_key"] != 0
    fact_vendas["es_colaborador_valido"] = (
        fact_vendas["colaborador_key"] != 0
    )
    fact_vendas["es_tienda_colaborador_coincidente"] = (
        vendas["Loja_ID"].eq(loja_asignada)
        & fact_vendas["es_colaborador_valido"]
    )
    ids_historicos = set(fuentes["Historico_Vendas.csv"]["Venda_ID"])
    fact_vendas["es_id_venta_compartido_entre_fuentes"] = vendas[
        "Venda_ID"
    ].isin(ids_historicos)
    fact_vendas["moneda_precio_confirmada"] = False

    campanhas = campanhas.sort_values("Campanha_ID").reset_index(drop=True)
    inicio = fecha_hora(
        campanhas["Data de Início"], "Campanhas.csv.Data de Início"
    )
    fin = fecha_hora(campanhas["Data de Fim"], "Campanhas.csv.Data de Fim")
    fact_campanias = pd.DataFrame(
        {
            "campania_hecho_key": range(1, len(campanhas) + 1),
            "campanha_id_original": entero(
                campanhas["Campanha_ID"], "Campanhas.csv.Campanha_ID"
            ),
            "nombre_campania": campanhas["Nome"],
            "fecha_inicio_key": inicio.dt.strftime("%Y%m%d").astype("int64"),
            "fecha_fin_key": fin.dt.strftime("%Y%m%d").astype("int64"),
            "fecha_hora_inicio": inicio,
            "fecha_hora_fin": fin,
            "tienda_key": campanhas["Loja_ID"].map(
                tienda_map
            ).fillna(0).astype("int64"),
            "loja_id_original": entero(
                campanhas["Loja_ID"], "Campanhas.csv.Loja_ID"
            ),
            "canal_key": [
                canal_map.get(("Marketing", valor), 0)
                for valor in campanhas["Canal"]
            ],
            "investimento": decimal(
                campanhas["Investimento"], "Campanhas.csv.Investimento"
            ),
            "vendas_geradas": entero(
                campanhas["Vendas Geradas"], "Campanhas.csv.Vendas Geradas"
            ),
            "duracion_dias": (fin.dt.normalize() - inicio.dt.normalize()).dt.days,
        }
    )
    fact_campanias["es_tienda_valida"] = fact_campanias["tienda_key"] != 0
    fact_campanias["es_campania_sin_ventas"] = (
        fact_campanias["vendas_geradas"] == 0
    )
    fact_campanias["unidad_vendas_geradas_conocida"] = False
    fact_campanias["moneda_investimento_confirmada"] = False
    fact_campanias["atribucion_campania_disponible"] = False

    custos = custos.sort_values("Custo_ID").reset_index(drop=True)
    fecha_custo = fecha_hora(custos["Data"], "Custos_Operacionales.csv.Data")
    fact_custos = pd.DataFrame(
        {
            "costo_operativo_key": range(1, len(custos) + 1),
            "custo_id_original": entero(
                custos["Custo_ID"], "Custos_Operacionais.csv.Custo_ID"
            ),
            "fecha_key": fecha_custo.dt.strftime("%Y%m%d").astype("int64"),
            "fecha_hora_costo": fecha_custo,
            "tienda_key": custos["Loja_ID"].map(
                tienda_map
            ).fillna(0).astype("int64"),
            "loja_id_original": entero(
                custos["Loja_ID"], "Custos_Operacionais.csv.Loja_ID"
            ),
            "tipo_costo_key": custos["Tipo de Custo"].map(
                tipo_costo_map
            ).fillna(0).astype("int64"),
            "valor_mensual": decimal(
                custos["Valor Mensal"], "Custos_Operacionais.csv.Valor Mensal"
            ),
        }
    )
    fact_custos["es_tienda_valida"] = fact_custos["tienda_key"] != 0
    fact_custos["moneda_valor_confirmada"] = False
    fact_custos["cobertura_temporal_confirmada"] = False

    colaboradores = colaboradores.sort_values(
        "Colaborador_ID"
    ).reset_index(drop=True)
    fact_desempeno = pd.DataFrame(
        {
            "desempeno_key": range(1, len(colaboradores) + 1),
            "colaborador_key": colaboradores["Colaborador_ID"].map(
                colaborador_map
            ).fillna(0).astype("int64"),
            "colaborador_id_original": entero(
                colaboradores["Colaborador_ID"],
                "Colaboradores.csv.Colaborador_ID",
            ),
            "tienda_asignada_key": colaboradores["Loja_ID"].map(
                tienda_map
            ).fillna(0).astype("int64"),
            "loja_id_original": entero(
                colaboradores["Loja_ID"], "Colaboradores.csv.Loja_ID"
            ),
            "horas_trabajadas_semanales": entero(
                colaboradores["Horas Trabalhadas Semanais"],
                "Colaboradores.csv.Horas Trabalhadas Semanais",
            ),
            "evaluacion_desempeno": decimal(
                colaboradores["Avaliação de Desempenho"],
                "Colaboradores.csv.Avaliação de Desempenho",
            ),
            "vendas_realizadas_fuente": entero(
                colaboradores["Vendas Realizadas"],
                "Colaboradores.csv.Vendas Realizadas",
            ),
        }
    )
    fact_desempeno["es_tienda_asignada_valida"] = (
        fact_desempeno["tienda_asignada_key"] != 0
    )
    fact_desempeno["periodo_referencia_conocido"] = False
    fact_desempeno["es_vendas_realizadas_reconciliada"] = False

    return {
        "Fact_Ventas": fact_vendas,
        "Fact_Campanias": fact_campanias,
        "Fact_Costos_Operativos": fact_custos,
        "Fact_Desempeno_Colaborador": fact_desempeno,
    }


def validar_resultados(
    fuentes: dict[str, pd.DataFrame],
    tablas: dict[str, pd.DataFrame],
) -> dict[str, int]:
    """Ejecuta los controles críticos antes de escribir un solo CSV."""
    comprobar(
        set(tablas) == set(COLUMNAS_SALIDA),
        "No se generó exactamente el núcleo de once tablas",
    )
    for nombre, columnas in COLUMNAS_SALIDA.items():
        comprobar(
            list(tablas[nombre].columns) == columnas,
            f"{nombre}: las columnas no coinciden con el diccionario",
        )

    conteos_fuente = {
        "Fact_Ventas": len(fuentes["Vendas.csv"]),
        "Fact_Campanias": len(fuentes["Campanhas.csv"]),
        "Fact_Costos_Operativos": len(fuentes["Custos_Operacionais.csv"]),
        "Fact_Desempeno_Colaborador": len(fuentes["Colaboradores.csv"]),
    }
    ids = {
        "Fact_Ventas": "venda_id_original",
        "Fact_Campanias": "campanha_id_original",
        "Fact_Costos_Operativos": "custo_id_original",
        "Fact_Desempeno_Colaborador": "colaborador_id_original",
    }
    for nombre, cantidad in conteos_fuente.items():
        comprobar(len(tablas[nombre]) == cantidad, f"{nombre}: cambió la cantidad")
        comprobar(
            tablas[nombre][ids[nombre]].is_unique,
            f"{nombre}: el identificador original no es único",
        )

    dimensiones = {
        "Dim_Tienda": ("tienda_key", "loja_id_original"),
        "Dim_Producto": ("producto_key", "produto_id_original"),
        "Dim_Cliente": ("cliente_key", "cliente_id_original"),
        "Dim_Colaborador": ("colaborador_key", "colaborador_id_original"),
        "Dim_Canal": ("canal_key", None),
        "Dim_Tipo_Costo": ("tipo_costo_key", "tipo_costo_original"),
    }
    for nombre, (sustituta, natural) in dimensiones.items():
        dimension = tablas[nombre]
        comprobar(dimension[sustituta].is_unique, f"{nombre}: clave duplicada")
        comprobar(
            (dimension[sustituta] == 0).sum() == 1,
            f"{nombre}: debe tener una fila desconocida",
        )
        if natural:
            reales = dimension.loc[dimension[sustituta] != 0, natural]
            comprobar(reales.notna().all(), f"{nombre}: clave natural nula")
            comprobar(reales.is_unique, f"{nombre}: clave natural duplicada")
    comprobar(tablas["Dim_Fecha"]["fecha_key"].is_unique, "Dim_Fecha duplicada")
    comprobar(
        tablas["Dim_Canal"]
        .loc[tablas["Dim_Canal"]["canal_key"] != 0, ["tipo_canal", "nombre_canal"]]
        .duplicated()
        .sum()
        == 0,
        "Dim_Canal: clave natural compuesta duplicada",
    )

    # Todas las FK deben existir, incluida la clave cero reservada.
    relaciones = [
        ("Fact_Ventas", "fecha_key", "Dim_Fecha", "fecha_key"),
        ("Fact_Ventas", "tienda_operacion_key", "Dim_Tienda", "tienda_key"),
        (
            "Fact_Ventas",
            "tienda_asignada_colaborador_key",
            "Dim_Tienda",
            "tienda_key",
        ),
        ("Fact_Ventas", "producto_key", "Dim_Producto", "producto_key"),
        ("Fact_Ventas", "cliente_key", "Dim_Cliente", "cliente_key"),
        ("Fact_Ventas", "colaborador_key", "Dim_Colaborador", "colaborador_key"),
        ("Fact_Ventas", "canal_key", "Dim_Canal", "canal_key"),
        ("Fact_Campanias", "fecha_inicio_key", "Dim_Fecha", "fecha_key"),
        ("Fact_Campanias", "fecha_fin_key", "Dim_Fecha", "fecha_key"),
        ("Fact_Campanias", "tienda_key", "Dim_Tienda", "tienda_key"),
        ("Fact_Campanias", "canal_key", "Dim_Canal", "canal_key"),
        ("Fact_Costos_Operativos", "fecha_key", "Dim_Fecha", "fecha_key"),
        ("Fact_Costos_Operativos", "tienda_key", "Dim_Tienda", "tienda_key"),
        (
            "Fact_Costos_Operativos",
            "tipo_costo_key",
            "Dim_Tipo_Costo",
            "tipo_costo_key",
        ),
        (
            "Fact_Desempeno_Colaborador",
            "colaborador_key",
            "Dim_Colaborador",
            "colaborador_key",
        ),
        (
            "Fact_Desempeno_Colaborador",
            "tienda_asignada_key",
            "Dim_Tienda",
            "tienda_key",
        ),
    ]
    for hecho, fk, dimension, pk in relaciones:
        comprobar(tablas[hecho][fk].notna().all(), f"{hecho}.{fk}: hay nulos")
        comprobar(
            tablas[hecho][fk].isin(tablas[dimension][pk]).all(),
            f"{hecho}.{fk}: apunta fuera de {dimension}",
        )

    ventas = tablas["Fact_Ventas"]
    campanias = tablas["Fact_Campanias"]
    comprobar(
        (~campanias["es_tienda_valida"]).sum() == 1_994,
        "No se reprodujeron las 1.994 campañas con tienda inválida",
    )
    comprobar(
        (campanias["tienda_key"] == 0).sum() == 1_994,
        "Las campañas inválidas no apuntan a Tienda desconocida",
    )
    comprobar(
        campanias["es_campania_sin_ventas"].sum() == 1_994,
        "No se reprodujeron las 1.994 campañas con cero ventas",
    )
    comprobar(
        (
            campanias["vendas_geradas"]
            == fuentes["Campanhas.csv"]
            .sort_values("Campanha_ID")["Vendas Geradas"]
            .reset_index(drop=True)
        ).all(),
        "Vendas Geradas no se conservó exactamente",
    )
    comprobar(
        (~ventas["es_tienda_colaborador_coincidente"]).sum() == 16_018,
        "No se reprodujeron las 16.018 diferencias de tienda",
    )
    comprobar(
        ventas["es_id_venta_compartido_entre_fuentes"].sum() == 10_000,
        "No se marcaron los 10.000 IDs compartidos con el histórico",
    )
    comprobar(
        "campania_key" not in ventas.columns,
        "Fact_Ventas no puede contener una relación con campañas",
    )
    comprobar(
        fact_sin_fecha := "fecha_key" not in tablas[
            "Fact_Desempeno_Colaborador"
        ].columns,
        "El desempeño no puede recibir una fecha inventada",
    )
    comprobar(
        (campanias["duracion_dias"] >= 0).all(),
        "Hay campañas con fecha final anterior a la inicial",
    )

    return {
        "campanias_tienda_invalida": int(
            (~campanias["es_tienda_valida"]).sum()
        ),
        "campanias_sin_ventas": int(
            campanias["es_campania_sin_ventas"].sum()
        ),
        "ventas_tienda_no_coincidente": int(
            (~ventas["es_tienda_colaborador_coincidente"]).sum()
        ),
        "ventas_id_compartido_historico": int(
            ventas["es_id_venta_compartido_entre_fuentes"].sum()
        ),
        "desempeno_sin_fecha": int(fact_sin_fecha),
    }


def escribir_csv(tablas: dict[str, pd.DataFrame]) -> dict[str, str]:
    """Escribe las once salidas de forma reemplazable y determinística."""
    CLEAN.mkdir(parents=True, exist_ok=True)
    hashes: dict[str, str] = {}
    with tempfile.TemporaryDirectory(prefix=".etl_", dir=CLEAN) as temporal:
        carpeta_temporal = Path(temporal)
        for nombre in COLUMNAS_SALIDA:
            salida = tablas[nombre].copy()
            for columna in salida.select_dtypes(include=["datetime64"]).columns:
                formato = (
                    "%Y-%m-%d"
                    if columna == "fecha"
                    else "%Y-%m-%d %H:%M:%S"
                )
                salida[columna] = salida[columna].dt.strftime(formato)
            ruta_temporal = carpeta_temporal / f"{nombre}.csv"
            salida.to_csv(
                ruta_temporal,
                index=False,
                encoding="utf-8",
                lineterminator="\n",
                float_format="%.2f",
                na_rep="",
            )
            hashes[nombre] = hashlib.sha256(
                ruta_temporal.read_bytes()
            ).hexdigest()
        for nombre in COLUMNAS_SALIDA:
            (carpeta_temporal / f"{nombre}.csv").replace(
                CLEAN / f"{nombre}.csv"
            )
    return hashes


def ejecutar() -> None:
    """Orquesta extracción, transformación, validación y escritura."""
    print("ETL Etapa 4: leyendo fuentes aprobadas...")
    fuentes = leer_fuentes()
    dimensiones = crear_dimensiones(fuentes)
    hechos = crear_hechos(fuentes, dimensiones)
    tablas = {**dimensiones, **hechos}
    controles = validar_resultados(fuentes, tablas)
    hashes = escribir_csv(tablas)

    print("Validaciones críticas: OK")
    for nombre in COLUMNAS_SALIDA:
        print(f"- {nombre}: {len(tablas[nombre]):,} filas")
    print(
        "- Hallazgos conservados: "
        f"{controles['campanias_tienda_invalida']:,} campañas con tienda inválida; "
        f"{controles['campanias_sin_ventas']:,} campañas sin ventas; "
        f"{controles['ventas_tienda_no_coincidente']:,} diferencias de tienda."
    )
    print(f"- Firmas SHA-256 generadas: {len(hashes)}")
    print(f"Salidas: {CLEAN.relative_to(RAIZ)}")


if __name__ == "__main__":
    try:
        ejecutar()
    except ErrorETL as error:
        print(f"ERROR CRÍTICO: {error}")
        raise SystemExit(1)
