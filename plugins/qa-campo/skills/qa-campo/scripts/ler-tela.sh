#!/bin/bash
# uso: ler-tela.sh <saida.xml>
# Lê a tela ATUAL do emulador (uiautomator). Sai 0 com o XML em <saida.xml>.
# Sai 3 se o dump falhar (tela com animação contínua: "could not get idle state"). Nesse caso não deixa
# XML nenhum e salva um print em <saida>.png: use o print. Nunca devolve a leitura anterior.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
OUT="${1:?uso: ler-tela.sh <saida.xml>}"; PNG="${OUT%.xml}.png"; REMOTO=/sdcard/qa-ui.xml
qa_tem adb || { echo "ERRO: adb não instalado" >&2; exit 1; }
rm -f "$OUT"
MSG=""
for _ in 1 2; do
  adb shell rm -f "$REMOTO" </dev/null || { echo "ERRO: não falei com o emulador" >&2; exit 1; }
  # O uiautomator pode sair 0 mesmo quando falha. Quem decide é o arquivo novo, completo.
  MSG=$(adb shell uiautomator dump "$REMOTO" </dev/null 2>&1 | tr -d '\r')
  if adb exec-out cat "$REMOTO" </dev/null > "$OUT" 2>/dev/null && grep -q '</hierarchy>' "$OUT"; then
    adb shell rm -f "$REMOTO" </dev/null
    exit 0
  fi
  rm -f "$OUT"
done
echo "AVISO: o dump da tela falhou (${MSG:-sem mensagem})." >&2
if adb exec-out screencap -p </dev/null > "$PNG" && [ -s "$PNG" ]; then echo "Use o print: $PNG" >&2
else rm -f "$PNG"; echo "ERRO: o print também falhou" >&2; exit 1; fi
exit 3
