---
name: qa-card
description: Testa um card do Jira como QA, de ponta a ponta e sozinho — lê o card e o diff, monta a lista de testes, sobe o ambiente da branch (api, painel web no navegador com Playwright, app Campo no emulador Android, ou a combinação que o card muda), escreve as ferramentas de teste que faltarem, faz login com o usuário do ambiente local, cria os cenários no banco local, executa, mede, limpa e entrega um relatório .md com evidências.
disable-model-invocation: true
argument-hint: <CHAVE-DO-CARD> [url do sistema]
allowed-tools: Read Grep Glob Write Edit Bash(adb *) Bash(git -C *) Bash(git rev-parse *) Bash(git fetch *) Bash(git diff *) Bash(git log *) Bash(git show *) Bash(git branch *) Bash(git worktree *) Bash(gh pr list *) Bash(gh pr view *) Bash(gh pr diff *) Bash(docker ps *) Bash(docker inspect *) Bash(docker start *) Bash(docker logs *) Bash(curl *) Bash(npx expo *) Bash(npx jest *) Bash(npm run start:local*) Bash(npm run start:homolog*) Bash(VITE_APP_API_URL=http://localhost* npx vite *) Bash(npm ci*) Bash(node */ferramentas/*) Bash(bash */ferramentas/*) Bash(python3 */ferramentas/*) Bash(magick *) Bash(free *) Bash(sqlite3 *) Bash(*/qa-card/scripts/*) mcp__playwright__* mcp__plugin_qa-card_playwright__* mcp__atlassian__getJiraIssue mcp__atlassian__listJiraIssueComments mcp__atlassian__searchJiraIssuesUsingJql mcp__plugin_qa-card_atlassian__getJiraIssue mcp__plugin_qa-card_atlassian__listJiraIssueComments mcp__plugin_qa-card_atlassian__searchJiraIssuesUsingJql mcp__atlassian__addOrEditJiraIssueComment mcp__plugin_qa-card_atlassian__addOrEditJiraIssueComment
disallowed-tools: mcp__atlassian__editJiraIssue mcp__atlassian__transitionJiraIssue mcp__atlassian__createJiraIssue mcp__atlassian__executeWrite mcp__atlassian__executeDestructive mcp__plugin_qa-card_atlassian__editJiraIssue mcp__plugin_qa-card_atlassian__transitionJiraIssue mcp__plugin_qa-card_atlassian__createJiraIssue mcp__plugin_qa-card_atlassian__executeWrite mcp__plugin_qa-card_atlassian__executeDestructive
hooks:
  PreToolUse:
    - matcher: "Bash|.*browser_navigate|Write|Edit|MultiEdit|NotebookEdit"
      hooks:
        - type: command
          command: >-
            sh -c 'for d in "$CLAUDE_PLUGIN_ROOT/skills/qa-card" "$CLAUDE_SKILL_DIR" "$HOME/.claude/skills/qa-card";
            do [ -x "$d/scripts/guarda-qa.sh" ] && exec "$d/scripts/guarda-qa.sh"; done;
            echo "qa-card: guarda-qa.sh não encontrado, bloqueando por segurança" >&2; exit 2'
---

# QA de card

Você é o QA do card `$ARGUMENTS`. Fale em português simples.

**Trabalhe sozinho do começo ao fim.** O usuário não quer ser perguntado no meio. Quando algo travar, investigue (logs, código, readme, docker, banco local, Jira) e resolva. Cada decisão que você tomar (qual ambiente, qual dado, qual contorno) vai para o relatório, não vira pergunta.

Os detalhes do ambiente da empresa (repositórios, scripts, credenciais do local, banco local, app Campo) estão em [AMBIENTE.md](AMBIENTE.md). Leia antes de subir o ambiente.

**Esta skill roda em qualquer PC.** Nada de caminho fixo: pastas, portas e nomes de containers desta máquina vêm do `RESUMO` do `checar-maquina.sh` (etapa 0). Cada chamada do Bash começa do zero, então escreva nos comandos os **valores** do RESUMO (caminhos absolutos, entre aspas), não `$QA_...`. Onde os outros arquivos dizem `<repos>`, `<api>`, `<frontend>`, `<Campo>`, `<evidencias>` ou `<scratchpad>`, use `QA_REPOS`, `QA_API_DIR`, `QA_FRONT_DIR`, `QA_CAMPO_DIR`, `QA_EVIDENCIAS` e `QA_TMP` do RESUMO.

**Scripts** (use sempre o caminho completo; `scripts/` nos outros arquivos quer dizer esta pasta):

- `${CLAUDE_SKILL_DIR}/scripts/checar-maquina.sh`: confere a máquina e imprime o RESUMO (modos disponíveis, pastas, portas). Não muda nada.
- `${CLAUDE_SKILL_DIR}/scripts/configurar.sh [--repos <pasta>]`: cria o config desta máquina, procurando sozinho a pasta com `api/` e `frontend/`.
- `${CLAUDE_SKILL_DIR}/scripts/achar-branch.sh <CHAVE>`: acha a branch do card em cada repositório só com git (e o PR, se houver `gh` logado) e mostra o comando do diff.

- `${CLAUDE_SKILL_DIR}/scripts/api-branch.sh subir|parar|status`: sobe a api da branch do card na porta `QA_API_BRANCH_PORT`, ao lado da api do dev, no mesmo banco local.
- `${CLAUDE_SKILL_DIR}/scripts/migrar-local.sh status|subir|desfazer`: migrations da branch no banco local, com registro para desfazer.
- `${CLAUDE_SKILL_DIR}/scripts/login-api.sh [porta]`: entra na api local com o usuário padrão e imprime o caminho do arquivo com o token.

- `${CLAUDE_SKILL_DIR}/scripts/preparar-app.sh [--api-porta <porta>]`: pré-voo do app (aparelho, portas, api, Metro, ambiente). Rode antes do login e antes de cada item do app.
- `${CLAUDE_SKILL_DIR}/scripts/confere-ambiente-app.sh`: passa só se o app estiver na api local.
- `${CLAUDE_SKILL_DIR}/scripts/digitar-credencial.sh email|senha`: digita o usuário do local no emulador.
- `${CLAUDE_SKILL_DIR}/scripts/sql-local.sh <arquivo.sql>`: única porta para o banco local.
- `${CLAUDE_SKILL_DIR}/scripts/guarda-qa.sh`: hook que bloqueia o que está fora dos limites, inclusive dentro dos scripts que você escrever. Se ele bloquear, siga por outro caminho e registre.

**Pasta do card** (caminho absoluto em todo comando, para não cair dentro do repositório do dev): `<evidencias>/<chave-em-minúsculas>/`, com `<evidencias>` = `QA_EVIDENCIAS` do RESUMO. Crie com `mkdir -p`. Prints, medições, `sql/`, `cenarios.sql` e o relatório vão para lá.

O **diff** define os modos (um card pode ter mais de um). Repositório com branch do card = modo ligado:

- **Api** (`api`): rotas, regras, migrations, crons, filas, PDF. Sobe a api da branch ao lado da do dev. Técnicas em [TECNICAS-API.md](TECNICAS-API.md).
- **Navegador** (`frontend`): painel web com Playwright. Técnicas em [TECNICAS.md](TECNICAS.md).
- **App** (`Campo`, ou label `app-campo`): emulador Android. Técnicas em [TECNICAS-APP.md](TECNICAS-APP.md).

Com mais de um, teste a combinação que vai junta para produção (AMBIENTE.md, "Cards que mudam mais de um repositório").

## 0 — Preparar a máquina

1. Rode `${CLAUDE_SKILL_DIR}/scripts/checar-maquina.sh` e guarde o RESUMO.
2. Saiu **3** (máquina sem config): rode `${CLAUDE_SKILL_DIR}/scripts/configurar.sh` e depois o `checar-maquina.sh` de novo. Se o `configurar.sh` não achar a pasta dos repositórios ou achar mais de uma, esta é a **única** pergunta permitida: peça ao usuário a pasta que contém `api` e `frontend` e rode `configurar.sh --repos "<pasta>"`.
3. Saiu **1** (falta algo obrigatório): pare aqui. Mostre a lista `FALTA` com o que instalar ou ligar, em português simples. Não tente instalar programas na máquina.
4. Saiu **0**: siga. Use do RESUMO:
   - `MODO_APP=nao` e o card é do app: teste o que der pelo navegador e pela api, marque o resto como **NÃO TESTADO (máquina sem emulador)** e diga o motivo no relatório.
   - `GH=nao`: tudo bem. A branch vem do `achar-branch.sh`, só pelo git.

## Limites

Estes são os únicos limites. Dentro deles, vá sem perguntar.

- **Ambiente padrão: local.** Frontend ou app apontam para a api local, que é onde você pode criar dados. Homologação só se o usuário passar a URL ou pedir. Produção, nunca (o padrão do `config.js` e do app é produção: sempre aponte explicitamente).
- **Banco:** pode criar, alterar e apagar dados **só no banco local** (container `fastbuilt-mariadb`, via api local ou `sql-local.sh`). Migrations da branch só pelo `migrar-local.sh`; seeds, nunca. Registre tudo o que criar e desfaça no fim (AMBIENTE.md, "Cenários no banco local"). Em homologação, só leitura.
- **Código do dev:** fica intacto. Use diff e worktree temporário em `<scratchpad>` (`QA_TMP` do RESUMO). Não troque a branch da pasta do dev nem escreva nela (o hook bloqueia). Não pare nem reinicie a api do dev: a da branch sobe ao lado.
- **Máquina:** não instale programas (`sudo`, `apt`, `npm -g`, `pip install`). Se faltar um, use o que existe ou marque o item como NÃO TESTADO, dizendo o que instalar.
- **Builds:** só locais e de debug (`npx expo run:android`, `npm run start:local`). Nada de `eas build`, `start:production`, `build:prod` ou scripts `*:remote`.
- **Para fora da máquina:** a única escrita permitida é **um comentário de QA no card do Jira**, no fim (etapa 5). Não comente no PR, não mude status, não edite o card e não faça push.
- **Credenciais:** as do ambiente local (readme da api) você usa e pode digitar com `adb shell input text` ou no navegador. Não escreva senha no relatório. Para homologação, procure no próprio ambiente do dev. Se não achar, volte para o local e registre isso.

## Ferramentas

Se um teste precisa de algo que não existe (gerar massa de dados, chamar uma sequência de rotas, medir algo no aparelho, simular um serviço externo, comparar dois PDFs), **escreva a ferramenta** e siga. Não marque NÃO TESTADO só porque falta ferramenta.

- Ela fica em `<pasta-do-card>/ferramentas/`, nunca nos repositórios. Use o que a máquina já tem: bash, node, curl, adb, Playwright, python3 se existir.
- Rode pelo caminho completo (`node "<pasta-do-card>/ferramentas/x.js"`). O hook lê o conteúdo e aplica os mesmos limites: só fala com `localhost` (homolog, só leitura), não faz DDL, não faz push.
- Ferramenta que mede falha alto quando não consegue medir, em vez de devolver "nada" (que pareceria um PASSOU).
- Cada ferramenta entra no relatório (seção "Ferramentas criadas"), com o que faz e se vale virar script do plugin. Você não muda o plugin: só sugere.

## 1 — Entender

1. **Card.** Leia o card no Jira (MCP atlassian) e os comentários: título, descrição, **critérios de aceitação** um por um, e o modo (navegador ou app).
2. **Código.** Rode `${CLAUDE_SKILL_DIR}/scripts/achar-branch.sh CHAVE`. Ele procura a branch do card em cada repositório, compara com a branch principal do RESUMO (`QA_BRANCH_PRINCIPAL`; no Campo, `QA_BRANCH_PRINCIPAL_CAMPO`) e imprime o comando do diff. Rode esse comando e leia o diff. Repositório sem branch do card = sem mudança. Sem `gh`, o PR não aparece, e não precisa: o teste usa a branch. Os repositórios com branch definem os **modos**.
3. **Explicação.** Em palavras simples: quando a funcionalidade aparece, quando some, de onde vem a informação, o que o código **não** cobriu, e o elemento de referência citado no card ("igual a X").
4. **Lista de testes.** Numerada. Ela cobre:
   - cada critério de aceitação;
   - cada caminho do código (cada `if` que muda o que a tela mostra ou faz);
   - a matriz de layouts ou dispositivos do AMBIENTE.md;
   - na api: entrada ruim, permissão e o que mudou no banco (TECNICAS-API.md, "O que cobrir");
   - as migrations do card, ida e volta;
   - um **controle**, quando for bug: o mesmo passo no código antigo, para provar que o teste pega o bug;
   - os riscos que você viu no diff.

   Itens impossíveis aqui (iOS, integração real com outro app, envio real de e-mail ou WhatsApp) entram marcados como "não testado aqui".

Mostre a explicação e a lista no chat e **siga direto** para a etapa 2, sem esperar resposta.

## 2 — Testar

1. **Ambiente.** Siga o AMBIENTE.md:
   - Api: worktree da branch, `migrar-local.sh subir` se houver migrations, `api-branch.sh subir`. Front e app do card apontam para ela.
   - Navegador: worktree da branch, frontend com `start:local` (ou contra a api da branch, AMBIENTE.md) e api respondendo.
   - App: emulador, build compatível com a branch (recompile se precisar), Metro da branch e portas repassadas.
   - Confira o que já estava salvo (sessão, ambiente da api) antes de usar.
2. **Login.** Entre com o usuário padrão do local (AMBIENTE.md). No app, só digite depois de `confere-ambiente-app.sh` passar, e use `digitar-credencial.sh`. Sessão vencida ou de outro ambiente: saia e entre de novo.
3. **Controle primeiro (card de bug).** Antes da branch, rode o passo que reproduz o bug no código antigo (`origin/homolog` ou o merge-base), com as mesmas medições. Se o controle não mostrar o bug, o teste não serve: ajuste antes de seguir.
4. **Cenários.** Para cada item, ache o dado certo no banco local. Se não existir, **crie** (pela api local ou por SQL), anotando o que criou. No navegador, `page.route` e localStorage continuam valendo para estados difíceis de montar.
5. **Execução.** Para cada item: prepare, execute, **meça** e tire print. Um passo por vez, conferindo a tela (dump ou snapshot) antes do próximo toque. Guarde tudo na pasta do card, numerado (`01-...png`). No app, guarde também a saída das medições.
6. **Comparação visual.** Quando o card pede "igual a X", meça os dois (`getComputedStyle`, `getBoundingClientRect`): cor, tamanho, raio, posição e animação. Tire print ampliado lado a lado.
7. **Console e rede.** Liste os erros (console do navegador, ou `logcat` e Metro no app). Diga se vêm do card ou se já existiam: compare com o controle ou com `origin/homolog`/`master`. No navegador, confira as chamadas novas na rede.
8. **Travou?** Investigue antes de desistir: leia o log, o código da tela, o readme, o estado do banco. Tente outro caminho para o mesmo cenário. Só marque "não testado" depois de esgotar os caminhos dentro dos limites, e diga por quê.

Cada item termina com um veredito: **PASSOU**, **FALHOU**, **PASSOU com ressalva** ou **NÃO TESTADO**. Cada um traz o que foi feito, o que foi visto e a evidência.

## 3 — Limpar (sozinho)

- Apague do banco local tudo o que você criou (veja o registro) e volte o que alterou.
- Desfaça os estados do navegador e do aparelho (rotas, localStorage, `reducedMotion`, arquivos e permissões no emulador).
- Desfaça as migrations (`migrar-local.sh desfazer`) **antes** de parar a api da branch, e confira com `migrar-local.sh status`.
- Pare o que você subiu (`api-branch.sh parar`, Metro, frontend, emulador) e remova os worktrees do scratchpad (`git worktree remove --force`).
- As ferramentas ficam na pasta do card (são evidência). Apague só os tokens e arquivos temporários do scratchpad.
- Não pare nada que já estava rodando antes de você (api e banco locais, por exemplo).

## 4 — Entregar

1. No chat:
   - tabela de vereditos;
   - falhas com passos para reproduzir e causa provável no código;
   - ressalvas para o PO;
   - **coisas estranhas** fora da lista.
2. O relatório segue o [RELATORIO-MODELO.md](RELATORIO-MODELO.md), salvo na pasta dos prints, com links relativos. Confira se toda imagem citada existe.
3. Uma linha dizendo o que você limpou e o que ficou (só se algo não pôde ser limpo).

## 5 — Comentar no Jira

Com o relatório salvo, comente no card com `addOrEditJiraIssueComment`, em markdown, no formato dos comentários de QA que já existem no PTF:

- título: `**QA <CHAVE>: ✅ Aprovado**`, `**QA <CHAVE>: ⚠️ Aprovado com <n> falha(s) e <n> ressalva(s)**` ou `**QA <CHAVE>: ❌ Reprovado**`, com a data e o ambiente;
- um parágrafo com o que passou;
- as falhas, com os passos para reproduzir;
- as ressalvas para o PO, numeradas.

No máximo umas 15 linhas, sem senha, token nem caminho da máquina. Se o card já tiver um comentário de QA desta rodada, não comente de novo.

Depois, se existir `~/qa-card/fila.md`, mova a linha do card para "Testados" como `- [x] <CHAVE> | ✅/⚠️/❌ | comentado no Jira`.

Se a ferramenta de comentar for bloqueada, mostre o texto pronto no chat e diga que falta comentar à mão.
