#!/bin/bash
# Cria o config.env desta máquina (~/.config/qa-card/config.env).
#
# uso:
#   configurar.sh                 # procura sozinho a pasta com os repositórios api e frontend
#   configurar.sh --repos <pasta> # usa a pasta informada
#   configurar.sh --forcar        # recria mesmo se o config já existir
#
# Sai 0 com o config criado (ou já existente). Sai 1 quando não achou a pasta: rode de novo com --repos.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPOS=""; FORCAR=0
while [ $# -gt 0 ]; do
  case "$1" in
    --repos) REPOS="${2:-}"; shift 2;;
    --forcar) FORCAR=1; shift;;
    -h|--help) sed -n '2,9p' "$0"; exit 0;;
    *) echo "opção desconhecida: $1" >&2; exit 2;;
  esac
done

ARQ="${QA_CARD_CONFIG:-$HOME/.config/qa-card/config.env}"
if [ -f "$ARQ" ] && [ "$FORCAR" = 0 ]; then
  echo "config já existe: $ARQ (use --forcar para recriar)"; exit 0
fi

eh_pasta_repos() { [ -d "$1/api/.git" ] || [ -f "$1/api/.git" ]; }

if [ -z "$REPOS" ]; then
  # Procura uma pasta que tenha api/ (repositório git) e frontend/ lado a lado.
  ACHADOS=()
  while IFS= read -r api; do
    pai="$(dirname "$api")"
    eh_pasta_repos "$pai" && [ -d "$pai/frontend" ] && ACHADOS+=("$pai")
  done < <(find "$HOME" -maxdepth 6 \( -name node_modules -o -name '.*' -o -name snap -o -name Library -o -name AppData \) -prune -o -type d -name api -print 2>/dev/null)
  if [ "${#ACHADOS[@]}" -eq 1 ]; then
    REPOS="${ACHADOS[0]}"
    echo "achei os repositórios em: $REPOS"
  elif [ "${#ACHADOS[@]}" -gt 1 ]; then
    echo "achei mais de uma pasta com api/ e frontend/:" >&2
    printf '  %s\n' "${ACHADOS[@]}" >&2
    echo "rode de novo com: $0 --repos \"<uma delas>\"" >&2; exit 1
  else
    echo "não achei uma pasta com os repositórios api/ e frontend/ dentro de $HOME." >&2
    echo "clone os repositórios e rode: $0 --repos \"<pasta que contém api e frontend>\"" >&2; exit 1
  fi
fi

REPOS="$(cd "$REPOS" 2>/dev/null && pwd)" || { echo "pasta não existe: $REPOS" >&2; exit 1; }
eh_pasta_repos "$REPOS" || { echo "aviso: $REPOS/api não é um repositório git" >&2; }

mkdir -p "$(dirname "$ARQ")"
cat > "$ARQ" <<EOF
# Configuração do agente qa-card nesta máquina. Gerado por configurar.sh em $(date +%F).
# Ajuste o que for diferente aqui. Comentários começam com #.

# Pasta que contém os repositórios api, frontend e Campo
QA_REPOS="$REPOS"

# Onde salvar prints, relatórios e cenários de cada card
QA_EVIDENCIAS="$HOME/qa-card/evidencias"

# Portas do ambiente local
QA_API_PORT=9000
QA_FRONT_PORT=3000
QA_METRO_PORT=8081

# Containers do docker local
QA_API_CONTAINER=fastbuilt-api
QA_DB_CONTAINER=fastbuilt-mariadb

# Branches principais
QA_BRANCH_PRINCIPAL=master
QA_BRANCH_PRINCIPAL_CAMPO=homolog

# App Campo (só se esta máquina tiver Android SDK e emulador)
QA_AVD=Pixel_5
# ANDROID_HOME=/caminho/do/Android/Sdk
EOF
echo "config criado: $ARQ"
echo "próximo passo: $DIR/checar-maquina.sh"
