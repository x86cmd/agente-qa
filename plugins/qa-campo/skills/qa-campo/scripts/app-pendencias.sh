#!/bin/bash
# O app está em modo offline ou tem algo guardado para enviar? Só lê: não reconecta nem envia nada.
# Sai 0 = nada; 4 = achou (mostra o quê); 1 = não conseguiu medir (não é o mesmo que "nada").
# As filas são lidas no SQLite do app, porque o aviso da tela não aparece em todas as telas.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
for c in adb sqlite3; do qa_tem "$c" || { echo "ERRO: $c não instalado" >&2; exit 1; }; done
PKG="$QA_APP_PACOTE"; ACHOU=0
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
adb exec-out run-as "$PKG" id </dev/null 2>/dev/null | grep -q '^uid=' \
  || { echo "ERRO: não consegui ler os dados do app (build não é debug ou app não instalado)" >&2; exit 1; }

# --- modo offline: vive só na memória do app, então só existe com o app aberto
if [ -n "$(adb shell pidof "$PKG" </dev/null | tr -d '\r')" ]; then
  "$DIR/ler-tela.sh" "$TMP/ui.xml" 2>/dev/null; RC=$?
  if [ $RC = 0 ] && ! grep -qF "package=\"$PKG\"" "$TMP/ui.xml"; then
    echo "AVISO: a tela na frente não é a do Campo (outro app ou caixa do sistema). Não deu para ver se está em \"Modo offline\"."
  elif [ $RC = 0 ]; then
    AVISO=$(grep -oE '(text|content-desc)="Modo offline[^"]*"' "$TMP/ui.xml" | head -1 | cut -d'"' -f2)
    if [ -n "$AVISO" ]; then echo "ACHOU: app em modo offline (\"$AVISO\")"; ACHOU=1
    else echo "modo offline: sem aviso na tela atual"; fi
  else
    echo "AVISO: não li a tela (animação). Confira no print se aparece \"Modo offline\"."
  fi
fi

# --- filas de envio, um banco por usuário que já entrou no app
# rótulo|tabela|condição. Vem das consultas de sincronização do Campo; confira lá se o app mudar.
FILAS=(
  "check-in/check-out|team_of_services|deleted_at IS NULL AND status IN ('NOT_SYNCHRONIZED','ERROR_SYNCHRONIZED','SYNCHRONIZING','PENDING_CHECK_OUT')"
  "ações e mensagens de chamado|service_request_offline_actions|deleted_at IS NULL AND status IN ('PENDING','PROCESSING')"
  "eventos de vistoria|inspection_events|synced_at IS NULL"
  "vistorias criadas no aparelho|inspection_create_actions|status IN ('PENDING','ERROR','SYNCING')"
  "resoluções de não conformidade|inspection_non_conformity_resolutions|status IN ('PENDING','ERROR','SYNCING')"
  "respostas de pesquisa|inspection_survey_responses|status IN ('PENDING','ERROR')"
  "pausas de vistoria|inspection_pauses|synced_at IS NULL"
)
mapfile -t BANCOS < <(adb exec-out run-as "$PKG" ls files/SQLite </dev/null 2>/dev/null | tr -d '\r' | grep -E '^campo-' | grep -vE -- '-(wal|shm|journal)$')
[ ${#BANCOS[@]} -gt 0 ] || echo "filas: nenhum usuário entrou no app ainda"
for b in "${BANCOS[@]}"; do
  adb exec-out run-as "$PKG" cat "files/SQLite/$b" </dev/null > "$TMP/$b" 2>/dev/null
  adb exec-out run-as "$PKG" ls "files/SQLite/$b-wal" </dev/null >/dev/null 2>&1 \
    && adb exec-out run-as "$PKG" cat "files/SQLite/$b-wal" </dev/null > "$TMP/$b-wal" 2>/dev/null
  TABELAS=$(sqlite3 "$TMP/$b" "select name from sqlite_master where type='table'" 2>/dev/null) \
    || { echo "ERRO: não consegui ler o banco do app ($b)" >&2; exit 1; }
  LIDAS=0; NO_BANCO=0
  for f in "${FILAS[@]}"; do
    IFS='|' read -r ROTULO TAB COND <<<"$f"
    grep -qx "$TAB" <<<"$TABELAS" || continue
    N=$(sqlite3 "$TMP/$b" "select count(*) from $TAB where $COND" 2>&1)
    [[ "$N" =~ ^[0-9]+$ ]] || { echo "ERRO: não consegui ler a fila $TAB ($N)" >&2; exit 1; }
    LIDAS=$((LIDAS+1))
    [ "$N" = 0 ] || { echo "ACHOU: $N pendente(s) de envio em $ROTULO ($TAB, $b)"; NO_BANCO=1; ACHOU=1; }
  done
  # Banco vazio (o app cria e ainda não migrou) não tem fila; banco com tabelas e nenhuma conhecida é formato novo.
  [ $LIDAS -gt 0 ] || [ -z "$TABELAS" ] || { echo "ERRO: nenhuma fila conhecida em $b; o app mudou?" >&2; exit 1; }
  [ $NO_BANCO = 1 ] || echo "filas: nada pendente em $b"
done
[ $ACHOU = 0 ] || exit 4
