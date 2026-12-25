#!/bin/bash
# uso: digitar-credencial.sh email|senha [--usuario <arquivo>]
# --usuario: usuário de teste criado no banco local, em vez do padrão. Arquivo: 1ª linha e-mail, 2ª linha senha
#            (senha vazia = a mesma do usuário padrão).
# Lê o usuário padrão do readme da api local e digita no campo focado do emulador.
# A senha nunca aparece no comando que o agente escreve. Recusa digitar se o app não estiver em Local.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
README="$QA_API_README"
[ -n "$README" ] && [ -f "$README" ] || { echo "ERRO: readme da api não encontrado ('$README'); rode checar-maquina.sh" >&2; exit 1; }
case "${1:-}" in
  email) V=$(sed -n '/^Login/{n;n;p;q}' "$README" | tr -d '\r ');;
  senha) V=$(sed -n '/^Senha:/{n;n;p;q}' "$README" | tr -d '\r');;
  *) echo "uso: $0 email|senha" >&2; exit 2;;
esac
if [ "${2:-}" = --usuario ]; then
  U="${3:?informe o arquivo}"; [ -f "$U" ] || { echo "ERRO: arquivo não existe: $U" >&2; exit 1; }
  case "$1" in email) V=$(sed -n 1p "$U" | tr -d '\r ');; senha) S=$(sed -n 2p "$U" | tr -d '\r'); V="${S:-$V}";; esac
fi
[ -n "$V" ] || { echo "ERRO: não achei '$1' no readme ($README, seção Usuário padrão)" >&2; exit 1; }
"$DIR/confere-ambiente-app.sh" >/dev/null || { echo "ERRO: app não está em Local; não digito credencial" >&2; exit 1; }
case "$V" in *"'"*|*" "*) echo "ERRO: valor com aspas simples ou espaço; input text não digita isso" >&2; exit 1;; esac
adb shell "input text '$V'"
echo "ok: $1 digitado (${#V} caracteres)"
