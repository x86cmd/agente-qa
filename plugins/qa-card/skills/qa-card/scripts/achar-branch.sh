#!/bin/bash
# uso: achar-branch.sh <CHAVE-DO-CARD>
# Acha a branch do card em cada repositório (api, frontend, Campo) só com git.
# Se o gh estiver logado, mostra também o PR. Não muda nada: só git fetch e leitura.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.sh
. "$DIR/config.sh"
CHAVE="${1:?uso: achar-branch.sh <CHAVE-DO-CARD>}"
[[ "$CHAVE" =~ ^[A-Za-z][A-Za-z0-9]*-[0-9]+$ ]] || { echo "ERRO: chave inválida: $CHAVE" >&2; exit 2; }

GH=nao; qa_tem gh && gh auth status >/dev/null 2>&1 && GH=sim
ACHOU=0
for par in "api:$QA_API_DIR:$QA_BRANCH_PRINCIPAL" "frontend:$QA_FRONT_DIR:$QA_BRANCH_PRINCIPAL" "Campo:$QA_CAMPO_DIR:$QA_BRANCH_PRINCIPAL_CAMPO"; do
  IFS=: read -r nome caminho principal <<<"$par"
  [ -n "$caminho" ] && git -C "$caminho" rev-parse --git-dir >/dev/null 2>&1 || { echo "== $nome: repositório não existe nesta máquina (pulando)"; continue; }
  echo "== $nome ($caminho)"
  git -C "$caminho" fetch --quiet --prune origin 2>/dev/null || echo "   aviso: git fetch falhou (sem rede ou sem acesso); usando o que já está baixado"
  mapfile -t BR < <(git -C "$caminho" branch -r --list "origin/*" --format='%(refname:short)' | grep -i -- "$CHAVE" || true)
  if [ "${#BR[@]}" -eq 0 ]; then
    echo "   sem branch do card (= sem mudança neste repositório)"
  else
    for b in "${BR[@]}"; do
      base=$(git -C "$caminho" merge-base "origin/$principal" "$b" 2>/dev/null || true)
      if [ -z "$base" ]; then echo "   branch: $b  (aviso: não achei origin/$principal para comparar)"; continue; fi
      n=$(git -C "$caminho" diff --name-only "$base" "$b" | wc -l | tr -d ' ')
      echo "   branch: $b  ($n arquivos mudados contra origin/$principal)"
      echo "   diff:   git -C \"$caminho\" diff $base $b"
      ACHOU=1
    done
  fi
  if [ "$GH" = sim ]; then
    (cd "$caminho" && gh pr list --state all --search "$CHAVE" --json number,title,state,headRefName,url \
      --template '{{range .}}   PR #{{.number}} [{{.state}}] {{.title}} ({{.headRefName}}) {{.url}}{{"\n"}}{{end}}' 2>/dev/null) \
      || echo "   aviso: gh não conseguiu listar PRs aqui"
  fi
done
[ "$GH" = sim ] || echo "(gh indisponível: PRs não listados; a branch acima basta para o teste)"
[ "$ACHOU" = 1 ] || echo "nenhuma branch com '$CHAVE' nos repositórios. Confira o nome da branch no card ou no PR."
exit 0
