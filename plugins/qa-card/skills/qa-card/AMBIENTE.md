# Ambiente — FastBuilt

Fatos do ambiente que não aparecem num único arquivo. Para scripts e portas exatas, confira o `package.json` de cada repositório: ele é a fonte da verdade.

## Repositórios

- `api`: Node/Express + Sequelize. Local na porta **9000** (container `fastbuilt-api`, com MariaDB no docker).
- `frontend/painel`: React + Vite. Sobe na porta **3000**.
- Branch principal: `origin/master`. As branches de card fazem merge de `origin/homolog`.
- Nome das branches: `PTF-XXXX-descricao`.

## Subir o frontend da branch do card

```bash
cd frontend
git worktree add --detach <scratchpad>/frontend-ptf-XXXX origin/<branch-do-card>
# se package.json e lockfiles forem iguais aos da pasta frontend, reaproveite as dependências:
git diff HEAD origin/<branch-do-card> -- painel/package.json painel/yarn.lock painel/bun.lock
ln -s "$PWD/painel/node_modules" <scratchpad>/frontend-ptf-XXXX/painel/node_modules
cd <scratchpad>/frontend-ptf-XXXX/painel
npm run start:local      # api local :9000  (credenciais locais)
npm run start:homolog    # api de homologação (credenciais de homolog)
```

- O padrão do `config.js` sem variável é a api de **produção**. Sempre use um dos scripts acima.
- `start:production` e `build:prod` são proibidos.
- O worktree em `<scratchpad>` é temporário. No fim, pergunte e remova com `git worktree remove`.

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
