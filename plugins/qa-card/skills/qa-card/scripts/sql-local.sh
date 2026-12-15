#!/bin/bash
# uso: sql-local.sh <arquivo.sql>
# Única porta de escrita no banco. Só roda se o banco for o container MariaDB LOCAL.
# O banco se chama fastbuilt_production, mas é o local: a garantia é onde ele está, conferida aqui.
set -euo pipefail
F="${1:?uso: sql-local.sh <arquivo.sql>}"; [ -s "$F" ] || { echo "ERRO: $F vazio ou não existe" >&2; exit 1; }
[ -z "${DOCKER_HOST:-}" ] && [ "$(docker context show)" = default ] || { echo "ERRO: docker não é o local (DOCKER_HOST/contexto)" >&2; exit 1; }
[ "$(docker inspect -f '{{.State.Running}} {{.Config.Image}}' fastbuilt-mariadb 2>/dev/null)" = "true mariadb:11.8.6" ] \
  || { echo "ERRO: fastbuilt-mariadb não está rodando ou não é a imagem esperada" >&2; exit 1; }
DBH=$(docker exec fastbuilt-api printenv DB_HOST 2>/dev/null || echo localhost)
[[ "$DBH" =~ ^(localhost|127\.0\.0\.1)$ ]] || { echo "ERRO: a api local aponta para DB_HOST=$DBH" >&2; exit 1; }
docker exec -i fastbuilt-mariadb sh -c \
  'umask 077; printf "[client]\nuser=root\npassword=%s\n" "$MYSQL_ROOT_PASSWORD" > /tmp/.qa.cnf; \
   mariadb --defaults-extra-file=/tmp/.qa.cnf --safe-updates --batch --table fastbuilt_production; rc=$?; rm -f /tmp/.qa.cnf; exit $rc' < "$F"
