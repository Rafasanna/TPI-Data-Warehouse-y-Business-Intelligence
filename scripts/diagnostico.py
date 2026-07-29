#!/usr/bin/env python3
"""Diagnostica los CSV de datos/raw sin modificarlos."""

from __future__ import annotations

import csv
import unicodedata
from datetime import datetime
from pathlib import Path

try:
    import pandas as pd
except ModuleNotFoundError:
    print("Falta Pandas. Ejecutá: python -m pip install -r requirements.txt")
    raise SystemExit(1)


# Las rutas se calculan desde este archivo para que el proyecto sea portable.
RAIZ = Path(__file__).resolve().parents[1]
RAW = RAIZ / "datos" / "raw"
INFORME = RAIZ / "documentacion" / "diagnostico_datos.md"
CODIFICACIONES = ("utf-8-sig", "utf-8", "cp1252", "latin-1")
SEPARADORES = (",", ";", "\t", "|")
MAX_EJEMPLOS = 5


# Posibles claves principales observadas en los encabezados reales.
CLAVES = {
    "Avaliacoes.csv": "Produto_ID",
    "Campanhas.csv": "Campanha_ID",
    "Clientes.csv": "Cliente_ID",
    "Colaboradores.csv": "Colaborador_ID",
    "Custos_Operacionais.csv": "Custo_ID",
    "Devolucoes.csv": "Devolução_ID",
    "Fornecedores.csv": "Fornecedor_ID",
    "Historico_Vendas.csv": "Venda_ID",
    "Lojas.csv": "Loja_ID",
    "Pedidos_Compra.csv": "Pedido_ID",
    "Produtos.csv": "Produto_ID",
    "Satisfacao.csv": "Inquérito_ID",
    "Stock.csv": "Produto_ID",
    "Vendas.csv": "Venda_ID",
}


# Relaciones que pueden comprobarse con las columnas reales de los CSV.
RELACIONES = [
    ("Campanhas.csv", "Loja_ID", "Lojas.csv", "Loja_ID"),
    ("Colaboradores.csv", "Loja_ID", "Lojas.csv", "Loja_ID"),
    ("Custos_Operacionais.csv", "Loja_ID", "Lojas.csv", "Loja_ID"),
    ("Vendas.csv", "Loja_ID", "Lojas.csv", "Loja_ID"),
    ("Vendas.csv", "Colaborador_ID", "Colaboradores.csv", "Colaborador_ID"),
    ("Vendas.csv", "Cliente_ID", "Clientes.csv", "Cliente_ID"),
    ("Vendas.csv", "Produto_ID", "Produtos.csv", "Produto_ID"),
    ("Historico_Vendas.csv", "Loja_ID", "Lojas.csv", "Loja_ID"),
    ("Historico_Vendas.csv", "Colaborador_ID", "Colaboradores.csv", "Colaborador_ID"),
    ("Historico_Vendas.csv", "Cliente_ID", "Clientes.csv", "Cliente_ID"),
    ("Historico_Vendas.csv", "Produto_ID", "Produtos.csv", "Produto_ID"),
    ("Devolucoes.csv", "Venda_ID", "Vendas.csv", "Venda_ID"),
    ("Devolucoes.csv", "Produto_ID", "Produtos.csv", "Produto_ID"),
    ("Devolucoes.csv", "Cliente_ID", "Clientes.csv", "Cliente_ID"),
    ("Avaliacoes.csv", "Produto_ID", "Produtos.csv", "Produto_ID"),
    ("Pedidos_Compra.csv", "Fornecedor_ID", "Fornecedores.csv", "Fornecedor_ID"),
    ("Pedidos_Compra.csv", "Produto_ID", "Produtos.csv", "Produto_ID"),
    ("Satisfacao.csv", "Cliente_ID", "Clientes.csv", "Cliente_ID"),
    ("Stock.csv", "Produto_ID", "Produtos.csv", "Produto_ID"),
]


def normalizar(texto: str) -> str:
    """Quita tildes y espacios solo para reconocer nombres de columnas."""
    texto = unicodedata.normalize("NFKD", texto)
    texto = "".join(letra for letra in texto if not unicodedata.combining(letra))
    return texto.lower().replace(" ", "_")


def vacios(serie: pd.Series) -> pd.Series:
    """Detecta nulos y textos que contienen únicamente espacios."""
    return serie.isna() | serie.astype("string").str.strip().eq("").fillna(False)


def es_id(columna: str) -> bool:
    nombre = normalizar(columna)
    return nombre == "id" or nombre.endswith("_id")


def es_fecha(columna: str) -> bool:
    return "data" in normalizar(columna).split("_")


def es_numerica(columna: str, serie: pd.Series) -> bool:
    """Reconoce números por el tipo de Pandas o por palabras del encabezado."""
    if pd.api.types.is_numeric_dtype(serie):
        return True
    nombre = normalizar(columna)
    if nombre.startswith("tipo_de_"):
        return False
    pistas = {
        "avaliacao", "custo", "horas", "idade", "investimento", "nivel",
        "pontuacao", "prazo", "preco", "quantidade", "stock", "tempo",
        "total", "valor", "vendas",
    }
    return bool(set(nombre.split("_")) & pistas)


def tabla(dataframe: pd.DataFrame) -> str:
    """Convierte un DataFrame pequeño en una tabla Markdown."""
    if dataframe.empty:
        return "_Sin datos para mostrar._"
    texto = dataframe.fillna("").astype(str).map(
        lambda valor: valor.replace("|", r"\|").replace("\n", " ")
    )
    encabezado = "| " + " | ".join(texto.columns) + " |"
    separador = "| " + " | ".join("---" for _ in texto.columns) + " |"
    filas = [
        "| " + " | ".join(fila) + " |"
        for fila in texto.itertuples(index=False, name=None)
    ]
    return "\n".join([encabezado, separador, *filas])


def muestra(
    dataframe: pd.DataFrame,
    mascara: pd.Series,
    columnas: list[str] | None = None,
) -> pd.DataFrame:
    """Devuelve hasta cinco ejemplos con el número aproximado de línea del CSV."""
    columnas = [c for c in (columnas or list(dataframe.columns)) if c in dataframe]
    resultado = dataframe.loc[mascara, columnas].head(MAX_EJEMPLOS).copy()
    resultado.insert(0, "fila_csv", resultado.index + 2)
    return resultado


def leer_csv(ruta: Path) -> tuple[pd.DataFrame, str, str]:
    """Prueba codificaciones y separadores hasta encontrar una lectura válida."""
    contenido = ruta.read_bytes()[:65_536]
    ultimo_error = "formato desconocido"

    for codificacion in CODIFICACIONES:
        try:
            texto = contenido.decode(codificacion)
        except UnicodeDecodeError:
            continue

        try:
            detectado = csv.Sniffer().sniff(
                texto, delimiters="".join(SEPARADORES)
            ).delimiter
        except csv.Error:
            detectado = ","

        candidatos = [detectado] + [s for s in SEPARADORES if s != detectado]
        for separador in candidatos:
            try:
                dataframe = pd.read_csv(
                    ruta,
                    encoding=codificacion,
                    sep=separador,
                    low_memory=False,
                )
                if len(dataframe.columns) > 1 or separador == candidatos[-1]:
                    return dataframe, codificacion, separador
            except Exception as error:
                ultimo_error = str(error)

    raise RuntimeError(f"No se pudo leer el CSV: {ultimo_error}")


def convertir_fecha(serie: pd.Series) -> pd.Series:
    """Convierte una copia para validar fechas; no cambia el dato original."""
    try:
        return pd.to_datetime(serie, errors="coerce", format="mixed")
    except TypeError:
        return pd.to_datetime(serie, errors="coerce")


def analizar_archivo(
    nombre: str,
    dataframe: pd.DataFrame,
    codificacion: str,
    separador: str,
) -> tuple[dict, list[dict]]:
    """Calcula estructura, vacíos, IDs, fechas, números y duplicados."""
    columnas, ids, fechas, numeros, problemas = [], [], [], [], []

    for columna in dataframe.columns:
        serie = dataframe[columna]
        es_vacio = vacios(serie)
        columnas.append(
            {
                "Columna": columna,
                "Tipo": str(serie.dtype),
                "Vacíos": int(es_vacio.sum()),
                "Únicos no vacíos": int(serie[~es_vacio].nunique()),
            }
        )
        if es_vacio.any():
            problemas.append(
                {
                    "Alcance": f"{nombre}.{columna}",
                    "Problema": "Valores vacíos",
                    "Afectados": int(es_vacio.sum()),
                    "Ejemplos": muestra(dataframe, es_vacio, [columna]),
                }
            )

        if es_id(columna):
            validos = serie[~es_vacio]
            repetidos = validos[validos.duplicated(keep=False)]
            ids.append(
                {
                    "Identificador": columna,
                    "Vacíos": int(es_vacio.sum()),
                    "Distintos": int(validos.nunique()),
                    "Repeticiones extra": int(validos.duplicated().sum()),
                    "Filas repetidas": int(len(repetidos)),
                    "Ejemplos": repetidos.value_counts().head(5).to_dict() or "-",
                }
            )

        if es_fecha(columna):
            convertidas = convertir_fecha(serie.where(~es_vacio))
            invalidas = ~es_vacio & convertidas.isna()
            fechas.append(
                {
                    "Columna": columna,
                    "Válidas": int(convertidas.notna().sum()),
                    "Inválidas": int(invalidas.sum()),
                    "Mínimo": convertidas.min() if convertidas.notna().any() else "-",
                    "Máximo": convertidas.max() if convertidas.notna().any() else "-",
                }
            )
            if invalidas.any():
                problemas.append(
                    {
                        "Alcance": f"{nombre}.{columna}",
                        "Problema": "Fechas no interpretables",
                        "Afectados": int(invalidas.sum()),
                        "Ejemplos": muestra(dataframe, invalidas, [columna]),
                    }
                )

        if es_numerica(columna, serie) and not es_fecha(columna):
            convertidos = pd.to_numeric(serie.where(~es_vacio), errors="coerce")
            invalidos = ~es_vacio & convertidos.isna()
            numeros.append(
                {
                    "Columna": columna,
                    "Válidos": int(convertidos.notna().sum()),
                    "Inválidos": int(invalidos.sum()),
                    "Mínimo": convertidos.min() if convertidos.notna().any() else "-",
                    "Máximo": convertidos.max() if convertidos.notna().any() else "-",
                }
            )
            if invalidos.any():
                problemas.append(
                    {
                        "Alcance": f"{nombre}.{columna}",
                        "Problema": "Números no interpretables",
                        "Afectados": int(invalidos.sum()),
                        "Ejemplos": muestra(dataframe, invalidos, [columna]),
                    }
                )

    # Se informa tanto la repetición extra como todas las filas involucradas.
    duplicadas = dataframe.duplicated(keep=False)
    duplicadas_extra = int(dataframe.duplicated().sum())
    if duplicadas_extra:
        problemas.append(
            {
                "Alcance": nombre,
                "Problema": "Filas completamente duplicadas",
                "Afectados": int(duplicadas.sum()),
                "Ejemplos": muestra(dataframe, duplicadas),
            }
        )

    # La clave candidata se revisa aparte porque una clave foránea sí puede repetirse.
    clave = CLAVES.get(nombre)
    if clave in dataframe:
        es_vacio = vacios(dataframe[clave])
        repetida = dataframe[clave].duplicated(keep=False) & ~es_vacio
        problema_clave = es_vacio | repetida
        if problema_clave.any():
            extras = int(dataframe.loc[~es_vacio, clave].duplicated().sum())
            problemas.append(
                {
                    "Alcance": f"{nombre}.{clave}",
                    "Problema": f"Posible clave vacía o repetida ({extras} extras)",
                    "Afectados": int(problema_clave.sum()),
                    "Ejemplos": muestra(dataframe, problema_clave, [clave]),
                }
            )

    resultado = {
        "Archivo": nombre,
        "Estado": "Leído",
        "Filas": len(dataframe),
        "Columnas": len(dataframe.columns),
        "Codificación": codificacion,
        "Separador": repr(separador),
        "Nombres": list(dataframe.columns),
        "Duplicados extra": duplicadas_extra,
        "Duplicados involucrados": int(duplicadas.sum()),
        "Detalle columnas": pd.DataFrame(columnas),
        "Detalle IDs": pd.DataFrame(ids),
        "Detalle fechas": pd.DataFrame(fechas),
        "Detalle números": pd.DataFrame(numeros),
        "Primeros registros": dataframe.head(3),
    }
    return resultado, problemas


def revisar_relaciones(dataframes: dict[str, pd.DataFrame]) -> tuple[list[dict], list[dict]]:
    """Busca IDs del archivo origen que no existen en su archivo maestro."""
    resultados, problemas = [], []

    for origen, columna, maestro, clave in RELACIONES:
        nombre = f"{origen}.{columna} → {maestro}.{clave}"
        if origen not in dataframes or maestro not in dataframes:
            resultados.append({"Relación": nombre, "Estado": "No evaluada", "Afectados": "-"})
            continue

        df_origen, df_maestro = dataframes[origen], dataframes[maestro]
        if columna not in df_origen or clave not in df_maestro:
            resultados.append({"Relación": nombre, "Estado": "Falta columna", "Afectados": "-"})
            continue

        ids = df_origen[columna].astype("string").str.strip()
        ids_maestros = set(df_maestro[clave].astype("string").str.strip())
        inexistentes = ~vacios(df_origen[columna]) & ~ids.isin(ids_maestros)
        cantidad = int(inexistentes.sum())
        resultados.append(
            {
                "Relación": nombre,
                "Estado": "Con referencias inexistentes" if cantidad else "Correcta",
                "Afectados": cantidad,
            }
        )
        if cantidad:
            columnas_ids = [c for c in df_origen.columns if es_id(c)][:5]
            problemas.append(
                {
                    "Alcance": nombre,
                    "Problema": "Referencias a identificadores inexistentes",
                    "Afectados": cantidad,
                    "Ejemplos": muestra(dataframe=df_origen, mascara=inexistentes, columnas=columnas_ids),
                }
            )

    return resultados, problemas


def controles_especiales(dataframes: dict[str, pd.DataFrame]) -> list[dict]:
    """Ejecuta los dos controles de negocio pedidos especialmente."""
    problemas = []
    campanhas = dataframes.get("Campanhas.csv")
    vendas = dataframes.get("Vendas.csv")
    colaboradores = dataframes.get("Colaboradores.csv")

    if campanhas is not None and "Vendas Geradas" in campanhas:
        ventas_cero = pd.to_numeric(campanhas["Vendas Geradas"], errors="coerce").eq(0)
        problemas.append(
            {
                "Alcance": "Campanhas.csv",
                "Problema": "Campañas con Vendas Geradas igual a cero",
                "Afectados": int(ventas_cero.sum()),
                "Ejemplos": muestra(
                    campanhas,
                    ventas_cero,
                    ["Campanha_ID", "Loja_ID", "Nome", "Investimento", "Vendas Geradas"],
                ),
            }
        )

    if vendas is not None and colaboradores is not None:
        tienda_colaborador = (
            colaboradores.drop_duplicates("Colaborador_ID")
            .set_index("Colaborador_ID")["Loja_ID"]
        )
        asignada = vendas["Colaborador_ID"].map(tienda_colaborador)
        tienda_distinta = asignada.notna() & vendas["Loja_ID"].ne(asignada)
        ejemplos = vendas.loc[
            tienda_distinta, ["Venda_ID", "Loja_ID", "Colaborador_ID"]
        ].head(MAX_EJEMPLOS).copy()
        ejemplos["Loja_ID del colaborador"] = asignada[tienda_distinta].head(MAX_EJEMPLOS)
        problemas.append(
            {
                "Alcance": "Vendas.csv + Colaboradores.csv",
                "Problema": "El colaborador pertenece a una tienda distinta de la venta",
                "Afectados": int(tienda_distinta.sum()),
                "Ejemplos": ejemplos,
            }
        )

    return problemas


def generar_informe(
    resultados: list[dict],
    relaciones: list[dict],
    problemas: list[dict],
) -> None:
    """Genera el informe Markdown solicitado."""
    lineas = [
        "# Diagnóstico de calidad de los datos",
        "",
        "**Línea 4:** Eficiencia operativa y marketing  ",
        "**Integrantes:** Joaquín González Calderón y Rafaela Sanna  ",
        f"**Generado:** {datetime.now().astimezone():%Y-%m-%d %H:%M:%S %Z}",
        "",
        "> Diagnóstico de solo lectura: todavía no se limpiaron, corrigieron, "
        "eliminaron ni reemplazaron registros de `datos/raw`.",
        "",
        "## Resumen de archivos",
        "",
    ]

    resumen = pd.DataFrame(
        [
            {
                "Archivo": r["Archivo"],
                "Estado": r["Estado"],
                "Filas": r.get("Filas", "-"),
                "Columnas": r.get("Columnas", "-"),
                "Duplicados extra": r.get("Duplicados extra", "-"),
                "Vacíos": (
                    int(r["Detalle columnas"]["Vacíos"].sum())
                    if r["Estado"] == "Leído" else "-"
                ),
            }
            for r in resultados
        ]
    )
    lineas.extend([tabla(resumen), "", "## Problemas detectados", ""])

    resumen_problemas = pd.DataFrame(
        [
            {
                "Archivo o relación": p["Alcance"],
                "Problema": p["Problema"],
                "Registros afectados": p["Afectados"],
            }
            for p in problemas
        ]
    )
    lineas.append(tabla(resumen_problemas))

    for numero, problema in enumerate(problemas, 1):
        lineas.extend(
            [
                "",
                f"### Hallazgo {numero}: {problema['Alcance']}",
                "",
                f"- **Problema:** {problema['Problema']}",
                f"- **Registros afectados:** {problema['Afectados']}",
                "",
                tabla(problema["Ejemplos"]),
            ]
        )

    lineas.extend(["", "## Relaciones entre archivos", "", tabla(pd.DataFrame(relaciones))])
    lineas.extend(["", "## Detalle por archivo", ""])

    for r in resultados:
        lineas.extend(["", f"### {r['Archivo']}", ""])
        if r["Estado"] != "Leído":
            lineas.append(f"**Error:** {r['Error']}")
            continue
        lineas.extend(
            [
                f"- **Tamaño:** {r['Filas']} filas y {r['Columnas']} columnas.",
                f"- **Lectura:** codificación `{r['Codificación']}` y separador `{r['Separador']}`.",
                f"- **Columnas:** {', '.join(r['Nombres'])}.",
                "- **Duplicados completos:** "
                f"{r['Duplicados extra']} extras; {r['Duplicados involucrados']} filas involucradas.",
                "",
                "#### Columnas, tipos y vacíos",
                "",
                tabla(r["Detalle columnas"]),
                "",
                "#### Posibles identificadores",
                "",
                tabla(r["Detalle IDs"]),
                "",
                "Las claves foráneas pueden repetirse normalmente. Solo se marca "
                "como problema una repetición en la posible clave principal.",
                "",
                "#### Fechas",
                "",
                tabla(r["Detalle fechas"]),
                "",
                "#### Columnas numéricas",
                "",
                tabla(r["Detalle números"]),
                "",
                "#### Primeros registros",
                "",
                tabla(r["Primeros registros"]),
            ]
        )

    lineas.extend(
        [
            "",
            "## Aclaración final",
            "",
            "El informe sirve para decidir futuras reglas ETL. **Todavía no se "
            "aplicó ninguna limpieza ni se modificaron los CSV originales.**",
            "",
        ]
    )
    INFORME.parent.mkdir(parents=True, exist_ok=True)
    INFORME.write_text("\n".join(lineas), encoding="utf-8")


def main() -> int:
    """Coordina la lectura, los controles y la generación del informe."""
    RAW.mkdir(parents=True, exist_ok=True)
    (RAIZ / "datos" / "clean").mkdir(parents=True, exist_ok=True)
    (RAIZ / "sql").mkdir(parents=True, exist_ok=True)

    archivos = sorted(ruta for ruta in RAW.iterdir() if ruta.suffix.lower() == ".csv")
    dataframes, resultados, problemas = {}, [], []

    for ruta in archivos:
        try:
            dataframe, codificacion, separador = leer_csv(ruta)
            dataframes[ruta.name] = dataframe
            resultado, hallazgos = analizar_archivo(
                ruta.name, dataframe, codificacion, separador
            )
            problemas.extend(hallazgos)
            print(f"{ruta.name}: {len(dataframe)} filas x {len(dataframe.columns)} columnas")
        except Exception as error:
            resultado = {
                "Archivo": ruta.name,
                "Estado": "Error",
                "Error": f"{type(error).__name__}: {error}",
            }
            problemas.append(
                {
                    "Alcance": ruta.name,
                    "Problema": "No se pudo leer el archivo",
                    "Afectados": "No determinado",
                    "Ejemplos": pd.DataFrame(),
                }
            )
            print(f"{ruta.name}: ERROR ({error}). Se continúa.")
        resultados.append(resultado)

    relaciones, problemas_relaciones = revisar_relaciones(dataframes)
    problemas.extend(problemas_relaciones)
    problemas.extend(controles_especiales(dataframes))
    generar_informe(resultados, relaciones, problemas)

    print(f"Informe generado en: {INFORME.relative_to(RAIZ)}")
    print("No se modificó ningún archivo de datos/raw.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
