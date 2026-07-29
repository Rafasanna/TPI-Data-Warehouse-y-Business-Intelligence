# TPI de Bases de Datos Avanzadas

Proyecto de Joaquín González Calderón y Rafaela Sanna para la **Línea 4:
Eficiencia operativa y marketing**.

## Etapa actual

Las etapas de diagnóstico, decisiones de calidad, diseño dimensional,
transformaciones ETL y carga controlada en PostgreSQL están terminadas. La
Etapa 5 fue ejecutada dos veces y validada sobre la base local `tpi_dw` y el
esquema `dw`.

Las consultas académicas de la Línea 4 también fueron ejecutadas. Tableau
Desktop fue elegido como herramienta de visualización y la capa PostgreSQL de
siete vistas fue creada y validada. La construcción manual del libro, sus
capturas y la interpretación visual final permanecen pendientes.

## ¿Qué significa ETL?

ETL es la sigla de:

- **Extract (extraer):** obtener los datos desde sus fuentes, en este caso los
  CSV.
- **Transform (transformar):** limpiar, validar e integrar los datos según
  reglas definidas.
- **Load (cargar):** guardar el resultado en el sistema de destino, por ejemplo
  un Data Warehouse.

En la Etapa 4 se implementaron la extracción y la transformación. La carga en
PostgreSQL fue completada en la Etapa 5.

## Estructura principal

```text
datos/raw/                         CSV originales, no modificar
datos/clean/                       siete dimensiones y cuatro hechos
scripts/diagnostico.py             programa de diagnóstico
scripts/etl.py                     transformaciones y validaciones del ETL
documentacion/diagnostico_datos.md informe generado
documentacion/reglas_limpieza.md   reglas de tratamiento propuestas
documentacion/modelo_dimensional.md diseño del Data Warehouse
documentacion/diccionario_data_warehouse.md diccionario de tablas y columnas
documentacion/etapa_4_etl.md        ejecución, validaciones y resultados
documentacion/etapa_5_postgresql.md configuración, carga y controles PostgreSQL
documentacion/indicadores_linea_4.md definición y límites de los indicadores
documentacion/propuesta_dashboard_linea_4.md diseño funcional del dashboard
documentacion/guia_dashboard_tableau.md construcción exacta en Tableau Desktop
documentacion/informe_final.md       informe integrado del proyecto
documentacion/anexos_tablas.xlsx   anexo tabular de la documentación
sql/06_consultas_linea_4.sql       validación analítica de las seis preguntas
sql/07_crear_vistas_tableau.sql    capa de consumo validada para Tableau
tableau/                            destino del libro de trabajo manual
compose.yaml                       PostgreSQL local aislado con Docker Compose
requirements.txt                   dependencias de Python
```

## Preparación en macOS

Abrir Terminal, entrar en la carpeta del proyecto y crear un entorno virtual:

```bash
cd ruta/al/proyecto
python3 -m venv .venv
```

Activarlo:

```bash
source .venv/bin/activate
```

Cuando el entorno está activo suele aparecer `(.venv)` al comienzo de la línea
de la terminal.

## Instalación de dependencias

Con el entorno virtual activado:

```bash
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
```

La dependencia directa del proyecto es Pandas. Pip instalará automáticamente
las dependencias internas que Pandas necesite.

## Ejecución del diagnóstico

Desde la raíz del proyecto y con el entorno virtual activado:

```bash
python scripts/diagnostico.py
```

El script encuentra automáticamente todos los archivos con extensión `.csv`
dentro de `datos/raw`. Si un archivo no puede leerse, muestra un mensaje claro y
continúa con los demás.

El informe se genera en:

```text
documentacion/diagnostico_datos.md
```

Los CSV originales de `datos/raw` no se modifican.

## Ejecución del ETL

Desde la raíz del proyecto:

```bash
python scripts/etl.py
```

El comando vuelve a generar las once tablas en `datos/clean`. Antes de
escribirlas valida cantidades, claves, relaciones y reglas de calidad. Los
detalles se encuentran en:

```text
documentacion/etapa_4_etl.md
```

## PostgreSQL local

La Etapa 5 utiliza PostgreSQL 17.6 mediante Docker Compose. Primero crear la
configuración local de credenciales:

```bash
cp .env.example .env
```

Reemplazar la contraseña de ejemplo, iniciar Docker Desktop y ejecutar:

```bash
./scripts/cargar_postgresql.sh
```

El comando verifica el destino, recrea únicamente el esquema `dw` dentro de la
base local `tpi_dw`, carga las once tablas, ejecuta validaciones y prueba las
restricciones con `ROLLBACK`.

Para detener PostgreSQL sin eliminar los datos:

```bash
docker compose --env-file .env -f compose.yaml stop
```

La explicación completa se encuentra en:

```text
documentacion/etapa_5_postgresql.md
```

## Consultas de la Línea 4

Con PostgreSQL saludable, las consultas analíticas de solo lectura se ejecutan
desde la raíz del proyecto:

```bash
docker compose --env-file .env -f compose.yaml exec -T postgres \
  sh -c 'psql --no-psqlrc -X -v ON_ERROR_STOP=1 \
    -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
    -f /opt/tpi/sql/06_consultas_linea_4.sql'
```

El archivo responde las seis preguntas con métricas directas, aproximaciones o
análisis descriptivos según la evidencia disponible. No calcula ROI ni
productividad económica y no relaciona ventas individuales con campañas.

Los indicadores y resultados observados se explican en:

```text
documentacion/indicadores_linea_4.md
documentacion/informe_final.md
```

## Tableau Desktop

Después de una carga que recree el esquema `dw`, crear o actualizar las vistas
de consumo:

```bash
docker compose --env-file .env -f compose.yaml exec -T postgres \
  sh -c 'psql --no-psqlrc -X -v ON_ERROR_STOP=1 \
    -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
    -f /opt/tpi/sql/07_crear_vistas_tableau.sql'
```

Las siete vistas se conectan desde Tableau como fuentes independientes, sin
relaciones, joins ni blends entre ellas. La guía paso a paso, los campos
calculados, las hojas, los filtros, las advertencias y la ruta de guardado del
libro están en:

```text
documentacion/guia_dashboard_tableau.md
```

No existe todavía un `.twb` o `.twbx`: debe construirse y validarse
manualmente en Tableau Desktop.
