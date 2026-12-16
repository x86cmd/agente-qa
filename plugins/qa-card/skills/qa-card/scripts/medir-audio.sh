#!/bin/bash
# uso: medir-audio.sh <rotulo>
# Mostra players de áudio do Campo, quem está tocando, a sessão de mídia e o topo do foco.
# Falha alto (exit 1) em vez de mostrar "nenhum player", que pareceria um PASSOU.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
qa_tem adb || { echo "ERRO: adb não instalado; modo app indisponível nesta máquina" >&2; exit 1; }
PKG="$QA_APP_PACOTE"
[ "$(adb devices | grep -c 'device$')" = 1 ] || [ -n "${ANDROID_SERIAL:-}" ] || { echo "ERRO: precisa de exatamente 1 aparelho" >&2; exit 1; }
UID_C=$(adb shell dumpsys package $PKG | grep -m1 -oE 'appId=[0-9]+' | cut -d= -f2)
[ -n "$UID_C" ] || { echo "ERRO: $PKG não instalado" >&2; exit 1; }
AUDIO=$(adb shell dumpsys audio); MEDIA=$(adb shell dumpsys media_session)
P=$(sed -n '/  players:/,/^$/p' <<<"$AUDIO")
[ -n "$P" ] || { echo "ERRO: formato do dumpsys audio mudou (sem 'players:')" >&2; exit 1; }
echo "== ${1:-medição}  ($(date +%T))  uid=$UID_C"
echo "-- players do Campo:"; grep "u/pid:$UID_C/" <<<"$P" | grep -v SoundPool | grep -oE 'piid:[0-9]+|state:[a-z]+|usage=[A-Z_]+' | paste -sd' ' | sed 's/ piid/\npiid/g' | grep . || echo "(nenhum)"
echo "-- tocando (todos os apps):"; grep 'state:started' <<<"$P" | grep -oE 'u/pid:[0-9]+|usage=[A-Z_]+' | paste -sd' ' | grep . || echo "(nenhum)"
echo "-- sessão de mídia do Campo:"; grep -A12 "package=$PKG" <<<"$MEDIA" | grep -oE 'active=[a-z]+|state=[A-Z_]+\([0-9]\)|position=[0-9]+' | paste -sd' ' | grep . || echo "(sem sessão)"
echo "-- topo do foco:"; sed -n '/Audio Focus stack/,/^$/p' <<<"$AUDIO" | grep -oE 'pack: [a-z.]+' | tail -1 | grep . || echo "(ninguém)"
