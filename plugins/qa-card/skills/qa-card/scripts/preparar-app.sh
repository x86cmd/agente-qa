#!/bin/bash
# Pré-voo do app Campo. Rode antes do login e antes de cada item. Sai !=0 no primeiro problema, com o motivo.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
qa_tem adb || { echo "ERRO: adb não instalado; modo app indisponível nesta máquina" >&2; exit 1; }
N=$(adb devices | grep -c 'device$'); [ "$N" = 1 ] || [ -n "${ANDROID_SERIAL:-}" ] || { echo "ERRO: esperava 1 aparelho, achei $N (defina ANDROID_SERIAL)" >&2; exit 1; }
[ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ] || { echo "ERRO: emulador não terminou o boot" >&2; exit 1; }
for p in "$QA_METRO_PORT" "$QA_API_PORT"; do grep -q "tcp:$p tcp:$p" <<<"$(adb reverse --list)" || adb reverse tcp:$p tcp:$p >/dev/null; done
echo "reverse: $(adb reverse --list | grep -oE 'tcp:[0-9]+ tcp:[0-9]+' | paste -sd' ')"
API=$(curl -s -o /dev/null -w '%{http_code}' "localhost:$QA_API_PORT/features"); echo "api local: $API"
[ "$API" = 401 ] || [ "$API" = 200 ] || { echo "ERRO: api local fora do ar (docker start $QA_API_CONTAINER)" >&2; exit 1; }
MET=$(curl -s "localhost:$QA_METRO_PORT/status"); echo "Metro: ${MET:-fora do ar}"
[ "$MET" = packager-status:running ] || { echo "ERRO: Metro da branch fora do ar" >&2; exit 1; }
grep -m1 -oE 'versionName=[^ ]+' <<<"$(adb shell dumpsys package "$QA_APP_PACOTE")" || { echo "ERRO: Campo não instalado" >&2; exit 1; }
"$DIR/confere-ambiente-app.sh"
