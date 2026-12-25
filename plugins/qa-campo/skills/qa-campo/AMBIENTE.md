# Ambiente — app Campo (FastBuilt)

Fatos do ambiente que não aparecem num único arquivo. Para scripts e portas exatas, confira o `package.json` de cada repositório: ele é a fonte da verdade.

Os repositórios ficam juntos numa pasta que muda de PC para PC: `<repos>` (`QA_REPOS` do RESUMO), com `Campo` e `api`. Portas e nomes abaixo são os **padrões**; se o RESUMO mostrar outros valores, use os do RESUMO. Branches de card: `PTF-XXXX-descricao`.

## App Campo (React Native / Expo)

Card do app: label `app-campo` ou campo "GitHub / Projetos" = `Campo`.

- Repositório `Campo`, branch principal `origin/homolog` (as branches de card saem dela e o diff é contra ela).
- Emulador: AVD `Pixel_5` (`QA_AVD`; Android 35, x86_64), em `$ANDROID_HOME/emulator/emulator`. Já tem Chrome.
- Pacote: `com.fastbuilt.campo`. A build instalada é de **desenvolvimento** (`expo-dev-client`): o JavaScript vem do Metro da branch.
- iOS só roda em Mac com Xcode; o agente não testa iOS. Itens de iOS ficam como **não testado aqui**, para teste manual no iPhone.

### Subir o app da branch do card

Scripts em `scripts/` (o SKILL.md passa o caminho completo). Ordem fixa: **compilar primeiro, emulador depois**: o emulador ligado durante um build Gradle já caiu por falta de memória. Confira a memória livre com `free -m` antes (no Windows, pelo Gerenciador de Tarefas).

```bash
# 1. cópia da branch, com node_modules próprio (cópia instantânea, ou npm ci se as dependências mudaram)
scripts/copia-app.sh origin/<branch-do-card> campo-ptf-XXXX      # imprime <scratchpad>/campo-ptf-XXXX
```

Nunca faça atalho (`ln -s`) para o `node_modules` do dev: o Metro segue o atalho e serve o `App.tsx` da pasta do dev, que pode estar em outra branch, sem avisar. O pré-voo recusa esse caso.

**2. Build nativa: precisa recompilar?** Leia a versão instalada (`aapt dump badging` no APK antigo, ou com o emulador ligado `adb shell dumpsys package com.fastbuilt.campo | grep versionName`) e compare com o `version` do `app.json` da branch. Se for diferente, ou se a branch mexe em dependências do `package.json`, em `plugins`/permissões do `app.json`, em `patches/` ou `android/`, recompile **com o emulador desligado** (sem perguntar; registre no relatório):

```bash
free -m                                   # menos de ~8 GB disponíveis: use --max-workers=1 e registre
cd <scratchpad>/campo-ptf-XXXX
CI=1 npx expo prebuild -p android         # gera android/ (não está no git)
cd android && SENTRY_DISABLE_AUTO_UPLOAD=true ./gradlew assembleDebug -PreactNativeArchitectures=x86_64 --max-workers=2 -Dorg.gradle.jvmargs=-Xmx2g   # background; 15 a 35 min (Mac com chip M: arm64-v8a)
./gradlew --stop                          # libera a memória antes de ligar o emulador
```

Não rode Jest nem outro trabalho pesado durante o build: além da memória, os testes falham por tempo. Vigie o build com a ferramenta Monitor (fim do log ou o processo), em vez de esperar às cegas. Se algo morrer, rode `journalctl -k | grep -i oom` e registre.

`eas build` e os scripts `build:*`, `*:remote` e `android:local` são proibidos: geram build de produção ou na nuvem. O hook `guarda-qa.sh` bloqueia esses comandos.

```bash
# 3. emulador + snapshot do estado inicial (a limpeza volta a ele)
nohup "$ANDROID_HOME/emulator/emulator" -avd <QA_AVD> -no-boot-anim -memory 2048 > <scratchpad>/emulator-ptf-XXXX.log 2>&1 &
adb wait-for-device; until [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; do sleep 3; done
adb emu avd snapshot save qa-antes-ptf-XXXX
for k in window_animation_scale transition_animation_scale animator_duration_scale; do adb shell settings put global $k 0; done

# 4. instalar a build nova (se recompilou)
adb install -r <scratchpad>/campo-ptf-XXXX/android/app/build/outputs/apk/debug/app-debug.apk

# 5. Metro da branch, em background. Não abra o app na mão: o passo 6 abre, depois de conferir pendências
cd <scratchpad>/campo-ptf-XXXX
CI=1 npx expo start --dev-client --port 8081

# 6. pré-voo: aparelho, portas (adb reverse), api, Metro, versão, pendências, origem do código e ambiente.
#    Abre o app pelo Metro da branch, sem a engrenagem do dev menu. O 1º bundle demora (~1 min).
scripts/preparar-app.sh
```

O dev client reabre sozinho o último projeto usado, que pode ser um EAS Update de um PR antigo (`u.expo.dev/update/…`). O pré-voo confere a origem e, se não for o Metro local, fecha o app e reabre pelo link do dev client. Se sair 4, há modo offline ou envio pendente: veja TECNICAS-APP.md, "Offline e pendências".

`adb install -r` mantém os dados do app (sessão, ambiente, vistorias locais). Por isso o pré-voo confere o ambiente salvo. Se `preparar-app.sh` falhar no ambiente, troque para Local (5 toques na logo) e rode de novo.

### Api do app

- O app guarda o ambiente no AsyncStorage (`API_ENV`). **Sem valor, usa produção.** Se a api for produção, o login manda e-mail e senha para a api de produção **e** para a da Tenda ao mesmo tempo (`AuthContext`). Por isso: **nunca digite credencial sem `confere-ambiente-app.sh` passar**. O `digitar-credencial.sh` já confere sozinho.
- A chave `@InspectionApp:apiUrl`, quando existe, vale mais que `API_ENV`.
- Para trocar de ambiente: na tela de login, toque **5 vezes na logo** e escolha **Local**.
- `Local` usa a api na porta 9000 do host do Metro. Com o Metro aberto por `127.0.0.1:8081`, precisa do `adb reverse tcp:9000`, senão dá "Network Error".
- **Código por e-mail:** se a última sessão do usuário padrão veio do painel ou da api (sem identificar o aparelho), o app pede um código por e-mail, que não funciona no local; a tela pode mostrar só "E-mail ou senha inválidos". Por isso entre no app **antes** de usar o `login-api.sh`. Se já estiver preso, não apague sessões do dev: crie um usuário de teste no banco local (cópia do padrão, com outro e-mail e o mesmo hash de senha; registre no `cenarios.sql`) e digite com `digitar-credencial.sh email --usuario <arquivo>`.
- **Sessão:** no começo, saia e entre de novo (token novo). Se no meio de um item aparecer a tela de login (sessão vencida, o app desloga sozinho), rode o pré-voo, entre de novo e **refaça o item inteiro**. As vistorias locais ficam no SQLite do usuário (`files/SQLite/campo-<guid>`) e voltam ao logar com o mesmo usuário.
- Sincronizar uma vistoria grava no banco local: pode, se o cenário pedir. Anote no registro de cenários. Uma vistoria que veio desatualizada da api se atualiza sincronizando, ou esquecendo e baixando de novo.

### Matriz de dispositivos (app)

| | Android (emulador Pixel_5) | iOS |
|---|---|---|
| Retrato | sempre | não testado aqui |
| App em segundo plano e de volta | quando o card fala de ciclo de vida, áudio ou sessão | não testado aqui |

### Controle do bug no app

Feito primeiro (ver SKILL.md): crie outra cópia com `scripts/copia-app.sh origin/homolog campo-homolog-XXXX` (ou o merge-base), pare o Metro da branch e suba o de homolog na mesma porta. Feche o app (`adb shell am force-stop com.fastbuilt.campo`) e rode o `preparar-app.sh`, que reabre pelo Metro que está no ar. Faça o mesmo ao voltar para a branch: a porta é a mesma, então o pré-voo não percebe a troca sozinho. A mesma build serve se não houver mudança nativa.

## Card que também muda a api

O app da branch precisa da api da branch. Aqui ela é só apoio: quem testa a api é o `/qa-card:qa-card`.

```bash
cd "<api>"
git worktree add --detach <scratchpad>/api-ptf-XXXX origin/<branch-do-card>
scripts/migrar-local.sh subir <scratchpad>/api-ptf-XXXX <pasta-do-card>   # só se o diff traz migrations
scripts/api-branch.sh subir <scratchpad>/api-ptf-XXXX                     # porta 9001, ao lado da do dev
scripts/preparar-app.sh --api-porta 9001                                  # o app passa a falar com ela
```

- Use `--api-porta 9001` em **todas** as chamadas do `preparar-app.sh`; sem ela, o app volta para a api do dev.
- Limpeza: `migrar-local.sh desfazer <worktree> <pasta-do-card>`, depois `api-branch.sh parar`.
- Não rode junto com o `qa-card` no mesmo card: os dois usam a porta 9001 e o mesmo banco local.
- Se o app depende de uma rota nova e o card não tem branch na api, isso é uma falha a registrar.
- Teste também o app da `origin/homolog` contra a api da branch: é o que o cliente vê até atualizar o app.

## Api e banco locais

- A api local roda no container `fastbuilt-api` (porta 9000) e o banco no `fastbuilt-mariadb` (MariaDB, base `fastbuilt_production`, que apesar do nome é a **local**). Confira com `docker ps` e `curl -s -o /dev/null -w '%{http_code}' localhost:9000/features` (401 = no ar).
- Esses containers rodam o código **da pasta do dev**, não da branch do card. Card que muda a api: veja "Card que também muda a api".
- Se o `checar-maquina.sh` avisar que o container da api monta uma pasta sem o código, ele não sobe: não insista. Use `api-branch.sh` com um worktree da branch do card ou, se o card não muda a api, de `origin/master`.
- Se estiverem parados, religue **sem recriar**: `docker start fastbuilt-mariadb minio fastbuilt-gotenberg fastbuilt-api`. Anote o que você ligou, para desligar na limpeza. `docker compose up -d` **não** sobe a api: ela está no profile `api`. Se um container não existir, use `docker compose --profile api up -d --no-build`. **Nunca** use `--profile migrate` (roda seed no banco do dev), `down`, `-v` ou `volume rm`. O hook bloqueia.
- **Usuário padrão do local**: `readme.md` da api, seção "Usuário padrão". Leia de lá na hora; a senha pode mudar.

- Não guarde a senha em variável: cada chamada do Bash começa do zero, a variável chega vazia e a tentação é colar a senha no comando. Use os scripts, que leem o readme sozinhos:
  com o campo focado, `scripts/digitar-credencial.sh email` e depois `scripts/digitar-credencial.sh senha`.

## Cenários no banco local

Sempre que um item precisar de um dado que não existe, crie. Prefira nesta ordem:

1. **Pela tela** (no app), como um usuário faria. É o caminho mais fiel.
2. **Pela api local**, com o token do login (`scripts/login-api.sh`; a rota é `POST /auth/login`, depois as rotas que a tela usaria; veja `src/routes` e `postman/` na api).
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

Vêm de `GET /features` (lista de `{ name, enabled }`). Mude a flag no banco pelo `sql-local.sh` e registre no `cenarios.sql`.
