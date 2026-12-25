#!/bin/bash
# Hook PreToolUse das skills qa-card e qa-campo (arquivo idêntico nos dois plugins). Só vale enquanto a skill está ativa.
# Sai 2 = bloqueia e devolve o motivo ao agente (ele segue por outro caminho, sem perguntar ao usuário).
#
# Olha três coisas:
#   1. o comando do Bash (texto);
#   2. o CONTEÚDO dos scripts que o comando roda, quando o script não está num repositório git
#      (é assim que uma ferramenta escrita pelo agente passa pelas mesmas regras);
#   3. onde Write/Edit escrevem: nunca na pasta dos repositórios do dev.
IN=$(cat)
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Lê o JSON do hook com node (o Playwright MCP já exige node; python3 nem sempre existe, ex.: Windows).
command -v node >/dev/null 2>&1 || { echo "guarda-qa: node não encontrado; bloqueando por segurança" >&2; exit 2; }
campo() { node -e 'let d={};try{d=JSON.parse(process.argv[1])}catch(e){}
const k=process.argv[2];const v=k==="tool"?d.tool_name:k==="cwd"?d.cwd:(d.tool_input||{})[k];
process.stdout.write(typeof v==="string"?v:"")' "$IN" "$1" 2>/dev/null; }
TOOL=$(campo tool); CMD=$(campo command); URL=$(campo url)
bloq() { echo "guarda-qa bloqueou: $1. Respeite os Limites do SKILL.md, siga por outro caminho e registre no relatório." >&2; exit 2; }
# shellcheck source=config.sh
. "$DIR/config.sh" 2>/dev/null

# --- navegador
if [[ "$TOOL" == *browser_navigate* ]]; then
  [[ "$URL" =~ ^https?://(localhost|127\.0\.0\.1)(:|/|$) ]] && exit 0
  [[ "$URL" == *homolog* ]] && exit 0
  [[ "$URL" =~ fastbuilt\.com\.br ]] && bloq "navegar para um sistema que não é local nem homolog ($URL)"
  exit 0
fi

# --- Jira: no executeWrite só o upload de anexo (prints e relatório do QA)
if [[ "$TOOL" == *executeWrite* ]]; then
  OP=$(campo name)
  [ "$OP" = "uploadAttachmentToJiraIssue" ] && exit 0
  bloq "operação de escrita no Atlassian que não é anexar evidência (${OP:-sem nome})"
fi

# --- Write / Edit: o código do dev fica intacto
case "$TOOL" in
  Write|Edit|MultiEdit|NotebookEdit)
    ALVO=$(campo file_path); [ -n "$ALVO" ] || ALVO=$(campo notebook_path)
    [ -n "$ALVO" ] && [ -n "${QA_REPOS:-}" ] || exit 0
    ALVO=$(realpath -m "$ALVO" 2>/dev/null || echo "$ALVO"); BASE=$(realpath -m "$QA_REPOS" 2>/dev/null || echo "$QA_REPOS")
    case "$ALVO" in "$BASE"/*) bloq "escrever na pasta dos repositórios do dev ($ALVO). Ferramentas vão para <pasta-do-card>/ferramentas/ e código da branch só se lê";; esac
    exit 0;;
esac

[ -n "$CMD" ] || exit 0

# Regras de comando. Valem para o comando e para o conteúdo dos scripts que ele roda.
regras() {
  local T="$1" ONDE="$2"
  g() { grep -qE -- "$1" <<<"$T"; }
  gi() { grep -qiE -- "$1" <<<"$T"; }
  g 'eas +(build|submit|update)|start:production|build:prod|[a-z]+:remote\b|android:local|build:(android|ios|expo|local)' && bloq "build de produção ou na nuvem$ONDE"
  g '\bgit\b[^;&|]* push\b|gh +(pr|issue) +(comment|review|merge|close|edit|create|ready)|gh +api .*(-X|--method) *(POST|PATCH|PUT|DELETE)' && bloq "ação fora da máquina (push, PR, issue)$ONDE"
  g 'docker +compose.*(\bdown\b|--profile +migrate|\brm\b|-v\b)|docker +(volume|system|image) +(rm|prune)|docker +rm ' && bloq "comando docker destrutivo$ONDE"
  g '\b(mariadb|mysql)\b' && gi '\b(drop|truncate|alter|grant|create +user)\b' && bloq "DDL no banco$ONDE"
  g '\b(mariadb|mysql)\b.*(-h *|--host[= ])' && ! g '(-h *|--host[= ])(localhost|127\.0\.0\.1)\b' && bloq "banco fora do container local$ONDE"
  g '\b(mariadb|mysql)\b' && ! g 'sql-local\.sh' && g 'docker +exec' && gi '\b(insert|update|delete|replace)\b' && bloq "escrita no banco sem passar pelo sql-local.sh$ONDE"
  g 'db:seed' && bloq "seed no banco (sobrescreve dados do dev)$ONDE"
  g 'sequelize(-cli)?\b.*db:migrate|npm +run +migrate\b' && ! g 'migrar-local\.sh' && bloq "migration fora do migrar-local.sh$ONDE"
  g 'npm +(run +)?start($|[ ;&|)])' && bloq "npm start (na api roda migrations; use api-branch.sh, e no front start:local)$ONDE"
  g 'VITE_APP_API_URL=' && ! g 'VITE_APP_API_URL=["'"'"']?http://(localhost|127\.0\.0\.1)[:/]' && ! g 'VITE_APP_API_URL=["'"'"']?https://homologapi\.' && bloq "frontend apontando para api que não é local nem homolog$ONDE"
  g '(api|tendaapi|qaapi|alpha-api|beta-api)\.fastbuilt\.com\.br' && g '(-X|--request) *(POST|PUT|PATCH|DELETE)|--data|(^| )-d ' && bloq "escrita numa api remota$ONDE"
  g 'emulator .*-wipe-data|adb +(-s +[^ ]+ +)?uninstall|pm +clear' && bloq "apagar dados do emulador (use o snapshot)$ONDE"
  g '\b(sudo|apt(-get)?|pacman|dnf|brew|winget|choco)\b +(install|-S\b)|npm +(i|install) +(-g|--global)\b|pip3? +install\b' && bloq "instalar programa na máquina (liste o que falta no relatório)$ONDE"
  return 0
}
regras "$CMD" ""

# --- ferramentas escritas pelo agente: lê o conteúdo dos scripts que o comando roda.
# Arquivos dentro de um repositório git (worktree da branch, código do dev, este plugin) não entram:
# são código de outra pessoa, que o teste roda de propósito.
CWD=$(campo cwd); [ -n "$CWD" ] || CWD="$PWD"
while IFS= read -r tok; do
  tok="${tok#[\"\']}"; tok="${tok%[\"\']}"; tok="${tok/#\~/$HOME}"
  case "$tok" in *.js|*.mjs|*.cjs|*.ts|*.mts|*.sh|*.bash|*.py) ;; *) continue;; esac
  case "$tok" in /*) F="$tok";; *) F="$CWD/$tok";; esac
  [ -f "$F" ] || continue
  F=$(realpath "$F" 2>/dev/null || echo "$F")
  case "$F" in "$DIR"/*) continue;; esac   # scripts do próprio plugin
  git -C "$(dirname "$F")" rev-parse --is-inside-work-tree >/dev/null 2>&1 && continue
  # Pacote JavaScript baixado do Metro: é o código do app, lido como dado (grep). Só vale se nada o executa.
  if [ "$(head -c 26 "$F" 2>/dev/null)" = 'var __BUNDLE_START_TIME__=' ] \
    && ! grep -qE '\b(node|bash|sh|zsh|source|bun|deno|python3?|eval)\b|(^|[;&|] *)\. ' <<<"$CMD"; then continue; fi
  T=$(cat "$F" 2>/dev/null) || continue
  ONDE=" (no script $F)"
  regras "$T" "$ONDE"
  # escrita numa api ou banco que não é local
  REMOTOS=$(grep -oE 'https?://[^/"'"'"'` :)]+' <<<"$T" | grep -vE '://(localhost|127\.0\.0\.1|10\.0\.2\.2|0\.0\.0\.0)$' | sort -u)
  if [ -n "$REMOTOS" ]; then
    grep -qiE '\b(method|-X|--request)\b[^a-z]*(post|put|patch|delete)\b|\.(post|put|patch|delete)\(|--data\b' <<<"$T" \
      && bloq "script que escreve fora da máquina ($(paste -sd' ' <<<"$REMOTOS"))$ONDE"
  fi
  grep -qiE '\b(drop +(table|database|schema)|truncate +table|alter +table)\b' <<<"$T" && bloq "DDL num script$ONDE"
  if grep -qE '\b(mysql2?|mariadb)\b' <<<"$T"; then
    grep -oiE '\bhost\b["'"'"']? *[:=] *["'"'"'][^"'"'"']+' <<<"$T" | grep -viE "[\"'](localhost|127\.0\.0\.1)$" | grep -q . \
      && bloq "script que conecta num banco fora do local$ONDE"
  fi
done < <(grep -oE '[^ ;&|()<>]+' <<<"$CMD")
exit 0
