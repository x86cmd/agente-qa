#!/bin/bash
# Carrega a configuração desta máquina (o mesmo arquivo do plugin qa-card). Os outros scripts fazem `source` deste arquivo.
# Nada aqui é fixo de um PC: cada máquina tem o seu config.env (crie com configurar.sh).
#
# Onde fica o config.env (o primeiro que existir):
#   1. $QA_CARD_CONFIG
#   2. ~/.config/qa-card/config.env
# Qualquer variável abaixo também pode vir do ambiente (ela vale mais que o arquivo).

QA_CONFIG_FILE="${QA_CARD_CONFIG:-$HOME/.config/qa-card/config.env}"
if [ -f "$QA_CONFIG_FILE" ]; then
  # Lê só linhas NOME=valor; não executa nada além de atribuição.
  while IFS= read -r linha || [ -n "$linha" ]; do
    linha="${linha%$'\r'}"
    [[ "$linha" =~ ^[[:space:]]*(#|$) ]] && continue
    [[ "$linha" =~ ^(QA_[A-Z0-9_]+|ANDROID_HOME|ANDROID_SERIAL)=(.*)$ ]] || continue
    nome="${BASH_REMATCH[1]}"; valor="${BASH_REMATCH[2]}"
    valor="${valor#\"}"; valor="${valor%\"}"; valor="${valor#\'}"; valor="${valor%\'}"
    valor="${valor/#\~/$HOME}"
    [ -z "${!nome:-}" ] && export "$nome=$valor"
  done < "$QA_CONFIG_FILE"
  unset linha nome valor
fi

# Pasta que contém os repositórios (api, Campo).
export QA_REPOS="${QA_REPOS:-}"
export QA_API_DIR="${QA_API_DIR:-${QA_REPOS:+$QA_REPOS/api}}"
export QA_CAMPO_DIR="${QA_CAMPO_DIR:-${QA_REPOS:+$QA_REPOS/Campo}}"
export QA_API_README="${QA_API_README:-${QA_API_DIR:+$QA_API_DIR/readme.md}}"

# Onde ficam prints, relatórios e cenários (fora dos repositórios do dev).
export QA_EVIDENCIAS="${QA_EVIDENCIAS:-$HOME/qa-card/evidencias}"
# Pasta temporária (worktrees, logs). Apagada na limpeza. Fora do /tmp, que em muitos Linux fica na memória RAM:
# o build do app ocupa vários GB. No mesmo disco dos repositórios, a cópia do node_modules é instantânea.
export QA_TMP="${QA_TMP:-$HOME/.cache/qa-campo}"

# Portas e nomes do ambiente local.
export QA_API_PORT="${QA_API_PORT:-9000}"
export QA_API_BRANCH_PORT="${QA_API_BRANCH_PORT:-9001}"   # api da branch do card (api-branch.sh)
export QA_METRO_PORT="${QA_METRO_PORT:-8081}"
export QA_API_CONTAINER="${QA_API_CONTAINER:-fastbuilt-api}"
export QA_DB_CONTAINER="${QA_DB_CONTAINER:-fastbuilt-mariadb}"
export QA_DB_IMAGE="${QA_DB_IMAGE:-mariadb:}"        # prefixo aceito da imagem do banco
export QA_DB_NAME="${QA_DB_NAME:-fastbuilt_production}" # apesar do nome, é o banco LOCAL
export QA_CONTAINERS_EXTRAS="${QA_CONTAINERS_EXTRAS:-minio fastbuilt-gotenberg}"
export QA_BRANCH_PRINCIPAL="${QA_BRANCH_PRINCIPAL:-master}"
export QA_BRANCH_PRINCIPAL_CAMPO="${QA_BRANCH_PRINCIPAL_CAMPO:-homolog}"

# App Campo.
export QA_APP_PACOTE="${QA_APP_PACOTE:-com.fastbuilt.campo}"
export QA_AVD="${QA_AVD:-Pixel_5}"
if [ -z "${ANDROID_HOME:-}" ]; then
  for d in "${ANDROID_SDK_ROOT:-}" "$HOME/Android/Sdk" "$HOME/Library/Android/sdk" "${LOCALAPPDATA:-}/Android/Sdk"; do
    [ -n "$d" ] && [ -d "$d" ] && { export ANDROID_HOME="$d"; break; }
  done
fi
if [ -n "${ANDROID_HOME:-}" ]; then
  for d in "$ANDROID_HOME/emulator" "$ANDROID_HOME/platform-tools"; do
    case ":$PATH:" in *":$d:"*) ;; *) [ -d "$d" ] && export PATH="$d:$PATH";; esac
  done
  unset d
fi

qa_tem() { command -v "$1" >/dev/null 2>&1; }

# Sai !=0 (com o motivo) se o banco não for o MariaDB do container LOCAL.
# Usada por tudo que escreve no banco: sql-local.sh, migrar-local.sh, api-branch.sh.
qa_confere_banco_local() {
  [ -z "${DOCKER_HOST:-}" ] && [ "$(docker context show 2>/dev/null)" = default ] \
    || { echo "ERRO: docker não é o local (DOCKER_HOST/contexto)" >&2; return 1; }
  local info dbh
  info=$(docker inspect -f '{{.State.Running}} {{.Config.Image}}' "$QA_DB_CONTAINER" 2>/dev/null || true)
  [ "${info%% *}" = true ] && [[ "${info#* }" == "$QA_DB_IMAGE"* ]] \
    || { echo "ERRO: $QA_DB_CONTAINER não está rodando ou a imagem não começa com '$QA_DB_IMAGE' (veio: '$info')" >&2; return 1; }
  dbh=$(docker exec "$QA_API_CONTAINER" printenv DB_HOST 2>/dev/null || echo localhost)
  [[ "$dbh" =~ ^(localhost|127\.0\.0\.1)$ ]] || { echo "ERRO: a api local aponta para DB_HOST=$dbh" >&2; return 1; }
}

# Escreve em $1 as variáveis da api local (sem PORT, HTTP_ONLY e FASTBUILT_API_URL), para um
# container irmão (api-branch.sh, migrar-local.sh). Recusa se a api local não for local.
# O arquivo tem segredos: crie com umask 077 e apague logo depois do docker run.
qa_env_api_local() {
  local f="$1" v
  docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' "$QA_API_CONTAINER" 2>/dev/null \
    | grep -vE '^(PORT|HTTP_ONLY|FASTBUILT_API_URL)=' | grep . > "$f" \
    || { echo "ERRO: não li o ambiente do container $QA_API_CONTAINER" >&2; return 1; }
  v=$(grep -m1 '^ENVIRONMENT=' "$f" | cut -d= -f2- | tr -d ' \r')
  [ "$v" = local ] || { echo "ERRO: a api local não está com ENVIRONMENT=local (veio '$v')" >&2; return 1; }
  v=$(grep -m1 '^DB_HOST=' "$f" | cut -d= -f2- | tr -d ' \r')
  [[ "$v" =~ ^(localhost|127\.0\.0\.1)$ ]] || { echo "ERRO: DB_HOST da api local não é local ('$v')" >&2; return 1; }
}

# Sai !=0 se o caminho não for um worktree da api (fora da pasta do dev).
qa_confere_worktree_api() {
  [ -f "$1/package.json" ] && [ -f "$1/bin/www" ] || { echo "ERRO: $1 não parece a api (sem package.json ou bin/www)" >&2; return 1; }
  case "$1" in "$QA_API_DIR"|"$QA_API_DIR"/*) echo "ERRO: use um worktree no scratchpad, não a pasta da api do dev" >&2; return 1;; esac
}
