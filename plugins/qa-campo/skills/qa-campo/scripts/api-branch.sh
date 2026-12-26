#!/bin/bash
# Sobe a api da BRANCH DO CARD ao lado da api do dev, sem mexer nela.
#
# uso:
#   api-branch.sh subir <worktree-da-api> [porta] [--com-crons]
#   api-branch.sh parar [porta]
#   api-branch.sh status
#
# Como funciona: roda a mesma imagem do container da api local (QA_API_CONTAINER), com o
# worktree montado em /app, a rede do host e as mesmas variáveis de ambiente, trocando só a porta.
# O banco é o mesmo MariaDB local. A api do dev (porta QA_API_PORT) continua rodando.
#
# Padrão: HTTP_ONLY=true (sem crons e workers), para não rodar os crons duas vezes no mesmo banco.
# --com-crons: liga crons e a rota /local-dev/cron/<nome>. Só aceita se WhatsApp e e-mail
#   estiverem desligados no ambiente da api local (nada sai da máquina).
#
# Sai 0 com a api respondendo. Sai 1 com o motivo.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"

nome_ct() { echo "qa-api-$1"; }
responde() { curl -s -o /dev/null -m 3 -w '%{http_code}' "localhost:$1/features" 2>/dev/null || true; }

case "${1:-}" in
  status)
    docker ps -a --filter name=qa-api- --format '{{.Names}}  {{.Status}}'
    exit 0;;
  parar)
    P="${2:-$QA_API_BRANCH_PORT}"; CT=$(nome_ct "$P")
    docker inspect "$CT" >/dev/null 2>&1 || { echo "nada a parar: $CT não existe"; exit 0; }
    docker stop "$CT" >/dev/null && echo "parado: $CT (removido sozinho, foi criado com --rm)"
    exit 0;;
  subir) ;;
  *) sed -n '2,16p' "$0"; exit 2;;
esac

WT="${2:?uso: api-branch.sh subir <worktree-da-api> [porta] [--com-crons]}"
P="$QA_API_BRANCH_PORT"; CRONS=0
for a in "${@:3}"; do
  case "$a" in
    --com-crons) CRONS=1;;
    [0-9]*) P="$a";;
    *) echo "ERRO: opção desconhecida: $a" >&2; exit 2;;
  esac
done
WT="$(cd "$WT" 2>/dev/null && pwd)" || { echo "ERRO: worktree não existe: $2" >&2; exit 1; }
qa_confere_worktree_api "$WT" || exit 1
[ "$P" != "$QA_API_PORT" ] || { echo "ERRO: a porta $P é a da api do dev" >&2; exit 1; }
CT=$(nome_ct "$P")

qa_confere_banco_local || exit 1
[ "$(responde "$P")" = 000 ] || { echo "ERRO: já tem algo na porta $P (api-branch.sh status)" >&2; exit 1; }
docker inspect "$CT" >/dev/null 2>&1 && { echo "ERRO: $CT já existe (api-branch.sh parar $P)" >&2; exit 1; }
IMG=$(docker inspect -f '{{.Config.Image}}' "$QA_API_CONTAINER" 2>/dev/null) || { echo "ERRO: container $QA_API_CONTAINER não existe" >&2; exit 1; }

# Variáveis da api local, com a porta e o modo trocados. Arquivo só do usuário, apagado logo depois.
mkdir -p "$QA_TMP"; ENVF=$(umask 077; mktemp "$QA_TMP/api-env.XXXXXX"); trap 'rm -f "$ENVF"' EXIT
qa_env_api_local "$ENVF" || exit 1
val() { grep -m1 "^$1=" "$ENVF" | cut -d= -f2- | tr -d ' \r'; }
if [ "$CRONS" = 1 ]; then
  for k in DISABLE_WHATSAPP_CLIENT DISABLE_WHATSAPP_QUEUE DISABLE_CREATED_LIST_WHATSAPP_QUEUE DISABLE_EMAIL_QUEUE; do
    [ "$(val "$k")" = true ] || { echo "ERRO: --com-crons recusado: $k não é true na api local (mensagens sairiam da máquina)" >&2; exit 1; }
  done
  HTTP_ONLY=false
else
  HTTP_ONLY=true
fi
printf 'PORT=%s\nHTTP_ONLY=%s\nFASTBUILT_API_URL=http://localhost:%s/\n' "$P" "$HTTP_ONLY" "$P" >> "$ENVF"

# Dependências: as da imagem servem se o package-lock da branch for igual ao da imagem.
CMD="npm run api"; ESPERA=120
if ! diff -q <(docker run --rm --entrypoint cat "$IMG" /app/package-lock.json 2>/dev/null) "$WT/package-lock.json" >/dev/null 2>&1; then
  echo "package-lock da branch difere da imagem: rodando npm ci dentro do container (demora)"
  CMD="npm ci --include=dev --no-audit --no-fund && npm run api"; ESPERA=900
fi

docker run -d --rm --name "$CT" --network host --env-file "$ENVF" \
  -v "$WT:/app" -v /app/node_modules -w /app --label qa-card=1 \
  "$IMG" sh -c "$CMD" >/dev/null || { echo "ERRO: docker run falhou" >&2; exit 1; }
rm -f "$ENVF"

echo "subindo $CT na porta $P (HTTP_ONLY=$HTTP_ONLY)..."
for _ in $(seq 1 $((ESPERA / 3))); do
  case "$(responde "$P")" in
    200|401) echo "ok: api da branch respondendo em http://localhost:$P (logs: docker logs $CT)"; exit 0;;
  esac
  docker inspect "$CT" >/dev/null 2>&1 || break
  sleep 3
done
echo "ERRO: a api da branch não respondeu em ${ESPERA}s. Fim do log:" >&2
docker logs --tail 40 "$CT" >&2 2>&1 || true
docker stop "$CT" >/dev/null 2>&1 || true
exit 1
