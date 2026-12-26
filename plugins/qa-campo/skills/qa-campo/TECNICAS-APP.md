# Técnicas de teste no app (emulador Android)

Para cards do app Campo. Tudo via `adb`. Todo cenário criado aqui é desfeito na limpeza.

## Ver e tocar na tela

```bash
adb exec-out screencap -p > "$CARD/01-nome.png"       # print ($CARD = pasta do card, caminho absoluto)
scripts/ler-tela.sh <scratchpad>/ui.xml              # XML da tela atual; se sair 3, use o print <scratchpad>/ui.png
# ache o elemento pelo text/content-desc no XML e toque no centro do bounds="[x1,y1][x2,y2]"
adb shell input tap X Y
adb shell input swipe X1 Y1 X2 Y2 300                                     # rolar
adb shell input keyevent KEYCODE_BACK                                     # voltar
adb shell input keyevent KEYCODE_HOME                                     # app para segundo plano
adb shell monkey -p com.fastbuilt.campo -c android.intent.category.LAUNCHER 1   # trazer o app de volta
```

- Releia a tela com `ler-tela.sh` depois de cada navegação: as coordenadas mudam.
- **Não use `uiautomator dump` direto.** Em tela com animação contínua (ex.: Agendas, com contador, mapa e barra de progresso) ele falha com "could not get idle state", às vezes saindo com código 0, e o arquivo da leitura anterior continua no aparelho: o `cat` devolve uma tela antiga como se fosse a atual. O `ler-tela.sh` apaga o antigo, confere o novo e, se falhar, sai 3 e deixa só o print.
- A engrenagem do menu de desenvolvimento fica no canto superior direito, em cima do botão "Menu" da tela. Toque no Menu pela parte de cima do bounds (ex.: y≈140) e, se abrir o menu do Expo, feche no "Close".
- O aviso de erro do modo de desenvolvimento, no rodapé, cobre as abas e engole toques. Feche-o (e registre o erro) antes de tocar embaixo.
- Painéis que abrem e fecham (ex.: "Expandir"/"Recolher") guardam o estado. Leia o texto no dump antes de tocar.
- No player com controles nativos, cada toque mostra ou esconde os controles. Faça **um toque por passo** e meça entre eles.
- Vídeo em tela cheia e o player nativo às vezes não aparecem no dump. Use o print para achar o botão.
- Prints vão para a pasta do card (caminho absoluto, ver SKILL.md), numerados.

## Offline e pendências

O `preparar-app.sh` roda o `app-pendencias.sh` antes de abrir o app e **sai 4** se achar modo offline ou envio pendente. Offline, a lista mostra dados velhos; ao reconectar, o app pode enviar para a api o que ficou guardado (as ações de chamado vão sozinhas, em segundo plano).

1. Registre no relatório o que apareceu (fila e quantidade) e se já estava lá antes do teste.
2. Decida. Se é resto de outro teste e o ambiente é local, pode seguir. Se o envio atrapalha o cenário, corte a rede antes (`svc wifi disable; svc data disable`): o Metro continua funcionando pelo `adb reverse`. Se o app não estiver no ambiente local, não reconecte: marque como NÃO TESTADO e diga por quê.
3. Rode `preparar-app.sh --com-pendencias` uma vez. O que foi aceito fica anotado, e as próximas chamadas vão sem a opção: se pararem de novo, surgiu pendência nova. Use a opção também nos itens que criam pendência ou modo offline de propósito.

- Não toque em "Toque para reconectar" nem em "Sincronizar" sem ter decidido.
- "Forçar modo offline" vive só na memória do app: `force-stop` ou reabrir pelo link do dev client desliga e o app volta online. Para ficar offline com o app reabrindo, corte a rede.
- Se o `app-pendencias.sh` avisar que não leu a tela, olhe o print: as filas são lidas do banco do app, mas o modo offline só aparece na tela.

## Login

- Use o usuário padrão do local (AMBIENTE.md). Ache os campos no dump e digite:

```bash
scripts/confere-ambiente-app.sh          # tem que passar: senão a senha iria para produção
adb shell input tap <x> <y>; scripts/digitar-credencial.sh email
adb shell input tap <x> <y>; scripts/digitar-credencial.sh senha
adb shell input keyevent KEYCODE_BACK   # fecha o teclado antes de tocar em Entrar
```

- Depois de um tempo os campos às vezes ficam vazios (aviso "Email and password are required"). Confira no print antes de tocar em Entrar.
- Sessão vencida: o app volta ao login sozinho. É só entrar de novo.

## Medir o que não aparece na tela

O print mostra a tela; muita coisa do app só aparece no sistema. Meça **antes e depois** de cada ação e guarde a saída na pasta do card. Esse é o veredito, não a impressão.

```bash
adb shell dumpsys activity activities | grep -m3 -E 'mResumedActivity|topResumedActivity'   # tela em primeiro plano
adb shell dumpsys window | grep mCurrentFocus                                             # janela com foco (tela cheia, diálogos)
adb shell dumpsys package com.fastbuilt.campo | grep -A30 'runtime permissions'           # permissões concedidas
adb shell dumpsys notification --noredact | grep -A6 'pkg=com.fastbuilt.campo'           # notificações do app
adb shell dumpsys audio | sed -n '/players:/,/^$/p'                                       # quem está tocando som
adb shell dumpsys media_session | grep -A12 'package=com.fastbuilt.campo'                 # sessão de mídia
adb shell dumpsys connectivity | grep -m1 'Active default network'                       # rede
adb exec-out run-as com.fastbuilt.campo ls -R files | head -50                            # arquivos do app (build debug)
```

- Sem rede: `adb shell svc wifi disable; adb shell svc data disable` (e `enable` para voltar). Use para testar o modo offline e a sincronização.
- Rotação: `adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1` (volte para 0).
- Se a medição que o card pede não existe aqui, **escreva a ferramenta** (SKILL.md, "Ferramentas"): um script em `<pasta-do-card>/ferramentas/` que junta os `dumpsys` certos e falha alto quando o formato muda, em vez de mostrar "nada" (que pareceria um PASSOU).
- Integrações com outros apps (Spotify, WhatsApp, câmera de verdade) que não estão no emulador ficam como **NÃO TESTADO AQUI**, com o motivo.

## Console

- Erros de JavaScript: `adb logcat -s ReactNativeJS:V` e a saída do Metro.
- Crash nativo: `adb logcat -b crash`.
- Diga se cada erro vem da mudança do card ou já existia (rode o mesmo passo no código da `origin/homolog`, se precisar).

## Limpeza

Sozinho, no fim:

- Volte o emulador ao snapshot do começo: `adb emu avd snapshot load qa-antes-ptf-XXXX`, depois `adb emu avd snapshot delete qa-antes-ptf-XXXX`. Isso desfaz de uma vez arquivos, permissões, rede, rotação, animações, o `disableFab` e o estado do app. Se o snapshot falhar, desfaça na mão o que mudou (arquivos, `pm revoke`, `svc wifi enable`, rotação e as três escalas de animação para 1).
- `adb reverse --remove-all`.
- Pare o Metro, desligue o emulador (`adb emu kill`) e remova os worktrees (`git worktree remove --force`).
