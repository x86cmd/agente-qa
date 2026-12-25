# Técnicas de teste na api

Para cards que mudam o backend: regra, rota, cálculo, permissão, migration, cron, fila, PDF, e-mail. Também para a parte de api de um card misto (api + front). Todo cenário criado aqui é desfeito na limpeza.

## Qual api testar

A api que já está rodando (`QA_API_PORT`, container do dev) roda o código **da pasta do dev**, que pode estar em qualquer branch. Ela **não** é a branch do card. Se o diff mexe na `api`, suba a da branch ao lado:

```bash
cd "<api>"
git worktree add --detach <scratchpad>/api-ptf-XXXX origin/<branch-do-card>
scripts/api-branch.sh subir <scratchpad>/api-ptf-XXXX            # porta QA_API_BRANCH_PORT (9001)
```

- Ela usa a mesma imagem, as mesmas variáveis e o mesmo banco local da api do dev. Só a porta muda.
- Sobe com `HTTP_ONLY=true`: sem crons nem workers, para não rodar tudo duas vezes no mesmo banco. Para card de cron ou fila, veja "Crons e filas".
- Se o `package-lock.json` da branch difere da imagem, o script roda `npm ci` dentro do container (vários minutos; o script espera).
- Na limpeza: `scripts/api-branch.sh parar`.

Se o diff **não** mexe na `api`, use a api do dev, mas confira com `git -C "<api>" log -1` que ela não está numa branch que muda o comportamento testado. Registre a branch no relatório.

## Migrations

Se o diff traz arquivos em `src/database/migrations`, a branch precisa deles no banco:

```bash
scripts/migrar-local.sh status   <scratchpad>/api-ptf-XXXX                 # up/down de cada uma
scripts/migrar-local.sh subir    <scratchpad>/api-ptf-XXXX <pasta-do-card>  # roda as pendentes e registra
scripts/migrar-local.sh desfazer <scratchpad>/api-ptf-XXXX <pasta-do-card>  # na limpeza, da última para a primeira
```

- O `subir` sai 4, sem aplicar nada, se alguma migration não tem `down`. Se o teste depende delas, use `--aceita-sem-volta` e registre no relatório que ficaram no banco.
- Se aparecerem pendentes que **não** são do card (o banco do dev está atrás da `master`), elas também sobem e também são desfeitas. Registre no relatório.
- Teste o `down` da migration do card: subir, desfazer e subir de novo. Um `down` quebrado é uma falha do card.
- Seeds, nunca. Migrations fora do script são bloqueadas pelo hook.

## Chamar a api

```bash
TK=$(scripts/login-api.sh 9001)          # imprime só o caminho do arquivo com o token
curl -s -H "Authorization: Bearer $(cat "$TK")" localhost:9001/<rota> | head -c 2000
curl -s -X POST -H "Authorization: Bearer $(cat "$TK")" -H 'Content-Type: application/json' \
  --data @<pasta-do-card>/payloads/01-item.json localhost:9001/<rota>
```

- Rotas em `src/routes`, regras em `src/controllers`, modelos em `src/models`. A coleção do `postman/` mostra os corpos usados pelo time.
- Guarde cada requisição e resposta na pasta do card (`NN-item-req.json`, `NN-item-resp.json`): são a evidência.
- Para outro perfil de usuário (prestador, síndico, construtora), crie o usuário no banco local pelo `sql-local.sh`, registre no `cenarios.sql` e entre com ele.

## O que cobrir num card de api

Além dos critérios de aceitação:

- **Caminho feliz** e cada `if` novo do diff.
- **Entrada ruim:** campo faltando, tipo errado, id que não existe. O esperado é 4xx com mensagem, nunca 500.
- **Permissão:** sem token (401), usuário de outra empresa ou perfil sem acesso (403 ou lista vazia), e o dado de outra empresa não vazar.
- **Banco:** depois de cada escrita, confira com `SELECT` pelo `sql-local.sh` o que mudou de verdade (inclusive `deleted_at` em modelos paranoid).
- **Contrato:** se o front consome a rota, confira que os campos que ele lê continuam lá (procure o nome da rota em `<frontend>`). O app Campo também consome a api: se a rota muda de formato, sugira no relatório rodar o `/qa-campo:qa-campo`.
- **Erro no log:** `docker logs qa-api-9001 --since 5m` depois de cada item.

## Testes automatizados da branch

Os testes da api rodam num MariaDB próprio (container `mariadb-inmemory`, porta 3905), separado do banco local:

```bash
# worktree só para o Jest: no que o api-branch.sh usa, o container já criou node_modules como root
git -C "<api>" worktree add --detach <scratchpad>/api-ptf-XXXX-jest origin/<branch-do-card>
cd <scratchpad>/api-ptf-XXXX-jest
ln -s "<api>/node_modules" node_modules     # só se package-lock.json for igual ao da pasta da api
npx jest <caminho/do/arquivo.test.js>
```

Rode os testes que o card criou ou mudou e os vizinhos da mesma pasta. Teste que falha é evidência: diga se falha também na `master` (rode no worktree de controle).

## Crons e filas

- A api tem a rota `GET /local-dev/cron/<nome>` (fora de produção), que roda um cron na hora. Os nomes estão nos `registerForManualTrigger(...)` do `app.js`.
- Essa rota só existe com crons ligados. Suba a api da branch com `scripts/api-branch.sh subir <worktree> 9001 --com-crons`. O script recusa se WhatsApp ou e-mail estiverem ligados no ambiente local.
- Com crons ligados, a api da branch e a do dev rodam os mesmos crons no mesmo banco. Prepare o cenário, chame o cron pela rota e pare a api da branch logo depois.
- Filas: o estado fica no banco (modelo `job_queue`, em `src/models/job_queue.js`; veja ali o nome da tabela). Confira pelo `sql-local.sh` que o job entrou, foi processado e terminou.

## PDF, arquivos e mensagens

- **PDF** é gerado pelo gotenberg local (`fastbuilt-gotenberg`, porta 3010). Baixe o arquivo gerado para a pasta do card e confira o conteúdo (texto, páginas). Para ver como imagem: `magick -density 100 arquivo.pdf[0] pagina-1.png`.
- **Arquivos** vão para o minio local (porta 9010, bucket `fastbuilt-storage`). Confira pelo link que a api devolve.
- **E-mail e WhatsApp** ficam desligados no local (`DISABLE_*` no `.env` da api). O teste é a mensagem **entrar na fila** com o conteúdo certo, no banco. Envio real fica como **NÃO TESTADO (desligado no local)**.
