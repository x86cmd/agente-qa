# Revisão da skill `qa-card` (plugin `x86cmd-agentes`)

Data: 2026-12-15. Escopo: todos os arquivos do repositório `agente-qa` (marketplace, README, `plugin.json`, `.mcp.json`, `SKILL.md`, `AMBIENTE.md`, `TECNICAS.md`, `TECNICAS-APP.md`, `RELATORIO-MODELO.md`, `medir-audio.sh`), comparados com as docs oficiais e com o que aconteceu no card PTF-1190. Também conferi o código do Campo e da api quando a skill depende dele.

## Resumo

A skill está bem organizada: `SKILL.md` curto (78 linhas), referências a um nível só, `disable-model-invocation: true` e `claude plugin validate` passando. O problema é que, agora que ela roda **sem perguntas**, os limites dela são só texto: nenhuma permissão, hook ou script impede a ação errada. Quatro riscos se destacam: (1) o login no app pode mandar a credencial local para **produção e Tenda**; (2) a senha acaba escrita na linha de comando e no histórico da conversa; (3) a escrita no banco `fastbuilt_production` não confere qual banco é de fato; (4) a instrução `docker compose up -d` não sobe a api. Quase todos os tropeços do PTF-1190 (emulador caindo, sessão antiga, `adb reverse` faltando, toques embaralhados) se resolvem com um **pré-voo em script** que confere o ambiente antes de cada fase e falha com uma mensagem clara.

---

## Alta prioridade

### A1. O login no app pode mandar a credencial local para produção e Tenda

**Problema.** Em `AMBIENTE.md` (seção "Api do app"), a ordem é: tocar 5 vezes na logo, escolher **Local** e só então conferir "no print que o ambiente escolhido aparece **antes de entregar a tela para o usuário logar**". Em `TECNICAS-APP.md` ("Login"), o agente já digita `$EMAIL` e `$SENHA` direto. Essa frase foi escrita para quando o usuário fazia o login. Agora quem loga é o agente, e nada manda conferir o ambiente antes de digitar a senha.

**Por que importa.** No código do Campo, `getBaseUrl()` cai em produção quando `API_ENV` está vazio (`src/services/api/client/index.ts`, `default: return "https://api.fastbuilt.com.br"`). E `login()` em `src/contexts/AuthContext/index.tsx` faz isto quando a base é produção: `Promise.all([apiLogin(...), loginTenda(...)])`. Então um toque que erra a logo, um `pm clear` ou um `adb install` limpo bastam para o agente enviar o usuário e a senha do local para **dois servidores de produção**. Também existe a chave `@InspectionApp:apiUrl`, que tem precedência sobre `API_ENV`.

**Correção.** Torne a conferência um passo obrigatório antes de digitar qualquer credencial, feito por script e não por print:

```bash
# confere-ambiente-app.sh — sai 1 se o app NÃO estiver apontando para a api local
PKG=com.fastbuilt.campo; TMP=$(mktemp -d)
adb exec-out run-as $PKG cat databases/RKStorage     > "$TMP/rk.db"
adb exec-out run-as $PKG cat databases/RKStorage-wal > "$TMP/rk.db-wal" 2>/dev/null
ENV=$(sqlite3 "$TMP/rk.db" "select value from catalystLocalStorage where key='API_ENV'")
URL=$(sqlite3 "$TMP/rk.db" "select value from catalystLocalStorage where key='@InspectionApp:apiUrl'")
echo "API_ENV=${ENV:-<vazio=produção>} apiUrl=${URL:-<vazio>}"
[ "$ENV" = local ] && { [ -z "$URL" ] || [[ "$URL" =~ ^http://(127\.0\.0\.1|localhost|10\.0\.2\.2): ]]; } || exit 1
```

Regra para o `SKILL.md`: **"Se `confere-ambiente-app.sh` falhar, não digite credenciais. Troque o ambiente para Local e rode o script de novo."** A cópia do arquivo para o PC evita depender do `sqlite3` dentro do emulador. A imagem é `google_apis` e deve ter `sqlite3`, mas isso não está garantido.

### A2. A senha vai parar na linha de comando e no histórico

**Problema.** `AMBIENTE.md` ensina `SENHA=$(sed ...)` num bloco e `TECNICAS-APP.md` usa `adb shell "input text '$SENHA'"` em outro. `AMBIENTE.md` ("Cenários no banco local") usa `mariadb -uroot -p"$MYSQL_ROOT_PASSWORD"`.

**Por que importa.** No Claude Code, a ferramenta Bash roda cada comando num processo separado: "Environment variables don't persist. An `export` in one command won't be available in the next." ([tools-reference](https://code.claude.com/docs/en/tools-reference)). Na prática, `$SENHA` está vazia na chamada seguinte. Então o agente faz o que é natural: cola a senha literal no comando, que fica no histórico da conversa e na lista de processos. A doc do MariaDB diz: "Specifying a password on the command line should be considered insecure" ([MariaDB client](https://mariadb.com/docs/server/clients-and-utilities/mariadb-client/mariadb-command-line-client)). Além disso, `input text` quebra com espaço, aspas e `&`. No PTF-1190 isso aparece como "os campos às vezes ficam vazios".

**Correção.** Um script que lê o readme e digita sozinho, sem que a senha passe pelo texto do comando:

```bash
# digitar-credencial.sh email|senha  — lê do readme da api e digita no campo focado
README="/home/usuario/Documentos/X/trabalho/repositorios fast/src/api/readme.md"
case "$1" in
  email) V=$(sed -n '/^Login/{n;n;p;q}' "$README" | tr -d '\r ');;
  senha) V=$(sed -n '/^Senha:/{n;n;p;q}' "$README" | tr -d '\r');;
  *) echo "uso: $0 email|senha" >&2; exit 2;;
esac
[ -n "$V" ] || { echo "não achei '$1' no readme (seção Usuário padrão)" >&2; exit 1; }
"$(dirname "$0")/confere-ambiente-app.sh" >/dev/null || { echo "app não está em Local: não digito" >&2; exit 1; }
ESC=$(printf '%s' "$V" | sed -e 's/[\\'"'"'"&|<>;()$`!*?#~ ]/\\&/g' -e 's/\\ /%s/g')
adb shell input text "$ESC"
echo "ok ($1 digitado, ${#V} caracteres)"
```

No banco, troque `-p"$MYSQL_ROOT_PASSWORD"` por um arquivo de opções dentro do container (`--defaults-extra-file`), como a própria doc do MariaDB recomenda. Ou chame tudo por meio do `sql-local.sh` do item A4.

### A3. Os limites existem só em texto: nada impede a ação proibida

**Problema.** `SKILL.md` ("Limites") lista as proibições: produção, `eas build`, comentar no Jira ou no PR, push. Mas o frontmatter só tem `name`, `description`, `disable-model-invocation` e `argument-hint`. O plugin não tem `hooks/`, e a skill não usa `allowed-tools`, `disallowed-tools` nem `hooks`.

**Por que importa.** Com "não pergunte nada", o único freio é o modelo lembrar da regra no meio de uma sessão longa. A doc é direta: "Permission rules are enforced by Claude Code, not by the model. Instructions in your prompt or `CLAUDE.md` shape what Claude tries to do, but they don't change these rules." ([permissions](https://code.claude.com/docs/en/permissions)). E: "If a rule must hold every time [...] add it to the plugin as a hook" ([plugins/components](https://code.claude.com/docs/en/plugins/components)). Há também o lado oposto: sem `allowed-tools`, cada `adb`, `git worktree` ou `docker ps` gera um pedido de permissão. Isso quebra a autonomia que o usuário pediu.

**Correção.** No frontmatter da skill (campos documentados em [skills](https://code.claude.com/docs/en/skills)):

```yaml
---
name: qa-card
description: ...
disable-model-invocation: true
argument-hint: <CHAVE-DO-CARD> [url do sistema]
allowed-tools: Read Grep Glob Bash(adb *) Bash(git fetch *) Bash(git diff *) Bash(git log *) Bash(git worktree *) Bash(git branch *) Bash(gh pr list *) Bash(gh pr view *) Bash(docker ps *) Bash(docker inspect *) Bash(ffmpeg *) Bash(magick *) mcp__plugin_qa-card_playwright__* mcp__plugin_qa-card_atlassian__getJiraIssue
disallowed-tools: mcp__plugin_qa-card_atlassian__addOrEditJiraIssueComment mcp__plugin_qa-card_atlassian__editJiraIssue mcp__plugin_qa-card_atlassian__transitionJiraIssue mcp__plugin_qa-card_atlassian__createJiraIssue mcp__plugin_qa-card_atlassian__executeWrite mcp__plugin_qa-card_atlassian__executeDestructive mcp__atlassian__addOrEditJiraIssueComment mcp__atlassian__editJiraIssue mcp__atlassian__transitionJiraIssue mcp__atlassian__createJiraIssue mcp__atlassian__executeWrite mcp__atlassian__executeDestructive
hooks:
  PreToolUse:
    - matcher: Bash
      hooks:
        - type: command
          command: "\"${CLAUDE_PLUGIN_ROOT}\"/skills/qa-card/guarda-qa.sh"
    - matcher: mcp__plugin_qa-card_playwright__browser_navigate
      hooks:
        - type: command
          command: "\"${CLAUDE_PLUGIN_ROOT}\"/skills/qa-card/guarda-qa.sh"
---
```

Notas:
- Ferramentas MCP de plugin se chamam `mcp__plugin_<plugin>_<servidor>__<ferramenta>` ([plugins/components](https://code.claude.com/docs/en/plugins/components)). O usuário também tem um `atlassian` próprio (`mcp__atlassian__*`), por isso as duas formas aparecem acima. Confira os nomes exatos em `/mcp`.
- Hooks no frontmatter só valem enquanto a skill está ativa ("these don't run before you or Claude invoke the skill", [hooks](https://code.claude.com/docs/en/hooks)). Assim, não atrapalham o resto do dia. A doc garante `${CLAUDE_PLUGIN_ROOT}` em hooks de plugin. Teste se ele também resolve no frontmatter. Se não resolver, use `${CLAUDE_SKILL_DIR}` ou mova o hook para `hooks/hooks.json` com o matcher estreito.
- `allowed-tools` não vence o modo automático: "the classifier can block a Bash or PowerShell command listed in `allowed-tools`" ([skills](https://code.claude.com/docs/en/skills)).
- Para bloquear, use exit 2 ou `permissionDecision: "deny"` ([hooks](https://code.claude.com/docs/en/hooks)).

O `guarda-qa.sh` (sem `jq`, que não está instalado nesta máquina):

```bash
#!/bin/bash
# PreToolUse da skill qa-card. Sai 2 = bloqueia e explica ao agente.
IN=$(cat)
campo() { python3 -I -c 'import json,sys
d=json.loads(sys.argv[1]); k=sys.argv[2]
print(d.get("tool_name","") if k=="tool" else d.get("tool_input",{}).get(k,""))' "$IN" "$1"; }
TOOL=$(campo tool); CMD=$(campo command); URL=$(campo url)
bloq() { echo "qa-card bloqueou: $1. Siga o limite do SKILL.md e registre no relatório." >&2; exit 2; }
PROD='api\.fastbuilt\.com\.br|tendaapi\.fastbuilt|homologapi\.fastbuilt|alpha-api\.fastbuilt|beta-api\.fastbuilt|qaapi\.fastbuilt'
if [[ "$TOOL" == *browser_navigate ]]; then
  [[ "$URL" =~ ^https?://(localhost|127\.0\.0\.1)(:|/|$) ]] && exit 0     # local
  [[ "$URL" == *homolog* ]] && exit 0                                    # homologação (só leitura, regra do SKILL.md)
  [[ "$URL" == *fastbuilt.com.br* ]] && bloq "navegar para produção ($URL)"
  exit 0
fi
grep -qE 'eas +(build|submit|update)|start:production|build:prod|:remote\b|android:local' <<<"$CMD" && bloq "build de produção ou na nuvem"
grep -qE 'git +push|gh +(pr|issue) +(comment|review|merge|close|edit|create)|gh +api .*-X *(POST|PATCH|PUT|DELETE)' <<<"$CMD" && bloq "ação fora da máquina"
grep -qE 'docker +compose.*(down|--profile +migrate|\brm\b)|docker +(volume|system) +(rm|prune)|docker +rm ' <<<"$CMD" && bloq "docker destrutivo"
grep -qE 'mariadb|mysql' <<<"$CMD" && grep -qiE '\b(drop|truncate|alter|grant|create +user)\b' <<<"$CMD" && bloq "DDL no banco"
grep -qE '(mariadb|mysql)\b.*(-h *|--host[= ])' <<<"$CMD" && ! grep -qE -- '(-h *|--host[= ])(localhost|127\.0\.0\.1)\b' <<<"$CMD" && bloq "banco fora do container local"
grep -qE "$PROD" <<<"$CMD" && grep -qE -- '-X *(POST|PUT|PATCH|DELETE)|--data|\s-d\s' <<<"$CMD" && bloq "escrita em api remota"
grep -qE 'emulator .*-wipe-data|adb +(-s +\S+ +)?uninstall' <<<"$CMD" && bloq "apagar dados do emulador (use snapshot)"
exit 0
```

O agente não precisa perguntar nada: quando o hook bloqueia, ele recebe o motivo e segue por outro caminho. A doc avisa que padrões de Bash são frágeis ("Bash permission patterns that try to constrain command arguments are fragile", [permissions](https://code.claude.com/docs/en/permissions)). Por isso o hook é a camada principal e as regras `deny` são a segunda.

### A4. A escrita no banco não confere qual banco é

**Problema.** `AMBIENTE.md` diz que `fastbuilt_production` "apesar do nome é a **local**" e manda rodar SQL com `docker exec -i fastbuilt-mariadb ...`. A skill também manda criar cenários "pela api local", sem conferir para onde a api local escreve.

**Por que importa.** O nome do banco é igual ao de produção, então a única garantia é *onde* ele está. Hoje está certo: `docker context` = `default`, `DOCKER_HOST` vazio, o container usa `mariadb:11.8.6` em `network_mode: host`, e o `docker-compose.yml` da api força `DB_HOST: localhost`. Mas nada disso é conferido na hora. Basta um `DOCKER_HOST` apontando para outra máquina, um contexto docker trocado ou um `.env` editado para que a api "local" escreva num banco remoto. Num fluxo autônomo, ninguém vê isso acontecer.

**Correção.** Um `sql-local.sh` como única porta de escrita. Ele confere o destino, registra a operação e roda em modo seguro:

```bash
# sql-local.sh <arquivo.sql>  — só roda no MariaDB do container local
set -euo pipefail
[ -z "${DOCKER_HOST:-}" ] && [ "$(docker context show)" = default ] || { echo "docker não é o local" >&2; exit 1; }
[ "$(docker inspect -f '{{.State.Running}} {{.Config.Image}}' fastbuilt-mariadb)" = "true mariadb:11.8.6" ] \
  || { echo "fastbuilt-mariadb não é o container esperado" >&2; exit 1; }
DBH=$(docker exec fastbuilt-api printenv DB_HOST 2>/dev/null || echo localhost)
[[ "$DBH" =~ ^(localhost|127\.0\.0\.1)$ ]] || { echo "a api local aponta para DB_HOST=$DBH" >&2; exit 1; }
docker exec -i fastbuilt-mariadb sh -c \
  'printf "[client]\nuser=root\npassword=%s\n" "$MYSQL_ROOT_PASSWORD" > /tmp/.qa.cnf; \
   mariadb --defaults-extra-file=/tmp/.qa.cnf --safe-updates --batch fastbuilt_production; rc=$?; rm -f /tmp/.qa.cnf; exit $rc' < "$1"
```

`--safe-updates` recusa `UPDATE`/`DELETE` sem chave ([MariaDB client](https://mariadb.com/docs/server/clients-and-utilities/mariadb-client/mariadb-command-line-client)). Em `AMBIENTE.md`, troque o bloco `docker exec ...` por "Escreva o SQL num arquivo em `<pasta-do-card>/sql/NN-item.sql` e rode `${CLAUDE_SKILL_DIR}/sql-local.sh` nele". O hook do item A3 bloqueia `mariadb -h <host remoto>` e DDL.

### A5. `docker compose up -d` não sobe a api

**Problema.** `AMBIENTE.md` ("Api e banco locais"): "Se estiverem parados, suba com `docker compose up -d` na pasta da api".

**Por que importa.** No `docker-compose.yml` da api, o serviço `api` (`fastbuilt-api`) está em `profiles: [api]`. Sem `--profile api`, o comando sobe só `mariadb` e `minio`. A api continua fora, o agente vê "Network Error" e começa a improvisar. A improvisação natural é `--profile migrate`, que roda `db-setup`/`db-seed` (`setup-database2.sh` faz `source /scripts/company.sql; source /scripts/seed.sql`) e mexe nos dados do dev. O `api` também tem `build:`, e o `up` pode reconstruir a imagem.

**Correção.** Use o caminho menos invasivo e deixe-o explícito:

```bash
# containers já existem: só religar, sem recriar nem rebuildar
docker start fastbuilt-mariadb minio fastbuilt-gotenberg fastbuilt-api
# se algum não existir: docker compose --profile api up -d --no-build
# NUNCA: --profile migrate, down, -v, volume rm   (o guarda-qa.sh bloqueia)
until [ "$(curl -s -o /dev/null -w '%{http_code}' localhost:9000/features)" = 401 ]; do sleep 3; done
```

Lembrete para a limpeza: "Não pare nada que já estava rodando". Anote o que estava parado e foi ligado para pará-lo de novo no fim.

### A6. O estado herdado do emulador e do app não é conferido de forma confiável

**Problema.** No PTF-1190: `adb install -r` manteve a sessão antiga apontando para a api local, faltava o `adb reverse tcp:9000` e a sessão venceu e deslogou no meio do teste. `AMBIENTE.md` já cita cada um desses pontos, mas em lugares diferentes e como prosa ("Confira o que já estava salvo").

**Por que importa.** A doc do `pm install` confirma: "`-r`: Reinstall an existing app, keeping its data" ([adb](https://developer.android.com/tools/adb)). Cada fato solto é um lugar onde o agente pode esquecer um passo. Sem perguntas, o esquecimento só aparece como falso "FALHOU" ou como "NÃO TESTADO" depois de muito tempo perdido.

**Correção.** Um único `preparar-app.sh` que imprime um checklist e falha no primeiro problema. O `SKILL.md` diz: "Rode antes do login e de novo antes de cada item do app".

```bash
# preparar-app.sh — pré-voo do app. Sai !=0 com o motivo.
set -uo pipefail
N=$(adb devices | grep -c 'device$'); [ "$N" = 1 ] || { echo "esperava 1 aparelho, achei $N (use ANDROID_SERIAL)"; exit 1; }
[ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ] || { echo "emulador não terminou o boot"; exit 1; }
for p in 8081 9000; do adb reverse --list | grep -q "tcp:$p tcp:$p" || adb reverse tcp:$p tcp:$p; done
adb reverse --list
curl -s -o /dev/null -w 'api local: %{http_code}\n' localhost:9000/features
curl -s localhost:8081/status; echo " <- Metro"
"$(dirname "$0")/confere-ambiente-app.sh" || { echo "app fora do ambiente Local"; exit 1; }
adb shell dumpsys package com.fastbuilt.campo | grep -m1 versionName
```

Duas regras para acompanhar o script:
- **Sessão:** "No início, saia e entre de novo (token novo). Antes de cada item, se o dump mostrar a tela de login, rode `preparar-app.sh`, entre de novo e **refaça o item inteiro**, anotando no relatório."
- **Estado do aparelho:** tire um snapshot antes de mexer e volte a ele no fim, em vez de desfazer item por item. A doc do emulador diz que um snapshot restaura "all contents of the system, user data, and SD card images" e que dá para criá-lo pelo console com `avd snapshot save name` ([emulator-commandline](https://developer.android.com/studio/run/emulator-commandline)). Por exemplo: `adb emu avd snapshot save qa-antes-ptf-XXXX` no começo e `adb emu avd snapshot load qa-antes-ptf-XXXX` na limpeza. Isso devolve o mp3, as permissões do YouTube Music, as animações e o estado do app de uma vez. Confira se funciona junto com `-no-snapshot-save`, que a skill usa ao ligar.

O `adb reverse` aceita `--list`, `--remove` e `--remove-all` ([adb manual](https://android.googlesource.com/platform/packages/modules/adb/+/refs/heads/master/docs/user/adb.1.md)).

### A7. O emulador caiu durante o build Gradle de 35 minutos

**Problema.** `AMBIENTE.md` liga o emulador primeiro (passo 1) e só depois, se precisar, compila (`npx expo run:android ... # ~35 min`). Para o caso de o emulador cair, a única instrução é "religue-o e instale na mão".

**Por que importa.** Esta máquina tem 31 GiB e nenhum swap. O AVD usa 2 GiB (`hw.ramSize=2048`), o Gradle usa `-Xmx2048m` com `org.gradle.parallel=true`, e ainda rodam Kotlin daemon, Metro, Docker e o navegador. Sem swap, quem estoura memória é morto pelo kernel, e o emulador (qemu) é um alvo grande. Foram 35 minutos sem ninguém perceber a queda.

**Correção.**
1. **Compile antes de ligar o emulador.** `npx expo run:android` aceita `--binary <path>`, que pula o build e só instala, e também `--no-bundler` ([Expo CLI](https://docs.expo.dev/more/expo-cli/)). Fluxo: `npx expo prebuild -p android` no worktree, depois `cd android && ./gradlew assembleDebug --max-workers=2 -Dorg.gradle.jvmargs=-Xmx2g`, `./gradlew --stop`, ligar o emulador e instalar com `npx expo run:android --binary android/app/build/outputs/apk/debug/app-debug.apk`. Os nomes `org.gradle.workers.max` e `org.gradle.jvmargs` estão em [Gradle build environment](https://docs.gradle.org/current/userguide/build_environment.html).
2. **Confira a memória antes:** `free -m`. Se a memória disponível for menor que ~8 GB, registre no relatório e use menos workers.
3. **Vigie em vez de esperar.** Use a ferramenta `Monitor` ([tools-reference](https://code.claude.com/docs/en/tools-reference)) sobre `adb get-state` ou sobre o `emulator.log`. Assim a queda aparece na hora. Depois de uma queda, rode `journalctl -k | grep -i oom` e registre a causa.
4. Se for preciso ligar o emulador durante o build, use `-memory 2048` ([emulator-commandline](https://developer.android.com/studio/run/emulator-commandline)).

---

## Média prioridade

### M1. Toques no player nativo se embaralham e a engrenagem do Expo cobre o "Menu"

**Problema.** `TECNICAS-APP.md` contorna os dois problemas na mão: "Toque no Menu pela parte de cima do bounds (ex.: y≈140)" e "cada toque mostra ou esconde os controles. Faça **um toque por passo**".

**Por que importa.** Coordenadas fixas e toques que alternam estado são a principal fonte de veredito falso num teste sem ninguém olhando.

**Correção.**
- **Esconder a engrenagem na origem.** A doc do dev client tem parâmetros para o link: no formato antigo (SDK 57 e anteriores, que é o caso do Campo com `expo ~57.0.27`), `disableFab=1` e `disableAutoLaunch=1`. Esses dois "keep updating the saved settings". No SDK 58+, há `__expo_disable_fab=1` e `EXPO_NO_DEV_MENU=1` ([development-workflows](https://docs.expo.dev/develop/development-builds/development-workflows/)). Link sugerido:
  `campo://expo-development-client/?url=http%3A%2F%2F127.0.0.1%3A8081&disableFab=1&disableAutoLaunch=1`
  Como a configuração fica salva, anote isso na limpeza (ou volte o snapshot do item A6).
- **Desligar animações no começo, como a doc do Android recomenda contra testes instáveis** ([Espresso setup](https://developer.android.com/training/testing/espresso/setup)), e voltar os valores no fim:
  `adb shell settings put global window_animation_scale 0` (e `transition_animation_scale` e `animator_duration_scale`).
- **No player, preferir comandos que não dependem de onde tocar:** `adb shell input keyevent KEYCODE_MEDIA_PLAY_PAUSE`, `cmd media_session dispatch ...` (já usados para áudio) e `adb shell dumpsys window | grep mCurrentFocus` para saber se está em `FullscreenPlayerActivity`. A doc do expo-video diz que "native controls are always enabled in fullscreen mode" e que, no Android, "the JS runtime is paused when the `VideoView` is in fullscreen mode" ([expo-video](https://docs.expo.dev/versions/latest/sdk/video/)). Logo, em tela cheia, só dá para medir pelo lado nativo (dumpsys), não por logs de JS.
- **Alternativa ao adb cru: Maestro.** O Maestro roda fluxos YAML (`tapOn`, `assertVisible`), tem "built-in flakiness tolerance and automatic waiting" e traz um servidor MCP (`maestro mcp`) ([github.com/mobile-dev-inc/maestro](https://github.com/mobile-dev-inc/maestro)). Em React Native, "The best practice is to use the `testID` property, which Maestro maps to a unique `id`" ([Maestro React Native](https://docs.maestro.dev/platform-support/react-native)). Ele exige Java 17+ e uma instalação via `curl | bash`. Hoje o player (`CategoryOrientationVideosPanel/index.tsx`) não tem `testID`. Sugestão: deixar como teste piloto. Não troque o adb agora. Primeiro proponha ao time `testID` nos botões principais, que já ajudam até o `uiautomator dump` (viram `resource-id`).

### M2. O "controle" com o código de homolog é opcional e vem depois

**Problema.** `SKILL.md` lista o controle como um item da lista ("um **controle**, quando for bug"), e `AMBIENTE.md` explica como trocar o Metro. No PTF-1190, o controle foi o que provou o bug, mas a skill não diz quando fazê-lo nem o que medir.

**Por que importa.** Sem controle, um "PASSOU" pode só significar que o teste não pega o bug.

**Correção.** No `SKILL.md`, etapa 2: "**Card de bug: comece pelo controle.** Rode o passo que reproduz o bug no código de `origin/homolog` (ou no merge-base) **antes** da branch, com as mesmas medições (`medir-audio.sh`, prints). Se o controle não mostrar o bug, o teste não serve: ajuste o teste antes de seguir. Se a branch muda algo nativo (dependência, `app.json`, `patches/`), o controle precisa da build antiga. Registre isso no relatório como limite."

### M3. Dados exigidos pela api só aparecem quando a tela falha

**Problema.** No PTF-1190, o modal de vídeos exigia `readonly_properties.orientation_videos_count > 0`. Agora isso está documentado em `AMBIENTE.md`, mas só para esse caso. A regra geral ("ache o dado certo no banco local. Se não existir, crie") só é aplicada quando o agente já está na tela.

**Por que importa.** Cada dado que falta custa um ciclo navegar, falhar, investigar e voltar. No app, ainda há o detalhe da vistoria que "veio desatualizada" e precisa ser baixada de novo.

**Correção.** Um passo novo no fim da etapa 1: "**Dados exigidos.** Para cada item, liste do diff as condições que a tela testa (campos `readonly_properties.*`, flags, status). Antes de abrir a tela, confira pela api local (`curl` com o token do login) que a resposta já traz esse valor. Se não trouxer, crie o dado (tela > api > `sql-local.sh`), confirme de novo na api e só então vá para a tela. No app, depois de criar, baixe a vistoria de novo." Esse é o padrão "plan-validate-execute" do guia da Anthropic ([best practices](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices)).

### M4. `medir-audio.sh` pode falhar em silêncio e virar um veredito falso

**Problema.** Em `medir-audio.sh`:
- Se o app não estiver instalado ou houver dois aparelhos, `UID_C` fica vazio e `grep "u/pid:$UID_C/"` não acha nada. A saída parece "nenhum player do Campo", que é exatamente o resultado de **PASSOU** num bug de "volta a tocar sozinho".
- O script chama `dumpsys audio` três vezes, e o estado pode mudar entre as chamadas.
- `TECNICAS-APP.md` diz "Use o script pronto `medir-audio.sh` (nesta pasta)", mas o agente não sabe onde fica "esta pasta" no cache do plugin.

**Por que importa.** O guia da Anthropic pede "Scripts solve problems rather than defer to Claude" e "Error handling is explicit and helpful" ([best practices](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices)). Num teste de áudio, a medição *é* o veredito.

**Correção.**

```bash
#!/bin/bash
# uso: medir-audio.sh <rotulo>
set -uo pipefail
PKG=com.fastbuilt.campo
[ "$(adb devices | grep -c 'device$')" = 1 ] || { echo "ERRO: precisa de exatamente 1 aparelho" >&2; exit 1; }
UID_C=$(adb shell dumpsys package $PKG | grep -m1 -oE 'appId=[0-9]+' | cut -d= -f2)
[ -n "$UID_C" ] || { echo "ERRO: $PKG não instalado" >&2; exit 1; }
AUDIO=$(adb shell dumpsys audio)          # uma captura só
MEDIA=$(adb shell dumpsys media_session)
echo "== $1  ($(date +%T))  uid=$UID_C"
P=$(sed -n '/  players:/,/^$/p' <<<"$AUDIO")
[ -n "$P" ] || { echo "ERRO: formato do dumpsys audio mudou (sem 'players:')" >&2; exit 1; }
echo "-- players do Campo:"; grep "u/pid:$UID_C/" <<<"$P" | grep -v SoundPool | grep -oE 'piid:[0-9]+|state:[a-z]+|usage=[A-Z_]+' | paste -sd' ' || echo "(nenhum)"
echo "-- tocando (todos):"; grep 'state:started' <<<"$P" | grep -oE 'u/pid:[0-9]+|usage=[A-Z_]+' | paste -sd' ' || echo "(nenhum)"
echo "-- sessão do Campo:"; grep -A12 "package=$PKG" <<<"$MEDIA" | grep -oE 'active=[a-z]+|state=[A-Z_]+\([0-9]\)' | paste -sd' ' || echo "(sem sessão)"
echo "-- topo do foco:"; sed -n '/Audio Focus stack/,/^$/p' <<<"$AUDIO" | grep -oE 'pack: [a-z.]+' | tail -2 | paste -sd' '
```

No `SKILL.md` (onde a substituição acontece), cite o caminho completo: `${CLAUDE_SKILL_DIR}/medir-audio.sh` ("Use it to reference bundled scripts", [skills](https://code.claude.com/docs/en/skills)). As variáveis do plugin "aren't present in the environment of commands Claude runs through the Bash tool", e por isso precisam aparecer escritas no Markdown ([manifest reference](https://code.claude.com/docs/en/plugins/manifest-reference)). Faça o mesmo com os scripts novos (A1, A2, A4, A6).

### M5. Configuração do Playwright MCP: versão solta, perfil persistente, sem bloqueio de produção

**Problema.** `.mcp.json`: `["@playwright/mcp@latest", "--viewport-size", "1440,1000"]`.

**Por que importa.**
- O perfil padrão é **persistente**: "keeps logged-in state between sessions", em `~/.cache/ms-playwright/mcp-{channel}-{workspace-hash}` ([playwright-mcp](https://github.com/microsoft/playwright-mcp)). É o mesmo tipo de problema do app no PTF-1190: sessão velha de homolog ou de outro usuário reaparecendo.
- `@latest` muda a cada sessão. `TECNICAS.md` depende de nomes de ferramenta como `browser_run_code_unsafe`, que podem mudar sem aviso.
- O `config.js` do painel cai em `https://api.fastbuilt.com.br` sem variável. Nada no navegador impede requisições para produção.
- O formato documentado do viewport é `"1280x720"`. A forma com vírgula ainda é aceita pela versão em cache (0.0.87), mas só como legado.

**Correção.**

```json
"playwright": {
  "command": "npx",
  "args": ["@playwright/mcp@0.0.87", "--isolated", "--viewport-size", "1440x1000",
           "--output-dir", "/home/usuario/Documentos/X/trabalho/repositorios fast/src/.playwright-mcp",
           "--blocked-origins", "https://api.fastbuilt.com.br;https://tendaapi.fastbuilt.com.br"]
}
```

`--isolated` mantém o perfil em memória. Se quiser reaproveitar um login, use `--storage-state`. `--blocked-origins` é uma camada a mais, não uma garantia: o README avisa que a lista de origens "does not serve as a security boundary". A garantia de verdade vem do hook do item A3 sobre `browser_navigate`. Atualize a versão fixada de propósito, junto com um teste.

### M6. A pasta de evidências depende de onde a sessão foi aberta

**Problema.** `SKILL.md` e `TECNICAS*.md` usam o caminho relativo `.playwright-mcp/ptf-XXXX/`. Os prints do app são gravados por `adb exec-out screencap -p > .playwright-mcp/...`, ou seja, relativo ao cwd do Bash.

**Por que importa.** Se a sessão abrir em `src/Campo` (como esta), os prints, o `cenarios.sql` e o relatório vão para dentro do repositório do dev. Nem `Campo/.gitignore` nem `frontend/.gitignore` ignoram `.playwright-mcp`. Isso contradiz "Código do dev: fica intacto". A pasta certa hoje (`src/.playwright-mcp`) só é usada quando o cwd é `src`.

**Correção.** No começo do `SKILL.md`: "Pasta do card: `EVID=/home/usuario/Documentos/X/trabalho/repositorios fast/src/.playwright-mcp/<chave-em-minúsculas>`. Use **caminho absoluto** em todo comando." Combine com `--output-dir` (M5).

### M7. A limpeza deixa restos

**Problema.** `TECNICAS-APP.md` ("Limpeza") remove só `adb reverse --remove tcp:8081`, e o `tcp:9000` fica. A limpeza também não volta as animações, a configuração `disableFab` nem a permissão `READ_MEDIA_AUDIO` (esta última aparece numa linha solta da seção de áudio). E o `adb emu kill` desliga o emulador mesmo se ele já estava ligado antes.

**Por que importa.** Restos mudam o próximo QA e o trabalho do dev. É a mesma classe de problema do "estado herdado" do PTF-1190.

**Correção.** No começo, grave o estado inicial em `$EVID/estado-inicial.txt`: `adb reverse --list`, se o emulador já estava ligado (`adb devices`), `docker ps --format '{{.Names}}'` e os três `*_animation_scale`. Na limpeza, volte exatamente a esse estado. Se usar o snapshot do item A6, a parte do aparelho se resolve com um `snapshot load`.

---

## Baixa prioridade

### B1. Cerca de código quebrada em `AMBIENTE.md`

Na linha 97, `` ``` `eas build` e os scripts `build:*`... `` traz o texto da proibição grudado na cerca que fecha o bloco. Em Markdown, essa linha não fecha o bloco, e a proibição fica "dentro do código". Separe em duas linhas: a cerca sozinha e a frase da proibição num parágrafo próprio.

### B2. Use argumentos posicionais

`SKILL.md` usa `` `$ARGUMENTS` `` como se fosse só a chave ("Você é o QA do card `$ARGUMENTS`"), mas o segundo argumento é a URL. A doc oferece `$0` e `$1` ([skills](https://code.claude.com/docs/en/skills)): "Você é o QA do card `$0`. URL do sistema: `$1` (vazio = local)."

### B3. Sumário no `AMBIENTE.md`

O arquivo tem 168 linhas. O guia recomenda um sumário em referências com mais de 100 linhas, porque o agente pode ler só o começo ("For reference files longer than 100 lines, include a table of contents at the top", [best practices](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices)). Outra opção é dividir em `AMBIENTE-WEB.md` e `AMBIENTE-APP.md`, os dois linkados direto do `SKILL.md`.

### B4. Fixar o aparelho com `ANDROID_SERIAL`

Se um celular for plugado, `adb` sem `-s` falha ou atua no aparelho errado. A doc sugere `$ANDROID_SERIAL` para muitos comandos seguidos ([adb](https://developer.android.com/tools/adb)). Defina a variável dentro dos scripts (`export ANDROID_SERIAL=emulator-5554` depois de achar o serial), já que ela não persiste entre chamadas do Bash.

### B5. `node_modules` diferente no worktree

`AMBIENTE.md` diz para reaproveitar `node_modules` "se package.json e lockfiles forem iguais", mas não diz o que fazer se forem diferentes. Acrescente: "Se forem diferentes, rode `npm ci` no worktree (não na pasta do dev) e registre no relatório."

### B6. Fluxo de versão e testes da skill

- `plugin.json` fixa `"version": "0.3.0"`. A doc avisa que isso "keeps users on that version until you change it" ([manifest reference](https://code.claude.com/docs/en/plugins/manifest-reference)), então suba a versão a cada mudança. O `claude plugin validate` passou para o plugin e para o marketplace. Só reclamou da falta de `icon` e `privacyPolicyUrl`, que só contam para o diretório da Anthropic.
- O guia pede "At least three evaluations" ([best practices](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices)). Sugestão: (1) card web com "igual a X"; (2) card de áudio do app (PTF-1190 como caso real); (3) card sem branch em um dos repositórios. Para rodar, há `claude plugin eval` ([plugins/components](https://code.claude.com/docs/en/plugins/components), "Test plugins with evals").

### B7. (Opcional) Rodar num contexto separado

`context: fork` roda a skill num subagente ([skills](https://code.claude.com/docs/en/skills)) e deixa a conversa principal limpa durante um QA longo. Ponto de atenção: em subagentes de fundo, os pedidos de permissão aparecem na sessão principal ([tools-reference](https://code.claude.com/docs/en/tools-reference)). Só vale a pena depois dos itens A3 e M5, quando quase nada mais pede permissão.

---

## Riscos da autonomia total e salvaguardas sem perguntas

A ideia é trocar "perguntar ao usuário" por **conferir sozinho e falhar com uma mensagem clara**. Cada conferência abaixo é automática. Quando falha, o agente recebe o motivo e escolhe outro caminho dentro dos limites, ou marca "NÃO TESTADO" com a razão.

| Risco | Onde está hoje | Salvaguarda (sem pergunta) |
|---|---|---|
| Escrita no banco chamado `fastbuilt_production` | `AMBIENTE.md`, "Cenários no banco local" | `sql-local.sh` (A4): confere `DOCKER_HOST` vazio, `docker context` = `default`, a imagem do container, o `DB_HOST` da api e roda com `--safe-updates`. O hook bloqueia `-h` remoto e DDL. Toda escrita passa a ser um arquivo `.sql` com o "desfazer" ao lado, como já pede o registro obrigatório. |
| Escrita "pela api local" que na verdade vai para outro banco | `AMBIENTE.md`, ordem "Pela api local" | A mesma conferência de `DB_HOST` dentro de `fastbuilt-api` antes do primeiro `POST`. O hook bloqueia `curl -X POST/PUT/PATCH/DELETE` para domínios `*.fastbuilt.com.br`. |
| Credencial local enviada para produção ou Tenda | Login do app (`AuthContext.login`) e `config.js` do painel | `confere-ambiente-app.sh` antes de digitar (A1). No navegador, `--blocked-origins` e o hook em `browser_navigate` só permitem `localhost` (ou a URL que o usuário passou). |
| Senha na linha de comando ou no histórico | `TECNICAS-APP.md`, "Login". `mariadb -p...` | `digitar-credencial.sh` (A2) e `--defaults-extra-file` dentro do container. Regra no `RELATORIO-MODELO.md`: rodar `grep -F` da senha na pasta do card antes de entregar e, se achar, apagar a ocorrência. |
| `docker compose up` que não sobe a api, ou `--profile migrate` que roda seed | `AMBIENTE.md`, "Api e banco locais" | `docker start <containers>` primeiro; `--profile api up -d --no-build` só se faltar container (A5). O hook bloqueia `down`, `--profile migrate`, `rm` e `volume rm`/`prune`. |
| Build de produção ou na nuvem | `SKILL.md`, "Limites" | O hook bloqueia `eas build|submit|update`, `start:production`, `build:prod`, `*:remote`, `android:local`. As regras do modo automático do usuário já barram `npm run start:production` e `npm run build:prod`. O hook cobre o resto e funciona em qualquer modo. |
| Comentar, mudar status ou fazer push | `SKILL.md`, "Para fora da máquina" | `disallowed-tools` com as ferramentas de escrita do Atlassian (das duas instalações) enquanto a skill está ativa. O hook bloqueia `git push` e `gh pr comment|review|merge`. Como reforço, regras `deny` em `~/.claude/settings.json` (deny vem antes de tudo: "Rules are evaluated in order: deny, then ask, then allow", [permissions](https://code.claude.com/docs/en/permissions)). |
| Perder dados do emulador (vistorias locais do dev) | `adb install`, limpeza | O hook bloqueia `-wipe-data` e `adb uninstall`. Snapshot `qa-antes-<card>` no começo (A6). |
| Desligar algo que o usuário estava usando | Limpeza (`adb emu kill`, parar Metro) | `estado-inicial.txt` (M7): só para o que não estava rodando no começo. |
| Ficar preso esperando (build, emulador caído) | Build de 35 min | `Monitor` sobre `adb get-state` e o log do Gradle. Limite de tempo por etapa, e "NÃO TESTADO" com a causa em vez de ficar tentando de novo para sempre. |

Duas observações sobre essas camadas:
- Hooks de `PreToolUse` e regras `deny` valem por cima do que o modelo decide. Mesmo assim, a doc lembra que regras de Bash por padrão de texto são frágeis ("A deny rule doesn't match the same program by path or inside `sh -c`", [permissions](https://code.claude.com/docs/en/permissions)). Por isso a defesa principal é o **script único por operação perigosa** (`sql-local.sh`, `digitar-credencial.sh`), e o hook fica como rede de segurança.
- Nada disso reintroduz perguntas. Quando algo é bloqueado, o agente recebe o motivo pelo stderr do hook e registra a decisão no relatório, como o `SKILL.md` já pede ("Cada decisão [...] vai para o relatório, não vira pergunta").

### Do PTF-1190 para os itens deste relatório

| O que aconteceu | Item |
|---|---|
| Emulador caiu no build Gradle de 35 min | A7 |
| `adb install -r` manteve a sessão antiga | A6 (pré-voo, sessão nova, snapshot), A1 |
| Faltou `adb reverse tcp:9000` | A6 (`preparar-app.sh`) |
| A sessão venceu e o app deslogou | A6 (regra de sessão: entrar de novo e refazer o item) |
| Toques no player se embaralharam | M1 (animações, keyevents, Maestro/`testID`) |
| A engrenagem do Expo em cima do "Menu" | M1 (`disableFab=1`) |
| O modal exigia um dado que a api não tinha | M3 (conferir o dado pela api antes da tela) |
| Foi preciso um controle com homolog | M2 (controle primeiro, obrigatório em bug) |

---

## Fontes

Claude Code e Agent Skills (Anthropic):
- Skills, frontmatter, substituições, `allowed-tools`, hooks em skills: https://code.claude.com/docs/en/skills
- Manifesto de plugin, variáveis `${CLAUDE_PLUGIN_ROOT}`/`${CLAUDE_PLUGIN_DATA}`, versão: https://code.claude.com/docs/en/plugins/manifest-reference
- Componentes de plugin (hooks, MCP, nomes `mcp__plugin_...`, agentes): https://code.claude.com/docs/en/plugins/components
- Hooks (PreToolUse, exit 2, `permissionDecision`, hooks de skill): https://code.claude.com/docs/en/hooks
- Permissões (ordem deny > ask > allow, limites de padrões Bash, nomes MCP): https://code.claude.com/docs/en/permissions
- Ferramentas (Bash não guarda variáveis entre comandos, Monitor): https://code.claude.com/docs/en/tools-reference
- Boas práticas de autoria de skills: https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices

Playwright MCP:
- README e opções (`--isolated`, `--output-dir`, `--storage-state`, `--blocked-origins`, `--caps`, `--viewport-size`, perfil persistente): https://github.com/microsoft/playwright-mcp
- Conferido também no `--help` da versão em cache (`@playwright/mcp` 0.0.87). Observação: `--save-trace` não aparece na documentação atual; a gravação é feita pela ferramenta `browser_start_video` e por `--save-session`.

Android:
- adb (`pm install -r` mantém os dados, `pm clear`, `pm grant/revoke`, `ANDROID_SERIAL`, `screenrecord`): https://developer.android.com/tools/adb
- Manual do adb (`reverse --list/--remove/--remove-all`, `install -r`): https://android.googlesource.com/platform/packages/modules/adb/+/refs/heads/master/docs/user/adb.1.md
- Linha de comando do emulador (`-memory`, `-no-window`, `-wipe-data`, `-no-snapshot-*`, `-snapshot`, `avd snapshot save`): https://developer.android.com/studio/run/emulator-commandline
- Desligar animações para testes estáveis: https://developer.android.com/training/testing/espresso/setup

Expo:
- expo-video (`audioMixingMode`, `staysActiveInBackground`, `showNowPlayingNotification`, `nativeControls`, tela cheia no Android): https://docs.expo.dev/versions/latest/sdk/video/
- Dev client (link `expo-development-client/?url=`, `disableFab`, `disableAutoLaunch`, `EXPO_NO_DEV_MENU`): https://docs.expo.dev/develop/development-builds/development-workflows/
- Expo CLI (`run:android --variant/--no-bundler/--binary/--port`, `start --dev-client`, `CI`): https://docs.expo.dev/more/expo-cli/

Maestro:
- React Native (`testID` mapeado para `id`, Expo): https://docs.maestro.dev/platform-support/react-native
- Repositório (tolerância a instabilidade, espera automática, `maestro mcp`, instalação): https://github.com/mobile-dev-inc/maestro

Outros:
- Cliente MariaDB (senha na linha de comando é insegura, `--defaults-extra-file`, `--safe-updates`, `--batch`): https://mariadb.com/docs/server/clients-and-utilities/mariadb-client/mariadb-command-line-client
- Ambiente do Gradle (`org.gradle.jvmargs`, `org.gradle.workers.max`): https://docs.gradle.org/current/userguide/build_environment.html

Código local conferido (fatos citados acima): `Campo/src/services/api/client/index.ts` (`getBaseUrl`), `Campo/src/contexts/AuthContext/index.tsx` (`login`), `Campo/package.json` (`expo ~57.0.27`, `expo-video ~57.0.5`), `api/docker-compose.yml` (profiles `api`/`migrate`, `DB_HOST: localhost`), `frontend/painel/src/config.js` (produção como padrão), `~/.android/avd/Pixel_5.avd/config.ini` (`google_apis`, 2 GiB), `Campo/android/gradle.properties` (`-Xmx2048m`, `parallel=true`).
