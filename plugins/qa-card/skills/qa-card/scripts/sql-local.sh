#!/bin/bash
# uso: sql-local.sh <arquivo.sql>
# Única porta de escrita no banco. Só roda se o banco for o container MariaDB LOCAL.
# O banco se chama fastbuilt_production, mas é o local: a garantia é onde ele está, conferida aqui.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
F="${1:?uso: sql-local.sh <arquivo.sql>}"; [ -s "$F" ] || { echo "ERRO: $F vazio ou não existe" >&2; exit 1; }
[ -z "${DOCKER_HOST:-}" ] && [ "$(docker context show)" = default ] || { echo "ERRO: docker não é o local (DOCKER_HOST/contexto)" >&2; exit 1; }
INFO=$(docker inspect -f '{{.State.Running}} {{.Config.Image}}' "$QA_DB_CONTAINER" 2>/dev/null || true)
[ "${INFO%% *}" = true ] && [[ "${INFO#* }" == "$QA_DB_IMAGE"* ]] \
  || { echo "ERRO: $QA_DB_CONTAINER não está rodando ou a imagem não começa com '$QA_DB_IMAGE' (veio: '$INFO')" >&2; exit 1; }
DBH=$(docker exec "$QA_API_CONTAINER" printenv DB_HOST 2>/dev/null || echo localhost)
[[ "$DBH" =~ ^(localhost|127\.0\.0\.1)$ ]] || { echo "ERRO: a api local aponta para DB_HOST=$DBH" >&2; exit 1; }
docker exec -i -e QA_DB_NAME="$QA_DB_NAME" "$QA_DB_CONTAINER" sh -c \
  'umask 077; printf "[client]\nuser=root\npassword=%s\n" "$MYSQL_ROOT_PASSWORD" > /tmp/.qa.cnf; \
   mariadb --defaults-extra-file=/tmp/.qa.cnf --safe-updates --batch --table "$QA_DB_NAME"; rc=$?; rm -f /tmp/.qa.cnf; exit $rc' < "$F"
