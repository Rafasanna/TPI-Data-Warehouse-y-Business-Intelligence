\set ON_ERROR_STOP on

-- El borrado se permite solamente dentro de la base local exacta del TP.
SELECT
    current_database() = 'tpi_dw'
    AND current_database() = :'expected_database' AS destino_correcto
\gset

\if :destino_correcto
    \echo 'Destino verificado: base tpi_dw, esquema dw.'
\else
    \echo 'ERROR: el destino no es la base local tpi_dw. No se modifica nada.'
    \quit 1
\endif

BEGIN;
DROP SCHEMA IF EXISTS dw CASCADE;
CREATE SCHEMA dw;
COMMIT;
