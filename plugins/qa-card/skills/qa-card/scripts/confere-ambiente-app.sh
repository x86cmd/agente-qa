#!/bin/bash
# Sai 0 só se o app Campo estiver apontando para a api LOCAL. Sai 1 com o motivo.
# Rode antes de digitar qualquer credencial: em produção o login manda a senha para a api de produção e da Tenda.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
for c in adb sqlite3; do qa_tem "$c" || { echo "ERRO: $c não instalado; modo app indisponível nesta máquina" >&2; exit 1; }; done
PKG="$QA_APP_PACOTE"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
adb exec-out run-as $PKG cat databases/RKStorage > "$TMP/rk.db" 2>/dev/null
adb exec-out run-as $PKG cat databases/RKStorage-wal > "$TMP/rk.db-wal" 2>/dev/null || true
[ -s "$TMP/rk.db" ] || { echo "ERRO: não consegui ler o AsyncStorage do app (build não é debug ou app não instalado)" >&2; exit 1; }
ENV=$(sqlite3 "$TMP/rk.db" "select value from catalystLocalStorage where key='API_ENV'" 2>/dev/null)
URL=$(sqlite3 "$TMP/rk.db" "select value from catalystLocalStorage where key='@InspectionApp:apiUrl'" 2>/dev/null)
echo "API_ENV=${ENV:-<vazio = produção>} apiUrl=${URL:-<vazio>}"
if [ -n "$URL" ]; then
  [[ "$URL" =~ ^http://(127\.0\.0\.1|localhost|10\.0\.2\.2|192\.168\.[0-9.]+|10\.[0-9.]+|172\.(1[6-9]|2[0-9]|3[01])\.[0-9.]+):${QA_API_PORT}/?$ ]] \
    || { echo "ERRO: apiUrl salva não é local" >&2; exit 1; }
  exit 0
fi
[ "$ENV" = local ] || { echo "ERRO: app não está em Local. Na tela de login, toque 5x na logo e escolha Local." >&2; exit 1; }
