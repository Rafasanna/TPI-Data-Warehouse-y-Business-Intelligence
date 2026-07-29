#!/usr/bin/env bash
set -euo pipefail

# Orquesta únicamente la base local tpi_dw y el esquema dw del proyecto.
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$RAIZ/.env"
COMPOSE_FILE="$RAIZ/compose.yaml"

if ! command -v docker >/dev/null 2>&1; then
    echo "ERROR: Docker no está instalado."
    exit 1
fi

if ! docker info >/dev/null 2>&1; then
    echo "ERROR: Docker Desktop no está iniciado o el daemon no está disponible."
    echo "Iniciá Docker Desktop y volvé a ejecutar este comando."
    exit 1
fi

if [[ ! -f "$ENV_FILE" ]]; then
    echo "ERROR: falta .env."
    echo "Copiá .env.example como .env y reemplazá la contraseña."
    exit 1
fi

POSTGRES_DB="$(
    awk -F= '$1 == "POSTGRES_DB" {print substr($0, index($0, "=") + 1)}' \
        "$ENV_FILE" | tail -n 1 | tr -d '\r'
)"
POSTGRES_USER="$(
    awk -F= '$1 == "POSTGRES_USER" {print substr($0, index($0, "=") + 1)}' \
        "$ENV_FILE" | tail -n 1 | tr -d '\r'
)"
PASSWORD_PRESENT="$(
    awk -F= '$1 == "POSTGRES_PASSWORD" {
        value = substr($0, index($0, "=") + 1);
        if (length(value) > 0) print "si"
    }' "$ENV_FILE" | tail -n 1
)"

if [[ "$POSTGRES_DB" != "tpi_dw" ]]; then
    echo "ERROR: POSTGRES_DB debe ser exactamente tpi_dw."
    exit 1
fi
if [[ ! "$POSTGRES_USER" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
    echo "ERROR: POSTGRES_USER no tiene un formato seguro."
    exit 1
fi
if [[ "$PASSWORD_PRESENT" != "si" ]]; then
    echo "ERROR: POSTGRES_PASSWORD no puede estar vacío."
    exit 1
fi

ARCHIVOS=(
    "Dim_Fecha.csv"
    "Dim_Tienda.csv"
    "Dim_Producto.csv"
    "Dim_Cliente.csv"
    "Dim_Colaborador.csv"
    "Dim_Canal.csv"
    "Dim_Tipo_Costo.csv"
    "Fact_Ventas.csv"
    "Fact_Campanias.csv"
    "Fact_Costos_Operativos.csv"
    "Fact_Desempeno_Colaborador.csv"
)
FILAS_ESPERADAS=(4091 6 1001 1001 501 8 5 20000 1999 100 500)

for indice in "${!ARCHIVOS[@]}"; do
    archivo="${ARCHIVOS[$indice]}"
    ruta="$RAIZ/datos/clean/$archivo"
    if [[ ! -s "$ruta" ]]; then
        echo "ERROR: falta la salida ETL $ruta."
        exit 1
    fi
    filas="$(( $(wc -l < "$ruta") - 1 ))"
    if [[ "$filas" -ne "${FILAS_ESPERADAS[$indice]}" ]]; then
        echo "ERROR: $archivo tiene $filas filas; se esperaban ${FILAS_ESPERADAS[$indice]}."
        exit 1
    fi
done

COMPOSE=(
    docker compose
    --env-file "$ENV_FILE"
    -f "$COMPOSE_FILE"
)

echo "Iniciando PostgreSQL local del proyecto..."
"${COMPOSE[@]}" up -d --wait postgres

PSQL=(
    "${COMPOSE[@]}" exec -T postgres
    psql --no-psqlrc -X -v ON_ERROR_STOP=1
    -U "$POSTGRES_USER" -d "$POSTGRES_DB"
)

echo "Recreando únicamente el esquema dw dentro de tpi_dw..."
"${PSQL[@]}" \
    -v expected_database="$POSTGRES_DB" \
    -f /opt/tpi/sql/00_recrear_esquema.sql
"${PSQL[@]}" -f /opt/tpi/sql/01_crear_dimensiones.sql
"${PSQL[@]}" -f /opt/tpi/sql/02_crear_hechos.sql

echo "Cargando dimensiones y hechos..."
"${PSQL[@]}" -f /opt/tpi/sql/03_cargar_datos.sql

echo "Validando estructura, cantidades e integridad..."
"${PSQL[@]}" -f /opt/tpi/sql/04_validar_carga.sql

echo "Probando restricciones dentro de una transacción reversible..."
"${PSQL[@]}" -f /opt/tpi/sql/05_probar_restricciones.sql

echo "Confirmando que las pruebas no alteraron la carga..."
"${PSQL[@]}" -f /opt/tpi/sql/04_validar_carga.sql

echo "ETAPA 5: carga y validaciones PostgreSQL completadas."
