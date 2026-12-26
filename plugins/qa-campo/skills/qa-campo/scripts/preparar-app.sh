#!/bin/bash
# uso: preparar-app.sh [--api-porta <porta>] [--com-pendencias]
# Pré-voo do app Campo. Rode antes do login e antes de cada item. Sai !=0 no primeiro problema, com o motivo.
# --api-porta: o app (que sempre chama a porta QA_API_PORT) passa a falar com a api da branch do card
#              nessa porta do computador (api-branch.sh). Sem ela, fala com a api do dev.
# --com-pendencias: segue mesmo com modo offline ou envio pendente. Só depois de registrar e decidir (sem ela, sai 4).
#   Os envios pendentes aceitos ficam anotados por 6h: as próximas chamadas não precisam da opção e só param se surgir outro.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
DESTINO="$QA_API_PORT"
COM_PENDENCIAS=nao
while [ $# -gt 0 ]; do
  case "$1" in
    --api-porta) DESTINO="${2:?informe a porta}"; [[ "$DESTINO" =~ ^[0-9]+$ ]] || { echo "ERRO: porta inválida" >&2; exit 2; }; shift 2;;
    --com-pendencias) COM_PENDENCIAS=sim; shift;;
    *) echo "ERRO: opção desconhecida: $1" >&2; exit 2;;
  esac
done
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
RAIZ=$(curl -s -m 20 -H 'expo-platform: android' -H 'accept: application/expo+json,application/json' "localhost:$QA_METRO_PORT/" \
  | grep -oE '"projectRoot":"[^"]+"' | head -1 | cut -d'"' -f4)
[ -n "$RAIZ" ] && [ -d "$RAIZ" ] || { echo "ERRO: não descobri de qual pasta o Metro serve o app" >&2; exit 1; }
echo "Metro serve: $RAIZ ($(git -C "$RAIZ" log -1 --format='%h %s' 2>/dev/null | cut -c1-80))"
[ "$(realpath "$RAIZ")" != "$(realpath "$QA_CAMPO_DIR")" ] || { echo "ERRO: o Metro está na pasta do dev, não na cópia da branch (copia-app.sh)" >&2; exit 1; }
[ ! -L "$RAIZ/node_modules" ] || { echo "ERRO: node_modules é um atalho; o Metro misturaria código da pasta do dev. Recrie com copia-app.sh" >&2; exit 1; }
grep -m1 -oE 'versionName=[^ ]+' <<<"$(adb shell dumpsys package "$QA_APP_PACOTE")" || { echo "ERRO: Campo não instalado" >&2; exit 1; }

# --- modo offline e envios pendentes. Vem ANTES de reabrir o app: o "Forçar modo offline" vive só na
# memória, então fechar o app já o deixa online de novo e ele pode enviar sozinho o que estava guardado.
ACEITAS="$QA_TMP/pendencias-aceitas"; mkdir -p "$QA_TMP"
PEND=$("$DIR/app-pendencias.sh"); RC=$?; echo "$PEND"
if [ $RC = 4 ] && [ $COM_PENDENCIAS = sim ]; then
  grep 'pendente(s) de envio' <<<"$PEND" > "$ACEITAS"
elif [ $RC = 4 ] && [ -n "$(find "$ACEITAS" -mmin -360 2>/dev/null)" ] && ! grep '^ACHOU' <<<"$PEND" | grep -vxFq -f "$ACEITAS"; then
  echo "pendências já aceitas nesta rodada; nada novo"; RC=0
fi
if [ $RC = 4 ] && [ $COM_PENDENCIAS = nao ]; then
  echo "PAREI antes de abrir ou reconectar o app. Registre o que apareceu, decida (TECNICAS-APP.md, \"Offline e pendências\") e rode de novo com --com-pendencias." >&2
  exit 4
fi
[ $RC = 0 ] || [ $RC = 4 ] || exit 1

# --- de onde vem o código: o dev client reabre sozinho o último projeto, que pode ser um EAS Update antigo
LINK="campo://expo-development-client/?url=http%3A%2F%2F127.0.0.1%3A$QA_METRO_PORT&disableFab=1&disableAutoLaunch=1"
origem() { # URL do último projeto que o dev client abriu
  adb exec-out run-as "$QA_APP_PACOTE" cat shared_prefs/expo.modules.devlauncher.recentyopenedapps.xml </dev/null 2>/dev/null \
    | node -e 'const x=require("fs").readFileSync(0,"utf8");let m=null;
for(const [,v] of x.matchAll(/<string name="[^"]*">([^<]*)<\/string>/g)){try{
const e=JSON.parse(v.replace(/&quot;/g,"\"").replace(/&apos;|&#39;/g,"\x27").replace(/&lt;/g,"<").replace(/&gt;/g,">").replace(/&amp;/g,"&"));
if(!m||e.timestamp>m.timestamp)m=e}catch(_){}}
process.stdout.write(m?m.url:"")'
}
origem_local() { [[ "$1" =~ ^(http|exp)://(localhost|127\.0\.0\.1|10\.0\.2\.2):$QA_METRO_PORT(/|\?|$) ]]; }
no_metro() { curl -s -m 5 "localhost:$QA_METRO_PORT/json/list" | grep -qF "$QA_APP_PACOTE"; } # o app está ligado a ESTE Metro
ORIGEM=$(origem); echo "origem do código: ${ORIGEM:-<nenhuma>}"
LIGADO=nao
if origem_local "$ORIGEM"; then for _ in 1 2 3; do no_metro && { LIGADO=sim; break; }; sleep 2; done; fi
if [ $LIGADO = nao ]; then
  echo "app não está rodando o código do Metro local; reabrindo por ele"
  adb shell am force-stop "$QA_APP_PACOTE" </dev/null
  adb logcat -c </dev/null 2>/dev/null
  adb shell "am start -a android.intent.action.VIEW -d '$LINK'" </dev/null >/dev/null
  FIM=$((SECONDS+240)) # o primeiro bundle demora
  until origem_local "$(origem)" && no_metro && adb logcat -d -s ReactNativeJS:V </dev/null 2>/dev/null | grep -q 'Running "'; do
    [ $SECONDS -lt $FIM ] || { echo "ERRO: o app não carregou o código do Metro local em 240s (veja o log do Metro e um print da tela)" >&2; exit 1; }
    sleep 3
  done
  echo "origem do código: $(origem) (reaberto)"
fi
"$DIR/confere-ambiente-app.sh"
