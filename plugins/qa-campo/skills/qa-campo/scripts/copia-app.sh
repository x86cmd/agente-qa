#!/bin/bash
# uso: copia-app.sh <ref> <nome>      ex.: copia-app.sh origin/PTF-1234-descricao campo-ptf-1234
# Cria em QA_TMP/<nome> um worktree do Campo com node_modules PRÓPRIO e imprime o caminho.
# Não use atalho (ln -s) para o node_modules do dev: o Metro segue o atalho, pega o App.tsx da pasta do dev
# (que pode estar em outra branch), e o build grava arquivos lá dentro.
# Dependências iguais às da pasta do dev: cópia instantânea (btrfs, xfs, apfs). Senão: npm ci (alguns minutos).
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
REF="${1:?uso: copia-app.sh <ref> <nome>}"; NOME="${2:?uso: copia-app.sh <ref> <nome>}"
[[ "$NOME" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "ERRO: nome inválido: $NOME" >&2; exit 2; }
W="$QA_TMP/$NOME"; NM="$QA_CAMPO_DIR/node_modules"
[ ! -e "$W" ] || { echo "ERRO: $W já existe (git worktree remove --force)" >&2; exit 1; }
mkdir -p "$QA_TMP"
git -C "$QA_CAMPO_DIR" worktree add --detach "$W" "$REF" >&2 || exit 1
IGUAL=sim
for f in package.json package-lock.json patches; do diff -rq "$QA_CAMPO_DIR/$f" "$W/$f" >/dev/null 2>&1 || IGUAL=nao; done
if [ $IGUAL = sim ] && [ -d "$NM" ] && { cp -a --reflink=always "$NM" "$W/node_modules" 2>/dev/null || cp -ac "$NM" "$W/node_modules" 2>/dev/null; }; then
  # saídas de build antigas guardam o caminho da pasta do dev
  find "$W/node_modules" -type d \( -path '*/android/build' -o -path '*/android/.cxx' \) -prune -exec rm -rf {} +
  echo "node_modules copiado da pasta do dev" >&2
else
  rm -rf "$W/node_modules"
  echo "dependências diferentes das da pasta do dev, ou disco sem cópia instantânea: npm ci" >&2
  (cd "$W" && npm ci --no-audit --no-fund >&2) || { echo "ERRO: npm ci falhou em $W" >&2; exit 1; }
fi
echo "$W"
