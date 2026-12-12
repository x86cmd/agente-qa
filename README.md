# agente-qa

Agente de QA para o Claude Code. Ele testa um card do Jira no navegador e entrega um relatório `.md` para a QA.

Fluxo:
1. Lê o card no Jira e o diff da branch.
2. Explica a funcionalidade e propõe a lista de testes.
3. **Espera você aprovar.**
4. Sobe o ambiente e **para no login**.
5. Testa cada item com Playwright, tira prints e compara o visual.
6. Entrega a tabela de vereditos e o relatório.

## Instalar

Dentro do Claude Code:

```
/plugin marketplace add x86cmd/agente-qa
/plugin install qa-card@x86cmd-agentes
```

Para atualizar: `/plugin marketplace update x86cmd-agentes`.

## Usar

```
/qa-card PTF-1122
/qa-card PTF-1122 http://localhost:3000
```

Quando instalado como plugin, o comando pode aparecer com o prefixo do plugin (`/qa-card:qa-card`).

## O que você precisa ter

- Claude Code.
- Node.js (o Playwright MCP roda com `npx`).
- `gh` CLI logado (`gh auth login`), com acesso aos repositórios da empresa.
- Na primeira vez que o agente usar o Jira, o MCP da Atlassian abre o navegador para você autorizar.
- O ambiente local rodando (api e banco), ou a URL de um preview.

## MCPs que o plugin configura

- `playwright`: navegador.
- `atlassian`: Jira.

O GitHub é acessado pelo `gh` CLI. Se você já tem esses MCPs configurados com outro nome, pode ficar com eles duplicados; nesse caso, desative um dos dois em `/mcp`.

## Regras do agente

- Não altera código: só lê o diff e usa um worktree temporário.
- Não altera dados do banco: os cenários são simulados no navegador.
- Sempre aponta o frontend para uma api explícita (local ou homologação), nunca para produção.
- Não comenta no Jira nem no PR sem pedir.
- Nunca escreve senha em relatório ou arquivo.

## Estrutura

```
.claude-plugin/marketplace.json        ← a "loja"
plugins/qa-card/
├── .claude-plugin/plugin.json
├── .mcp.json
└── skills/qa-card/
    ├── SKILL.md              ← o fluxo
    ├── AMBIENTE.md           ← repositórios, scripts, feature flags da empresa
    ├── TECNICAS.md           ← como simular cenários e medir no navegador
    └── RELATORIO-MODELO.md   ← o modelo do relatório
```

Para adaptar a outro sistema, troque o `AMBIENTE.md`.
