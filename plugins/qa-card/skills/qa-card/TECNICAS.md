# Técnicas de teste no navegador

Use com `browser_run_code_unsafe` (recebe `page`) ou `browser_evaluate` (roda na página). Todo cenário criado aqui é desfeito na limpeza.

## Prints

- O Playwright MCP só grava dentro das pastas permitidas (a pasta do projeto e `.playwright-mcp`). Salve com caminho relativo (`ptf-xxxx/01-nome.png`) e, se o arquivo não cair na pasta do card (SKILL.md), mova com `mv`. Confira com `ls` antes de citar no relatório.
- Para print de perto, use `clip` com a caixa do elemento e `scale: 'device'`. Para ampliar sem perder nitidez: `magick in.png -filter point -resize 500% out-x5.png`.

## Simular resposta da api (sem tocar no banco)

```js
// ligar uma feature flag só neste navegador
await page.route('http://localhost:9000/features', async r => {
  const res = await r.fetch(); const list = (await res.json()).filter(f => f.name !== 'design-system');
  list.push({ name: 'design-system', viewed: true, enabled: true, user_id: null });
  await r.fulfill({ response: res, json: list });
});

// bloquear escritas de um recurso simulado (impressão, clique, dispensa)
await page.route('**/banners/**', r =>
  r.request().method() === 'POST' && !r.request().url().includes('stream-ticket')
    ? r.fulfill({ status: 204, body: '' }) : r.fallback());

// limpeza
await page.unrouteAll({ behavior: 'ignoreErrors' });
```

- **Banners:** `/banners/active` precisa de cabeçalho `etag` e `dismissed: false`. Sem etag, o banner conta como dispensado e o sino não acende. O banner abre uma modal sozinho a cada carregamento: feche com `Escape` (fechar simples) antes de clicar em outra coisa, ou remova a rota antes de navegar.

## Estado do cliente

```js
// forçar "tem novidade" trocando uma data de "já vi" por uma antiga
localStorage.setItem('chave', JSON.stringify({ [userId]: '2000-01-01T00:00:00.000Z' }));
location.reload();
```

Anote o valor original antes de mudar e devolva no fim.

## Medir para comparar visual

```js
el => { const cs = getComputedStyle(el), r = el.getBoundingClientRect();
  return { cor: cs.backgroundColor, tamanho: [r.width, r.height], raio: cs.borderRadius,
           animacao: cs.animationName + ' ' + cs.animationDuration }; }
```

- Elementos animados (balançando) dão caixas variáveis. Meça mais de uma vez ou compare a classe e a `animationName`.
- Compare também com a cor de fundo do contêiner: uma cor igual ao fundo deixa o elemento invisível.

## Acessibilidade e movimento

- `page.emulateMedia({ reducedMotion: 'reduce' })`: animações devem parar (`animationName: none`) e o conteúdo continuar visível. Volte com `reducedMotion: null`.
- Leia `aria-label` e o texto do `[role="tooltip"]` depois de `hover`.

## Login e logout

- Os campos de login são `textbox` "Email" e "Senha", e o botão é "Entrar". No local, use o usuário padrão (AMBIENTE.md) e digite você mesmo.
- Com o menu antigo recolhido, "Sair" é um `li[aria-label="Sair"]`.
