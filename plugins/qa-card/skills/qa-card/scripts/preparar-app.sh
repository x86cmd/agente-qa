#!/bin/bash
# uso: preparar-app.sh [--api-porta <porta>]
# Pré-voo do app Campo. Rode antes do login e antes de cada item. Sai !=0 no primeiro problema, com o motivo.
# --api-porta: o app (que sempre chama a porta QA_API_PORT) passa a falar com a api da branch do card
#              nessa porta do computador (api-branch.sh). Sem ela, fala com a api do dev.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
DESTINO="$QA_API_PORT"
[ "${1:-}" = --api-porta ] && { DESTINO="${2:?informe a porta}"; [[ "$DESTINO" =~ ^[0-9]+$ ]] || { echo "ERRO: porta inválida" >&2; exit 2; }; }
qa_tem adb || { echo "ERRO: adb não instalado; modo app indisponível nesta máquina" >&2; exit 1; }
N=$(adb devices | grep -c 'device$'); [ "$N" = 1 ] || [ -n "${ANDROID_SERIAL:-}" ] || { echo "ERRO: esperava 1 aparelho, achei $N (defina ANDROID_SERIAL)" >&2; exit 1; }
[ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ] || { echo "ERRO: emulador não terminou o boot" >&2; exit 1; }
grep -q "tcp:$QA_METRO_PORT tcp:$QA_METRO_PORT" <<<"$(adb reverse --list)" || adb reverse tcp:$QA_METRO_PORT tcp:$QA_METRO_PORT >/dev/null
grep -q "tcp:$QA_API_PORT tcp:$DESTINO\b" <<<"$(adb reverse --list)" || adb reverse tcp:$QA_API_PORT tcp:$DESTINO >/dev/null
echo "reverse: $(adb reverse --list | grep -oE 'tcp:[0-9]+ tcp:[0-9]+' | paste -sd' ')"
API=$(curl -s -o /dev/null -w '%{http_code}' "localhost:$DESTINO/features"); echo "api local (porta $DESTINO): $API"
[ "$API" = 401 ] || [ "$API" = 200 ] || { echo "ERRO: api da porta $DESTINO fora do ar (dev: docker start $QA_API_CONTAINER; branch: api-branch.sh)" >&2; exit 1; }
MET=$(curl -s "localhost:$QA_METRO_PORT/status"); echo "Metro: ${MET:-fora do ar}"
[ "$MET" = packager-status:running ] || { echo "ERRO: Metro da branch fora do ar" >&2; exit 1; }
grep -m1 -oE 'versionName=[^ ]+' <<<"$(adb shell dumpsys package "$QA_APP_PACOTE")" || { echo "ERRO: Campo não instalado" >&2; exit 1; }
"$DIR/confere-ambiente-app.sh"
