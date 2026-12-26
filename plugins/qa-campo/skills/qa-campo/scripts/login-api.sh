#!/bin/bash
# uso: login-api.sh [porta]
# Entra na api LOCAL com o usuário padrão (readme da api) e guarda o token num arquivo só do usuário.
# Imprime só o caminho do arquivo. A senha não passa por nenhum comando que o agente escreve.
#
# Depois:  curl -s -H "Authorization: Bearer $(cat <arquivo>)" localhost:<porta>/<rota>
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
P="${1:-$QA_API_PORT}"
[[ "$P" =~ ^[0-9]+$ ]] || { echo "ERRO: porta inválida: $P" >&2; exit 2; }
README="$QA_API_README"
[ -n "$README" ] && [ -f "$README" ] || { echo "ERRO: readme da api não encontrado ('$README')" >&2; exit 1; }
EMAIL=$(sed -n '/^Login/{n;n;p;q}' "$README" | tr -d '\r ')
SENHA=$(sed -n '/^Senha:/{n;n;p;q}' "$README" | tr -d '\r')
[ -n "$EMAIL" ] && [ -n "$SENHA" ] || { echo "ERRO: usuário padrão não encontrado no readme" >&2; exit 1; }
mkdir -p "$QA_TMP"; ARQ="$QA_TMP/token-$P"
CORPO=$(node -e 'process.stdout.write(JSON.stringify({username:process.argv[1],password:process.argv[2]}))' "$EMAIL" "$SENHA")
RESP=$(curl -s -m 20 -X POST "http://localhost:$P/auth/login" -H 'Content-Type: application/json' --data-binary @- <<<"$CORPO")
TOKEN=$(node -e 'try{const d=JSON.parse(process.argv[1]);process.stdout.write(d.token||"")}catch(e){}' "$RESP")
[ -n "$TOKEN" ] || { echo "ERRO: login falhou na porta $P (resposta: $(head -c 200 <<<"$RESP"))" >&2; exit 1; }
(umask 077; printf '%s' "$TOKEN" > "$ARQ")
echo "$ARQ"
