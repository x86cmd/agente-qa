# agente-qa

Agentes de QA para o Claude Code. Cada um testa um card do Jira e entrega um relatório `.md` para a QA:

| Plugin | Testa | Comando |
|---|---|---|
| `qa-card` | api e painel web (navegador) | `/qa-card:qa-card PTF-1122` |
| `qa-campo` | app Campo (emulador Android) | `/qa-campo:qa-campo PTF-1122` |

Card que muda os dois lados: rode um de cada vez. Cada um testa a sua parte e avisa no relatório que a outra existe.

Fluxo:
1. Lê o card no Jira e o diff da branch.
2. Explica a funcionalidade e propõe a lista de testes.
3. Sobe o ambiente da branch (a api da branch roda ao lado da do dev), aplica as migrations do card, entra com o usuário do local e cria os cenários no banco local.
4. Segue sozinho, sem parar para perguntar.
5. Testa cada item chamando a api e com Playwright (`qa-card`) ou com `adb` no emulador (`qa-campo`). Tira prints, mede e compara o visual. Se faltar uma ferramenta para algum teste, ele escreve uma na pasta do card.
6. Entrega a tabela de vereditos e o relatório.

## Instalar

Num terminal comum (bash ou PowerShell), fora do Claude e do VS Code:

```bash
claude plugin marketplace add x86cmd/agente-qa
claude plugin install qa-card@x86cmd-agentes     # api e painel web
claude plugin install qa-campo@x86cmd-agentes    # app Campo (só quem tem o emulador)
claude plugin list
```

Para atualizar:

```bash
claude plugin marketplace update x86cmd-agentes
claude plugin update qa-card@x86cmd-agentes
claude plugin update qa-campo@x86cmd-agentes
```

> Erro `/plugin isn't available in this environment`: o `/plugin` foi digitado no VS Code, no app ou no `claude -p`. Use os comandos acima no terminal.

## Usar

Abra o `claude` no terminal e digite:

```
/qa-card:qa-card PTF-1122
/qa-card:qa-card PTF-1122 http://localhost:3000
/qa-campo:qa-campo PTF-1122
```

## Roda em qualquer PC

Nada no agente depende de um PC específico. Cada máquina tem o seu arquivo de configuração em `~/.config/qa-card/config.env`, com a pasta dos repositórios, as portas e os nomes dos containers. Os dois plugins usam o mesmo arquivo.

**Na primeira vez**, o próprio agente prepara a máquina: ele confere o que está instalado, procura sozinho a pasta que contém `api` e `frontend` (ou `api` e `Campo`) e cria o config. Se não achar a pasta, pergunta uma vez. Depois disso ele não pergunta mais nada.

Para conferir a máquina antes, sem rodar teste nenhum, peça ao Claude: *"rode o checar-maquina.sh do qa-card"* (ou do `qa-campo`). Ele mostra o que está OK e o que falta.

### O que o PC precisa ter

| | Para quê | Sem isso |
|---|---|---|
| Claude Code | rodar o agente | não roda |
| Git, Node.js (com `npx`) e curl | ler o código, Playwright, conferir a api | não roda |
| Docker rodando, com os containers da api e do banco | ambiente local | não roda |
| Repositório `api` clonado; no `qa-card`, também o `frontend`, com `npm install` em `frontend/painel` | subir o sistema | não roda |
| `gh` CLI logado | mostrar o PR do card | acha a branch só pelo git |
| ImageMagick (`magick`) | ampliar prints | usa o zoom do navegador |
| Só no `qa-campo`: Android SDK (`adb`, emulador com o AVD do config), `sqlite3` e o repositório `Campo` | testar o app | o `qa-campo` não roda (o `qa-card` roda normal) |

Na primeira vez que o agente usar o Jira, o MCP da Atlassian abre o navegador para a pessoa autorizar com a conta dela.

**Windows:** o Claude Code no Windows roda os comandos no Git Bash, então os scripts funcionam lá. O `qa-campo` ainda não foi testado no Windows.

### Mudar a configuração

Edite `~/.config/qa-card/config.env`. Para recriar do zero, apague o arquivo e rode o agente de novo. Para usar outro arquivo, defina a variável `QA_CARD_CONFIG`.

## MCPs que os plugins configuram

- `playwright` (só no `qa-card`): navegador (versão fixa, para o comportamento não mudar sozinho).
- `atlassian`: Jira.

O GitHub é acessado pelo git (e pelo `gh` CLI, quando estiver logado). Se você já tem esses MCPs configurados com outro nome, pode ficar com eles duplicados; nesse caso, desative um dos dois em `/mcp`.

## Regras do agente

Ele trabalha sozinho do começo ao fim: não para para pedir aprovação nem confirmação.

- Testa no ambiente **local** por padrão; homologação só no `qa-card` e só se você passar a URL. Produção, nunca.
- Entra com o usuário padrão do local (`readme.md` da api).
- Cria os cenários que faltarem **só no banco local** (pela tela, pela api ou por SQL), registra tudo em `cenarios.sql` e desfaz no fim. Migrations do card sobem pelo `migrar-local.sh` e são desfeitas no fim.
- Não altera o código do dev: usa diff e worktree temporário. A api da branch sobe numa porta própria (9001), sem parar a do dev.
- Escreve as ferramentas que faltarem em `<pasta-do-card>/ferramentas/`, sem instalar programas na máquina. O relatório diz quais valem virar script do plugin.
- Só faz build local de debug; nada de `eas build` ou build de produção.
- No fim, comenta o resultado no card do Jira, com os prints e o relatório anexados. Não comenta no PR, não muda status e não faz push.
- No app, não reconecta nem abre com envio pendente sem registrar e decidir antes; e confere que o app está rodando o código do Metro da branch, não um EAS Update antigo.
- Os limites não ficam só no texto: o hook `guarda-qa.sh` bloqueia as ações proibidas enquanto a skill roda, lendo também o conteúdo dos scripts que o agente escreve, e impede escrita na pasta dos repositórios. `allowed-tools` libera os comandos de teste sem pedir permissão.
- Limpa sozinho o que subiu (api da branch, migrations, Metro, frontend, emulador, worktrees) e não escreve senha no relatório.

## Estrutura

```
.claude-plugin/marketplace.json        ← a "loja"
plugins/qa-card/                       ← api e painel web
├── .claude-plugin/plugin.json
├── .mcp.json                          ← playwright e atlassian
└── skills/qa-card/
    ├── SKILL.md              ← o fluxo
    ├── AMBIENTE.md           ← repositórios, scripts, feature flags da empresa
    ├── TECNICAS-API.md       ← api da branch, migrations, chamadas, permissão, crons, PDF
    ├── TECNICAS.md           ← como simular cenários e medir no navegador
    ├── RELATORIO-MODELO.md
    └── scripts/              ← só os comuns, abaixo
plugins/qa-campo/                      ← app Campo
├── .claude-plugin/plugin.json
├── .mcp.json                          ← atlassian
└── skills/qa-campo/
    ├── SKILL.md
    ├── AMBIENTE.md           ← build, emulador, Metro, api do app
    ├── TECNICAS-APP.md       ← como tocar e medir no emulador, offline e pendências
    ├── RELATORIO-MODELO.md
    └── scripts/              ← os comuns e mais:
        ├── preparar-app.sh         ← pré-voo: aparelho, portas, api, Metro, pendências, origem do código, ambiente
        ├── copia-app.sh            ← cópia da branch com node_modules próprio (sem misturar com a pasta do dev)
        ├── app-pendencias.sh       ← mostra modo offline e envios pendentes, sem reconectar
        ├── ler-tela.sh             ← lê a tela atual; se falhar, deixa um print em vez da leitura antiga
        ├── confere-ambiente-app.sh ← só passa se o app estiver na api local
        └── digitar-credencial.sh   ← digita o usuário do local sem a senha passar pelo comando

Scripts comuns (cada plugin tem a sua cópia, porque são instalados separados):
  adaptados a cada plugin:
    config.sh, configurar.sh, checar-maquina.sh, achar-branch.sh
  idênticos nos dois (mudou um, copie para o outro; scripts/conferir-comuns.sh confere):
    guarda-qa.sh     ← hook: bloqueia produção, push, eas build, docker destrutivo, SQL fora do local,
                       migration fora do script, instalar programas, escrever nos repositórios
    api-branch.sh    ← sobe/para a api da branch do card numa porta própria (mesma imagem e banco)
    migrar-local.sh  ← migrations da branch no banco local, com registro para desfazer
    login-api.sh     ← token do usuário padrão num arquivo, sem a senha passar pelo comando
    sql-local.sh     ← única porta de escrita no banco local (confere o destino, --safe-updates)
```

Para adaptar a outro PC, basta o config da máquina. Para adaptar a outro sistema, troque o `AMBIENTE.md` e os padrões do `scripts/config.sh`.
