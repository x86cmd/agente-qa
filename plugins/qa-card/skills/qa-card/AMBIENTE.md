# Ambiente — FastBuilt

Fatos do ambiente que não aparecem num único arquivo. Para scripts e portas exatas, confira o `package.json` de cada repositório: ele é a fonte da verdade.

## Repositórios

Ficam juntos numa pasta que muda de PC para PC: `<repos>` (`QA_REPOS` do RESUMO), com `api`, `frontend` e, se a máquina testa o app, `Campo`. Portas e nomes abaixo são os **padrões**; se o RESUMO mostrar outros valores, use os do RESUMO.

- `api`: Node/Express + Sequelize. Local na porta **9000** (`QA_API_PORT`; container `fastbuilt-api`, com MariaDB no docker).
- `frontend/painel`: React + Vite. Sobe na porta **3000** (`QA_FRONT_PORT`).
- Branch principal: `origin/master`. As branches de card fazem merge de `origin/homolog`.
- Nome das branches: `PTF-XXXX-descricao`.

## Subir o frontend da branch do card

```bash
cd "<frontend>"
git worktree add --detach <scratchpad>/frontend-ptf-XXXX origin/<branch-do-card>
# se package.json e lockfiles forem iguais aos da pasta frontend, reaproveite as dependências:
git diff HEAD origin/<branch-do-card> -- painel/package.json painel/yarn.lock painel/bun.lock
ln -s "$PWD/painel/node_modules" <scratchpad>/frontend-ptf-XXXX/painel/node_modules
cd <scratchpad>/frontend-ptf-XXXX/painel
npm run start:local      # api local :9000  (credenciais locais)
npm run start:homolog    # api de homologação (credenciais de homolog)
# api da branch do card (api-branch.sh), quando o card também muda a api:
VITE_APP_API_URL=http://localhost:9001 VITE_NIA_CHAT_URL=http://localhost:3002 npx vite --port 3000
```

- O padrão do `config.js` sem variável é a api de **produção**. Sempre use um dos scripts acima.
- `start:production` e `build:prod` são proibidos.
- O worktree em `<scratchpad>` é temporário. Na limpeza, remova com `git worktree remove --force`.

## Cards que mudam mais de um repositório

O `achar-branch.sh` mostra a branch do card em cada repositório. Teste a combinação que vai para produção junta:

| O card muda | Api | Tela |
|---|---|---|
| só front | a do dev (9000) | front da branch |
| só app | a do dev (9000) | app da branch |
| só api | da branch (`api-branch.sh`, 9001) | chamadas diretas (TECNICAS-API.md) e, se a rota tem tela, front ou app da `master`/`homolog` apontando para a 9001 |
| api + front | da branch (9001) | front da branch com `VITE_APP_API_URL=http://localhost:9001` |
| api + app | da branch (9001) | app da branch com `preparar-app.sh --api-porta 9001` |

- Quando a api muda, teste também a tela **antiga** contra a api nova (front ou app da branch principal apontando para a 9001): se o front ou o app forem publicados depois da api, é essa combinação que o cliente vê.
- Se a branch do front ou do app depende de uma rota nova e o card não tem branch na api, isso é uma falha a registrar (a rota não existe).

## Feature flags

- Vêm de `GET /features` (lista de `{ name, enabled }`). O hook é `useFeature("nome")`.
- `design-system` liga o **menu novo** (app shell: menu lateral de ícones + barra superior). Desligada, aparece o **menu antigo** (drawer lateral escuro).
- `release-notes` liga a aba "Atualizações recentes" da Área do cliente.

## Matriz de layouts

Toda mudança de tela é testada em:

| | Computador (1440×1000) | Celular (390×844) |
|---|---|---|
| Menu antigo | aberto e recolhido | menu "hambúrguer" aberto |
| Menu novo | barra superior e menu do usuário | barra superior e menu do usuário |

No celular, o menu novo esconde ícones da barra superior e move itens para o menu do usuário (avatar). Confira se o que o card adiciona chega até lá.

## localStorage

- O logout faz `localStorage.clear()`, mas preserva as chaves listadas em `components/Banners/banner-local-dismiss.js`.
- Chaves com estado por usuário guardam um objeto `{ [userId]: valor }`.

## App Campo (React Native / Expo)

Card do app: label `app-campo` ou campo "GitHub / Projetos" = `Campo`. Ele é testado no **emulador Android**, não no navegador.

- Repositório `Campo`, branch principal `origin/homolog` (as branches de card saem dela e o diff é contra ela).
- Emulador: AVD `Pixel_5` (`QA_AVD`; Android 35, x86_64), em `$ANDROID_HOME/emulator/emulator`. Já tem Chrome.
- Pacote: `com.fastbuilt.campo`. A build instalada é de **desenvolvimento** (`expo-dev-client`): o JavaScript vem do Metro da branch.
- iOS só roda em Mac com Xcode; o agente não testa iOS. Itens de iOS ficam como **não testado aqui**, para teste manual no iPhone.

### Subir o app da branch do card

Só se o RESUMO disser `MODO_APP=sim`. Scripts em `scripts/` (o SKILL.md passa o caminho completo). Ordem fixa: **compilar primeiro, emulador depois**: o emulador ligado durante um build Gradle já caiu por falta de memória. Confira a memória livre com `free -m` antes (no Windows, pelo Gerenciador de Tarefas).

```bash
# 1. worktree da branch (reaproveite node_modules só se package.json, package-lock.json e patches forem iguais; senão `npm ci` no worktree)
cd "<Campo>"
git worktree add --detach <scratchpad>/campo-ptf-XXXX origin/<branch-do-card>
git diff HEAD origin/<branch-do-card> -- package.json package-lock.json patches
ln -s "$PWD/node_modules" <scratchpad>/campo-ptf-XXXX/node_modules
```

**2. Build nativa: precisa recompilar?** Leia a versão instalada (`aapt dump badging` no APK antigo, ou com o emulador ligado `adb shell dumpsys package com.fastbuilt.campo | grep versionName`) e compare com o `version` do `app.json` da branch. Se for diferente, ou se a branch mexe em dependências do `package.json`, em `plugins`/permissões do `app.json`, em `patches/` ou `android/`, recompile **com o emulador desligado** (sem perguntar; registre no relatório):

```bash
free -m                                   # menos de ~8 GB disponíveis: use --max-workers=1 e registre
cd <scratchpad>/campo-ptf-XXXX
CI=1 npx expo prebuild -p android         # gera android/ (não está no git)
cd android && SENTRY_DISABLE_AUTO_UPLOAD=true ./gradlew assembleDebug --max-workers=2 -Dorg.gradle.jvmargs=-Xmx2g   # background; ~35 min na 1ª vez
./gradlew --stop                          # libera a memória antes de ligar o emulador
```

Vigie o build com a ferramenta Monitor (fim do log ou o processo), em vez de esperar às cegas. Se algo morrer, rode `journalctl -k | grep -i oom` e registre.

`eas build` e os scripts `build:*`, `*:remote` e `android:local` são proibidos: geram build de produção ou na nuvem. O hook `guarda-qa.sh` bloqueia esses comandos.

```bash
# 3. emulador + snapshot do estado inicial (a limpeza volta a ele)
nohup "$ANDROID_HOME/emulator/emulator" -avd <QA_AVD> -no-boot-anim -memory 2048 > <scratchpad>/emulator.log 2>&1 &
adb wait-for-device; until [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; do sleep 3; done
adb emu avd snapshot save qa-antes-ptf-XXXX
for k in window_animation_scale transition_animation_scale animator_duration_scale; do adb shell settings put global $k 0; done

# 4. instalar a build nova (se recompilou)
adb install -r <scratchpad>/campo-ptf-XXXX/android/app/build/outputs/apk/debug/app-debug.apk

# 5. Metro da branch (em background) e app apontando para ele, sem a engrenagem do dev menu
cd <scratchpad>/campo-ptf-XXXX
CI=1 npx expo start --dev-client --port 8081
adb reverse tcp:8081 tcp:8081; adb reverse tcp:9000 tcp:9000
adb shell am start -a android.intent.action.VIEW -d "campo://expo-development-client/?url=http%3A%2F%2F127.0.0.1%3A8081&disableFab=1&disableAutoLaunch=1"

# 6. pré-voo: aparelho, portas, api, Metro, versão e ambiente do app
scripts/preparar-app.sh
```

`adb install -r` mantém os dados do app (sessão, ambiente, vistorias locais). Por isso o pré-voo confere o ambiente salvo. Se `preparar-app.sh` falhar no ambiente, troque para Local (5 toques na logo) e rode de novo.

### Api do app

- O app guarda o ambiente no AsyncStorage (`API_ENV`). **Sem valor, usa produção.** Se a api for produção, o login manda e-mail e senha para a api de produção **e** para a da Tenda ao mesmo tempo (`AuthContext`). Por isso: **nunca digite credencial sem `confere-ambiente-app.sh` passar**. O `digitar-credencial.sh` já confere sozinho.
- A chave `@InspectionApp:apiUrl`, quando existe, vale mais que `API_ENV`.
- Para trocar de ambiente: na tela de login, toque **5 vezes na logo** e escolha **Local**.
- `Local` usa a api na porta 9000 do host do Metro. Com o Metro aberto por `127.0.0.1:8081`, precisa do `adb reverse tcp:9000`, senão dá "Network Error".
- **Sessão:** no começo, saia e entre de novo (token novo). Se no meio de um item aparecer a tela de login (sessão vencida, o app desloga sozinho), rode o pré-voo, entre de novo e **refaça o item inteiro**. As vistorias locais ficam no SQLite do usuário (`files/SQLite/campo-<guid>`) e voltam ao logar com o mesmo usuário.
- Sincronizar uma vistoria grava no banco local: pode, se o cenário pedir. Anote no registro de cenários. Uma vistoria que veio desatualizada da api se atualiza sincronizando, ou esquecendo e baixando de novo.

### Matriz de dispositivos (app)

| | Android (emulador Pixel_5) | iOS |
|---|---|---|
| Retrato | sempre | não testado aqui |
| App em segundo plano e de volta | quando o card fala de ciclo de vida, áudio ou sessão | não testado aqui |

### Controle do bug no app

Feito primeiro (ver SKILL.md): suba um segundo worktree em `origin/homolog` (ou no merge-base), pare o Metro da branch e suba o de homolog na mesma porta. Recarregue com `adb shell am force-stop com.fastbuilt.campo` e o link do dev client. A mesma build serve se não houver mudança nativa.

## Api e banco locais

- A api local roda no container `fastbuilt-api` (porta 9000) e o banco no `fastbuilt-mariadb` (MariaDB, base `fastbuilt_production`, que apesar do nome é a **local**). Confira com `docker ps` e `curl -s -o /dev/null -w '%{http_code}' localhost:9000/features` (401 = no ar).
- Esses containers rodam o código **da pasta do dev**, não da branch do card. Card que muda a api: suba a da branch com `scripts/api-branch.sh` (TECNICAS-API.md).
- Se estiverem parados, religue **sem recriar**: `docker start fastbuilt-mariadb minio fastbuilt-gotenberg fastbuilt-api`. Anote o que você ligou, para desligar na limpeza. `docker compose up -d` **não** sobe a api: ela está no profile `api`. Se um container não existir, use `docker compose --profile api up -d --no-build`. **Nunca** use `--profile migrate` (roda seed no banco do dev), `down`, `-v` ou `volume rm`. O hook bloqueia.
- **Usuário padrão do local** (web e app): `readme.md` da api, seção "Usuário padrão". Leia de lá na hora; a senha pode mudar.

- Não guarde a senha em variável: cada chamada do Bash começa do zero, a variável chega vazia e a tentação é colar a senha no comando. Use os scripts, que leem o readme sozinhos:
  - app: com o campo focado, `scripts/digitar-credencial.sh email` e depois `scripts/digitar-credencial.sh senha`;
  - navegador: leia o e-mail com `sed -n '/^Login/{n;n;p;q}'` e a senha com `sed -n '/^Senha:/{n;n;p;q}'` no readme, dentro de um `browser_run_code_unsafe` ou `browser_type`. Não escreva a senha no relatório.

## Cenários no banco local

Sempre que um item precisar de um dado que não existe, crie. Prefira nesta ordem:

1. **Pela tela** (painel web ou app), como um usuário faria. É o caminho mais fiel.
2. **Pela api local**, com o token do login (`POST /login`, depois as rotas que a tela usaria; veja `src/routes` e `postman/` na api).
3. **Por SQL**, quando não há tela nem rota (ex.: ligar uma flag, mudar uma data, forçar um status). Escreva o SQL num arquivo `<pasta-do-card>/sql/NN-item.sql` e rode **sempre** pelo `scripts/sql-local.sh <arquivo>`. Ele confere que o docker é o local, que o container é o `fastbuilt-mariadb` esperado e que a api local aponta para `localhost`, não põe a senha na linha de comando e roda com `--safe-updates` (recusa `UPDATE`/`DELETE` sem chave). SQL direto pelo `docker exec` é bloqueado pelo hook. Use o mesmo script para os `SELECT` de conferência.

Antes de escrever, leia o model em `api/src/models` e a migration da tabela. Sequelize usa `created_at`/`updated_at` e às vezes `deleted_at` (paranoid).

**Registro obrigatório.** Tudo o que criar ou alterar vai para `<pasta-do-card>/cenarios.sql`, com o desfazer ao lado:

```sql
-- item 9: vistoria em andamento
INSERT INTO ... ;              -- criado: id 123
-- desfazer: DELETE FROM ... WHERE id = 123;
UPDATE ... SET x = 'novo' WHERE id = 45;   -- antes: x = 'velho'
-- desfazer: UPDATE ... SET x = 'velho' WHERE id = 45;
```

Na limpeza, rode os "desfazer" na ordem inversa e confira com um `SELECT`. O relatório lista os cenários criados e confirma que foram desfeitos.

- Só no `fastbuilt-mariadb` local. Nunca aponte SQL ou escrita para homolog ou produção.
- Não apague nem altere dados que já existiam, a não ser para montar o cenário, e nesse caso volte ao valor original.

### Feature flag

Prefira `page.route` em `/features` no navegador. Se precisar valer para a api ou para o app, mude a flag no banco pelo `sql-local.sh` e registre no `cenarios.sql`.
