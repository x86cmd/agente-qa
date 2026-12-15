#!/bin/bash
# Pré-voo do app Campo. Rode antes do login e antes de cada item. Sai !=0 no primeiro problema, com o motivo.
set -uo pipefail
N=$(adb devices | grep -c 'device$'); [ "$N" = 1 ] || [ -n "${ANDROID_SERIAL:-}" ] || { echo "ERRO: esperava 1 aparelho, achei $N (defina ANDROID_SERIAL)" >&2; exit 1; }
[ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ] || { echo "ERRO: emulador não terminou o boot" >&2; exit 1; }
for p in 8081 9000; do adb reverse --list | grep -q "tcp:$p tcp:$p" || adb reverse tcp:$p tcp:$p >/dev/null; done
echo "reverse: $(adb reverse --list | grep -oE 'tcp:[0-9]+ tcp:[0-9]+' | paste -sd' ')"
API=$(curl -s -o /dev/null -w '%{http_code}' localhost:9000/features); echo "api local: $API"
[ "$API" = 401 ] || [ "$API" = 200 ] || { echo "ERRO: api local fora do ar (docker start fastbuilt-api)" >&2; exit 1; }
MET=$(curl -s localhost:8081/status); echo "Metro: ${MET:-fora do ar}"
[ "$MET" = packager-status:running ] || { echo "ERRO: Metro da branch fora do ar" >&2; exit 1; }
adb shell dumpsys package com.fastbuilt.campo | grep -m1 -oE 'versionName=[^ ]+' || { echo "ERRO: Campo não instalado" >&2; exit 1; }
"$(dirname "$0")/confere-ambiente-app.sh"
