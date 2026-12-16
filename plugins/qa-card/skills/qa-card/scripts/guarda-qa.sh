#!/bin/bash
# Hook PreToolUse da skill qa-card. Só vale enquanto a skill está ativa.
# Sai 2 = bloqueia e devolve o motivo ao agente (ele segue por outro caminho, sem perguntar ao usuário).
IN=$(cat)
# Lê o JSON do hook com node (o Playwright MCP já exige node; python3 nem sempre existe, ex.: Windows).
command -v node >/dev/null 2>&1 || { echo "qa-card: node não encontrado; bloqueando por segurança" >&2; exit 2; }
campo() { node -e 'let d={};try{d=JSON.parse(process.argv[1])}catch(e){}
const k=process.argv[2];const v=k==="tool"?d.tool_name:(d.tool_input||{})[k];
process.stdout.write(typeof v==="string"?v:"")' "$IN" "$1" 2>/dev/null; }
TOOL=$(campo tool); CMD=$(campo command); URL=$(campo url)
bloq() { echo "qa-card bloqueou: $1. Respeite os Limites do SKILL.md, siga por outro caminho e registre no relatório." >&2; exit 2; }

if [[ "$TOOL" == *browser_navigate* ]]; then
  [[ "$URL" =~ ^https?://(localhost|127\.0\.0\.1)(:|/|$) ]] && exit 0
  [[ "$URL" == *homolog* ]] && exit 0
  [[ "$URL" =~ fastbuilt\.com\.br ]] && bloq "navegar para um sistema que não é local nem homolog ($URL)"
  exit 0
fi
[ -n "$CMD" ] || exit 0
g() { grep -qE -- "$1" <<<"$CMD"; }
g 'eas +(build|submit|update)|start:production|build:prod|[a-z]+:remote\b|android:local|build:(android|ios|expo|local)' && bloq "build de produção ou na nuvem"
g 'git +push|gh +(pr|issue) +(comment|review|merge|close|edit|create|ready)|gh +api .*(-X|--method) *(POST|PATCH|PUT|DELETE)' && bloq "ação fora da máquina (push, PR, issue)"
g 'docker +compose.*(\bdown\b|--profile +migrate|\brm\b|-v\b)|docker +(volume|system|image) +(rm|prune)|docker +rm ' && bloq "comando docker destrutivo"
g '\b(mariadb|mysql)\b' && grep -qiE '\b(drop|truncate|alter|grant|create +user)\b' <<<"$CMD" && bloq "DDL no banco"
g '\b(mariadb|mysql)\b.*(-h *|--host[= ])' && ! g '(-h *|--host[= ])(localhost|127\.0\.0\.1)\b' && bloq "banco fora do container local"
g '\b(mariadb|mysql)\b' && ! g 'sql-local\.sh' && g 'docker +exec' && grep -qiE '\b(insert|update|delete|replace)\b' <<<"$CMD" && bloq "escrita no banco sem passar pelo sql-local.sh"
g '(api|tendaapi|qaapi|alpha-api|beta-api)\.fastbuilt\.com\.br' && g '(-X|--request) *(POST|PUT|PATCH|DELETE)|--data|(^| )-d ' && bloq "escrita numa api remota"
g 'emulator .*-wipe-data|adb +(-s +[^ ]+ +)?uninstall|pm +clear' && bloq "apagar dados do emulador (use o snapshot)"
exit 0
