#!/bin/bash
# Roda só na primeira subida do volume (docker-entrypoint-initdb.d).
# O banco do Staging é o POSTGRES_DB; aqui criamos o do DW e os esquemas do Staging.
set -euo pipefail

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<SQL
CREATE DATABASE "${DW_DB:-dw}";
CREATE SCHEMA IF NOT EXISTS esus;
CREATE SCHEMA IF NOT EXISTS cnes;
CREATE SCHEMA IF NOT EXISTS regiao;
SQL
