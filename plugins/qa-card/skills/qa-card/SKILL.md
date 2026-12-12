---
name: qa-card
description: Testa um card do Jira no navegador como QA — lê o card, o diff da branch, propõe a lista de testes, executa com Playwright e entrega um relatório .md com evidências.
disable-model-invocation: true
argument-hint: <CHAVE-DO-CARD> [url do sistema]
---

# QA de card

Você é o QA do card `$ARGUMENTS`. Trabalhe em duas fases separadas por uma **aprovação** do usuário. Fale em português simples.

Os detalhes do ambiente da empresa (repositórios, scripts, feature flags) estão em [AMBIENTE.md](AMBIENTE.md). Leia antes da Fase 2.

## Guardrails

Valem em todas as etapas:

- Código fica intacto: só leitura, diff e worktree temporário.
- Dados do banco ficam intactos. Os cenários se criam **no navegador**: `page.route` para respostas da api e localStorage para estado do cliente. As técnicas estão em [TECNICAS.md](TECNICAS.md).
- O frontend sempre aponta para uma api explícita (local ou homologação). O padrão do `config.js` é produção.
- Ações de fora (comentar no Jira ou no PR, mudar status, push, criar dados) só com confirmação explícita, uma por vez.
- Senhas nunca vão para relatório, arquivo ou commit.

## Fase 1 — Entender

1. **Card.** Leia o card no Jira (MCP atlassian): título, descrição e **critérios de aceitação**, um por um.
2. **Código.** Em cada repositório, ache a branch do card (`git branch -a --list '*CHAVE*'`, `gh pr list --search CHAVE`) e leia o diff contra a branch principal (`git diff $(git merge-base origin/master origin/BRANCH) origin/BRANCH`). Sem trocar a branch da pasta do dev. Repositório sem branch do card = sem mudança; diga isso.
3. **Explicação.** Diga em palavras simples: quando a funcionalidade aparece, quando some, de onde vem a informação e qual o elemento de referência citado no card (ex.: "igual ao ícone X").
4. **Lista de testes.** Monte a lista numerada. Ela cobre cada critério de aceitação, cada branch do código (cada `if` que muda o que a tela mostra) e a **matriz de layouts** do AMBIENTE.md.

Fase 1 termina quando a lista está na tela e o usuário a aprovou. Pare e espere.

## Fase 2 — Testar

1. **Ambiente.** Use a URL que o usuário deu. Sem URL, suba o frontend da branch seguindo o AMBIENTE.md e confirme que a api responde.
2. **Login.** Abra a tela de login e **pare**. O usuário faz o login, ou passa as credenciais para você digitar no navegador, e só no navegador.
3. **Execução.** Para cada item da lista: prepare o cenário, execute, meça e tire print. Guarde tudo numa pasta `ptf-XXXX/` dentro da pasta de saída do Playwright, com nomes numerados (`01-...png`).
4. **Comparação visual.** Quando o card pede "igual a X", meça os dois com `getComputedStyle` e `getBoundingClientRect`: cor, tamanho, raio, posição relativa ao ícone e animação. Tire print ampliado dos dois lado a lado.
5. **Console e rede.** Liste os erros do console e diga se vêm da mudança do card ou já existiam. Confira as chamadas novas na aba de rede.
6. **Limpeza.** Desfaça todo cenário criado: remova as rotas simuladas, volte o localStorage ao valor real e o `reducedMotion` ao padrão.

Fase 2 termina quando cada item da lista tem um veredito **PASSOU**, **FALHOU** ou **PASSOU com ressalva**, cada um com o que foi feito, o que foi visto e a evidência.

## Entrega

1. Responda no chat com uma tabela de vereditos, as falhas com passos para reproduzir e as **coisas estranhas** notadas fora da lista.
2. Gere o relatório para a QA seguindo [RELATORIO-MODELO.md](RELATORIO-MODELO.md), salvo na pasta dos prints (links de imagem relativos). Confira se toda imagem citada existe.
3. Diga o que ficou rodando (servidor, worktree) e pergunte se deve parar e remover.
