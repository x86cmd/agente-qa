#!/bin/bash
# Migrations da branch do card no banco LOCAL, com registro para desfazer.
#
# uso:
#   migrar-local.sh status   <worktree-da-api>
#   migrar-local.sh subir    <worktree-da-api> <pasta-do-card> [--aceita-sem-volta]
#   migrar-local.sh desfazer <worktree-da-api> <pasta-do-card>
#
# subir: roda as migrations pendentes e anota em <pasta-do-card>/migrations-aplicadas.txt
#        só as que ESTE comando aplicou. Se alguma não tem "down", sai 4 sem aplicar nada
#        (ficaria no banco do dev para sempre); --aceita-sem-volta aplica mesmo assim.
# desfazer: desfaz essas, da última para a primeira, e apaga o registro.
# Roda dentro da imagem da api local, com o worktree montado e o mesmo ambiente.
# Seeds nunca: rodam dados do dev por cima do banco.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"

ACAO="${1:-}"; WT="${2:-}"
case "$ACAO" in status|subir|desfazer) ;; *) sed -n '2,14p' "$0"; exit 2;; esac
WT="$(cd "$WT" 2>/dev/null && pwd)" || { echo "ERRO: worktree não existe: ${2:-<vazio>}" >&2; exit 1; }
qa_confere_worktree_api "$WT" || exit 1
qa_confere_banco_local || exit 1
IMG=$(docker inspect -f '{{.Config.Image}}' "$QA_API_CONTAINER" 2>/dev/null) || { echo "ERRO: container $QA_API_CONTAINER não existe" >&2; exit 1; }
mkdir -p "$QA_TMP"; ENVF=$(umask 077; mktemp "$QA_TMP/api-env.XXXXXX"); trap 'rm -f "$ENVF"' EXIT
qa_env_api_local "$ENVF" || exit 1

sq() { docker run --rm --network host --env-file "$ENVF" -v "$WT:/app" -v /app/node_modules -w /app \
         --entrypoint npx "$IMG" sequelize-cli "$@" 2>&1; }
pendentes() { sq db:migrate:status | awk '$1=="down"{print $2}'; }

if [ "$ACAO" = status ]; then sq db:migrate:status | grep -E '^(up|down) '; exit 0; fi

CARD="${3:?informe a pasta do card}"; mkdir -p "$CARD"; REG="$CARD/migrations-aplicadas.txt"

if [ "$ACAO" = subir ]; then
  ANTES=$(pendentes)
  [ -n "$ANTES" ] || { echo "nenhuma migration pendente"; exit 0; }
  echo "pendentes:"; sed 's/^/  /' <<<"$ANTES"
  SEM_VOLTA=""
  while read -r m; do
    grep -qE '\bdown\b' "$WT/src/database/migrations/$m" 2>/dev/null || SEM_VOLTA+="  $m"$'\n'
  done <<<"$ANTES"
  if [ -n "$SEM_VOLTA" ]; then
    printf 'sem "down" (não dá para desfazer):\n%s' "$SEM_VOLTA" >&2
    [ "${4:-}" = --aceita-sem-volta ] || { echo "PAREI sem aplicar nada. Se o teste depende delas, rode de novo com --aceita-sem-volta e registre no relatório." >&2; exit 4; }
  fi
  SAIDA=$(sq db:migrate); RC=$?
  DEPOIS=$(pendentes)
  # aplicadas = estavam pendentes e não estão mais (registra mesmo se uma falhou no meio)
  comm -23 <(sort <<<"$ANTES") <(sort <<<"$DEPOIS") | while read -r m; do
    grep -qx "$m" "$REG" 2>/dev/null || echo "$m" >> "$REG"
  done
  # ordem de aplicação = ordem do nome (timestamp)
  [ -f "$REG" ] && sort -o "$REG" "$REG"
  echo "aplicadas por este comando (registro em $REG):"; sed 's/^/  /' "$REG" 2>/dev/null || echo "  (nenhuma)"
  [ "$RC" = 0 ] || { echo "ERRO: db:migrate falhou:" >&2; tail -20 <<<"$SAIDA" >&2; exit 1; }
  exit 0
fi

# desfazer
[ -s "$REG" ] || { echo "nada a desfazer ($REG vazio ou não existe)"; exit 0; }
FALHOU=0
while read -r m; do
  if SAIDA=$(sq db:migrate:undo --name "$m"); then echo "desfeita: $m"; sed -i "\#^$m\$#d" "$REG"
  else echo "ERRO: não consegui desfazer $m:" >&2; tail -5 <<<"$SAIDA" >&2; FALHOU=1; break; fi
done < <(sort -r "$REG")
[ "$FALHOU" = 0 ] && rm -f "$REG"
exit "$FALHOU"
