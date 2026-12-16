#!/bin/bash
# uso: sql-local.sh <arquivo.sql>
# Única porta de escrita no banco. Só roda se o banco for o container MariaDB LOCAL.
# O banco se chama fastbuilt_production, mas é o local: a garantia é onde ele está, conferida aqui.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
F="${1:?uso: sql-local.sh <arquivo.sql>}"; [ -s "$F" ] || { echo "ERRO: $F vazio ou não existe" >&2; exit 1; }
qa_confere_banco_local
docker exec -i -e QA_DB_NAME="$QA_DB_NAME" "$QA_DB_CONTAINER" sh -c \
  'umask 077; printf "[client]\nuser=root\npassword=%s\n" "$MYSQL_ROOT_PASSWORD" > /tmp/.qa.cnf; \
   mariadb --defaults-extra-file=/tmp/.qa.cnf --safe-updates --batch --table "$QA_DB_NAME"; rc=$?; rm -f /tmp/.qa.cnf; exit $rc' < "$F"
