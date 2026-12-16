#!/bin/bash
# Carrega a configuração desta máquina. Os outros scripts fazem `source` deste arquivo.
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

# Pasta que contém os repositórios (api, frontend, Campo).
export QA_REPOS="${QA_REPOS:-}"
export QA_API_DIR="${QA_API_DIR:-${QA_REPOS:+$QA_REPOS/api}}"
export QA_FRONT_DIR="${QA_FRONT_DIR:-${QA_REPOS:+$QA_REPOS/frontend}}"
export QA_CAMPO_DIR="${QA_CAMPO_DIR:-${QA_REPOS:+$QA_REPOS/Campo}}"
export QA_API_README="${QA_API_README:-${QA_API_DIR:+$QA_API_DIR/readme.md}}"

# Onde ficam prints, relatórios e cenários (fora dos repositórios do dev).
export QA_EVIDENCIAS="${QA_EVIDENCIAS:-$HOME/qa-card/evidencias}"
# Pasta temporária (worktrees, logs). Apagada na limpeza.
export QA_TMP="${QA_TMP:-${TMPDIR:-/tmp}/qa-card}"

# Portas e nomes do ambiente local.
export QA_API_PORT="${QA_API_PORT:-9000}"
export QA_FRONT_PORT="${QA_FRONT_PORT:-3000}"
export QA_METRO_PORT="${QA_METRO_PORT:-8081}"
export QA_API_CONTAINER="${QA_API_CONTAINER:-fastbuilt-api}"
export QA_DB_CONTAINER="${QA_DB_CONTAINER:-fastbuilt-mariadb}"
export QA_DB_IMAGE="${QA_DB_IMAGE:-mariadb:}"        # prefixo aceito da imagem do banco
export QA_DB_NAME="${QA_DB_NAME:-fastbuilt_production}" # apesar do nome, é o banco LOCAL
export QA_CONTAINERS_EXTRAS="${QA_CONTAINERS_EXTRAS:-minio fastbuilt-gotenberg}"
export QA_BRANCH_PRINCIPAL="${QA_BRANCH_PRINCIPAL:-master}"
export QA_BRANCH_PRINCIPAL_CAMPO="${QA_BRANCH_PRINCIPAL_CAMPO:-homolog}"

# App Campo (opcional).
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
