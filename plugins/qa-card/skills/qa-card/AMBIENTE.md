# Ambiente — FastBuilt

Fatos do ambiente que não aparecem num único arquivo. Para scripts e portas exatas, confira o `package.json` de cada repositório: ele é a fonte da verdade.

## Repositórios

Ficam juntos numa pasta que muda de PC para PC: `<repos>` (`QA_REPOS` do RESUMO), com `api` e `frontend`. Portas e nomes abaixo são os **padrões**; se o RESUMO mostrar outros valores, use os do RESUMO.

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

- Para comparar branch e código antigo ao mesmo tempo, dê um cache a cada um: o atalho faz os dois dividirem `node_modules/.vite`, dentro da pasta do dev. Use `cp -a --reflink=auto` do `node_modules` no lugar do `ln -s` em pelo menos um deles.
- O padrão do `config.js` sem variável é a api de **produção**. Sempre use um dos scripts acima.
- `start:production` e `build:prod` são proibidos.
- O worktree em `<scratchpad>` é temporário. Na limpeza, remova com `git worktree remove --force`.

## Cards que mudam mais de um repositório

O `achar-branch.sh` mostra a branch do card em cada repositório. Teste a combinação que vai para produção junta:

| O card muda | Api | Tela |
|---|---|---|
| só front | a do dev (9000) | front da branch |
| só api | da branch (`api-branch.sh`, 9001) | chamadas diretas (TECNICAS-API.md) e, se a rota tem tela, front da `master` apontando para a 9001 |
| api + front | da branch (9001) | front da branch com `VITE_APP_API_URL=http://localhost:9001` |

- Quando a api muda, teste também a tela **antiga** contra a api nova (front da branch principal apontando para a 9001): se o front for publicado depois da api, é essa combinação que o cliente vê.
- Se a branch do front depende de uma rota nova e o card não tem branch na api, isso é uma falha a registrar (a rota não existe).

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

## Api e banco locais

- A api local roda no container `fastbuilt-api` (porta 9000) e o banco no `fastbuilt-mariadb` (MariaDB, base `fastbuilt_production`, que apesar do nome é a **local**). Confira com `docker ps` e `curl -s -o /dev/null -w '%{http_code}' localhost:9000/features` (401 = no ar).
- Esses containers rodam o código **da pasta do dev**, não da branch do card. Card que muda a api: suba a da branch com `scripts/api-branch.sh` (TECNICAS-API.md).
- Se o `checar-maquina.sh` avisar que o container da api monta uma pasta sem o código, ele não sobe: não insista. Use `api-branch.sh` com um worktree da branch do card ou, se o card não muda a api, de `origin/master`.
- Se estiverem parados, religue **sem recriar**: `docker start fastbuilt-mariadb minio fastbuilt-gotenberg fastbuilt-api`. Anote o que você ligou, para desligar na limpeza. `docker compose up -d` **não** sobe a api: ela está no profile `api`. Se um container não existir, use `docker compose --profile api up -d --no-build`. **Nunca** use `--profile migrate` (roda seed no banco do dev), `down`, `-v` ou `volume rm`. O hook bloqueia.
- **Usuário padrão do local**: `readme.md` da api, seção "Usuário padrão". Leia de lá na hora; a senha pode mudar.

- Não guarde a senha em variável: cada chamada do Bash começa do zero, a variável chega vazia e a tentação é colar a senha no comando. Na api, use o `login-api.sh`. No navegador, leia o e-mail com `sed -n '/^Login/{n;n;p;q}'` e a senha com `sed -n '/^Senha:/{n;n;p;q}'` no readme, dentro de um `browser_run_code_unsafe` ou `browser_type`. Não escreva a senha no relatório.

## Cenários no banco local

Sempre que um item precisar de um dado que não existe, crie. Prefira nesta ordem:

1. **Pela tela** (painel web), como um usuário faria. É o caminho mais fiel.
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

Prefira `page.route` em `/features` no navegador. Se precisar valer para a api, mude a flag no banco pelo `sql-local.sh` e registre no `cenarios.sql`.
