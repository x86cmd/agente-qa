#!/bin/bash
# Confere se esta máquina consegue rodar o qa-card e diz o que falta.
# Não muda nada na máquina.
#
# Sai 0: pronta para testar api e navegador.
# Sai 1: falta algo obrigatório (a lista diz o que fazer).
# Sai 3: esta máquina ainda não tem config (rode configurar.sh).
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"

FALTAS=0
ok()    { printf '  OK     %s\n' "$*"; }
falta() { printf '  FALTA  %s\n' "$*"; FALTAS=$((FALTAS+1)); }
aviso() { printf '  AVISO  %s\n' "$*"; }
eh_git() { git -C "$1" rev-parse --git-dir >/dev/null 2>&1; }

echo "== qa-card: checagem da máquina"
if [ ! -f "$QA_CONFIG_FILE" ] && [ -z "${QA_REPOS:-}" ]; then
  echo "  FALTA  config desta máquina ($QA_CONFIG_FILE)"
  echo "         rode: $DIR/configurar.sh   (ou com --repos \"<pasta que contém api e frontend>\")"
  exit 3
fi
ok "config: $QA_CONFIG_FILE"

echo "-- obrigatório (modo navegador)"
for c in git node npx curl; do qa_tem "$c" && ok "$c" || falta "$c não instalado"; done
if qa_tem docker; then
  if docker info >/dev/null 2>&1; then ok "docker rodando"; else falta "docker instalado, mas o serviço não está rodando (abra o Docker Desktop ou: sudo systemctl start docker)"; fi
else
  falta "docker não instalado"
fi
for par in "api:$QA_API_DIR" "frontend:$QA_FRONT_DIR"; do
  nome="${par%%:*}"; caminho="${par#*:}"
  if [ -n "$caminho" ] && eh_git "$caminho"; then ok "repositório $nome: $caminho"; else falta "repositório $nome não encontrado em '${caminho:-<vazio>}' (clone ou ajuste QA_REPOS no config)"; fi
done
if [ -n "${QA_FRONT_DIR:-}" ] && [ -d "$QA_FRONT_DIR/painel" ]; then
  [ -d "$QA_FRONT_DIR/painel/node_modules" ] && ok "dependências do frontend instaladas" || aviso "frontend sem node_modules (rode npm install em $QA_FRONT_DIR/painel)"
fi
if [ -n "${QA_API_README:-}" ] && [ -f "$QA_API_README" ]; then
  grep -q '^Senha:' "$QA_API_README" && ok "usuário padrão no readme da api" || aviso "readme da api sem a seção do usuário padrão (Login / Senha:)"
else
  falta "readme da api não encontrado (${QA_API_README:-<vazio>})"
fi
if qa_tem docker && docker info >/dev/null 2>&1; then
  for ct in "$QA_DB_CONTAINER" "$QA_API_CONTAINER"; do
    est=$(docker inspect -f '{{.State.Running}}' "$ct" 2>/dev/null || echo naoexiste)
    case "$est" in
      true) ok "container $ct rodando";;
      false) aviso "container $ct parado (o agente liga com docker start)";;
      *) falta "container $ct não existe (na pasta da api: docker compose --profile api up -d)";;
    esac
  done
fi
if qa_tem docker && docker inspect "$QA_API_CONTAINER" >/dev/null 2>&1; then
  FONTE=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/app"}}{{.Source}}{{end}}{{end}}' "$QA_API_CONTAINER")
  [ -z "$FONTE" ] || [ -f "$FONTE/package.json" ] || aviso "container $QA_API_CONTAINER monta uma pasta sem o código ($FONTE) e não vai subir; no lugar dele use api-branch.sh com um worktree da api (porta $QA_API_BRANCH_PORT)"
  ok "imagem da api para subir a branch do card: $(docker inspect -f '{{.Config.Image}}' "$QA_API_CONTAINER")"
fi
B=$(curl -s -o /dev/null -m 3 -w '%{http_code}' "localhost:$QA_API_BRANCH_PORT/features" 2>/dev/null || true)
[ "$B" = 000 ] || aviso "porta $QA_API_BRANCH_PORT (api da branch) já está ocupada; ajuste QA_API_BRANCH_PORT no config ou pare o que está lá"
API=$(curl -s -o /dev/null -m 5 -w '%{http_code}' "localhost:$QA_API_PORT/features" 2>/dev/null || true)
case "$API" in 200|401) ok "api local respondendo na porta $QA_API_PORT";; *) aviso "api local não responde na porta $QA_API_PORT (o agente tenta ligar os containers)";; esac

echo "-- opcional"
GH=nao
if qa_tem gh; then
  if gh auth status >/dev/null 2>&1; then GH=sim; ok "gh logado (acha o PR do card)"; else aviso "gh instalado, mas sem login (gh auth login); vou achar a branch só pelo git"; fi
else
  aviso "gh não instalado; vou achar a branch só pelo git"
fi
qa_tem magick && ok "magick (ampliar prints)" || aviso "magick não instalado; prints ampliados usam o zoom do navegador"

NAV=sim; [ "$FALTAS" -gt 0 ] && NAV=nao
cat <<EOF

== RESUMO (use estes valores nos comandos)
MODO_NAVEGADOR=$NAV
GH=$GH
QA_REPOS=$QA_REPOS
QA_API_DIR=$QA_API_DIR
QA_FRONT_DIR=$QA_FRONT_DIR
QA_EVIDENCIAS=$QA_EVIDENCIAS
QA_TMP=$QA_TMP
QA_API_PORT=$QA_API_PORT
QA_API_BRANCH_PORT=$QA_API_BRANCH_PORT
QA_FRONT_PORT=$QA_FRONT_PORT
QA_API_CONTAINER=$QA_API_CONTAINER
QA_DB_CONTAINER=$QA_DB_CONTAINER
QA_BRANCH_PRINCIPAL=$QA_BRANCH_PRINCIPAL
EOF
[ "$FALTAS" -eq 0 ] || { echo; echo "faltam $FALTAS itens obrigatórios (veja FALTA acima)."; exit 1; }
exit 0
