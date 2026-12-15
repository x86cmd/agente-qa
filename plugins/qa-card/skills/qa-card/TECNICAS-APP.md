# Técnicas de teste no app (emulador Android)

Para cards do app Campo. Tudo via `adb`; o Playwright não se aplica. Todo cenário criado aqui é desfeito na limpeza.

## Ver e tocar na tela

```bash
adb exec-out screencap -p > "$CARD/01-nome.png"       # print ($CARD = pasta do card, caminho absoluto)
adb shell uiautomator dump /sdcard/ui.xml && adb exec-out cat /sdcard/ui.xml > <scratchpad>/ui.xml
# ache o elemento pelo text/content-desc no XML e toque no centro do bounds="[x1,y1][x2,y2]"
adb shell input tap X Y
adb shell input swipe X1 Y1 X2 Y2 300                                     # rolar
adb shell input keyevent KEYCODE_BACK                                     # voltar
adb shell input keyevent KEYCODE_HOME                                     # app para segundo plano
adb shell monkey -p com.fastbuilt.campo -c android.intent.category.LAUNCHER 1   # trazer o app de volta
```

- Releia o `uiautomator dump` depois de cada navegação: as coordenadas mudam.
- A engrenagem do menu de desenvolvimento fica no canto superior direito, em cima do botão "Menu" da tela. Toque no Menu pela parte de cima do bounds (ex.: y≈140) e, se abrir o menu do Expo, feche no "Close".
- Painéis que abrem e fecham (ex.: "Expandir"/"Recolher") guardam o estado. Leia o texto no dump antes de tocar.
- No player com controles nativos, cada toque mostra ou esconde os controles. Faça **um toque por passo** e meça entre eles.
- Vídeo em tela cheia e o player nativo às vezes não aparecem no dump. Use o print para achar o botão.
- Prints vão para a pasta do card (caminho absoluto, ver SKILL.md), numerados.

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

## Áudio e mídia

Para cards de som, vídeo, foco de áudio ou "volta a tocar sozinho".

Use o script `scripts/medir-audio.sh <rótulo>` (caminho completo no SKILL.md). Se ele sair com ERRO, a medição não vale: corrija (aparelho, app instalado) antes de dar veredito. Ele mostra os players do Campo, quem está tocando, a sessão de mídia e o topo do foco de áudio. Rode antes e depois de cada ação e guarde a saída no relatório.

```bash
# quem está tocando agora (state:started = tocando; procure o uid do Campo)
adb shell dumpsys audio | sed -n '/players:/,/^$/p' | grep -v SoundPool
adb shell dumpsys package com.fastbuilt.campo | grep -m1 appId=           # uid do Campo (aparece como u/pid:<uid>/...)
# quem tem o foco de áudio
adb shell dumpsys audio | sed -n '/Audio Focus stack/,/^$/p'
# sessões de mídia: a do Campo e o estado (PLAYING, PAUSED, STOPPED)
adb shell dumpsys media_session | grep -A12 'package=com.fastbuilt.campo'

# simular o botão play do fone / da tela de bloqueio (vai para a última sessão de mídia ativa)
adb shell cmd media_session dispatch play
adb shell cmd media_session dispatch play-pause
adb shell cmd media_session dispatch headsethook     # botão único do fone com fio

# outro app pegando o foco: YouTube Music já está no emulador
adb shell monkey -p com.google.android.apps.youtube.music -c android.intent.category.LAUNCHER 1
```

- Meça **antes e depois** de cada ação (sair do vídeo, ir para segundo plano, dar play no outro app): print do `players:` e da sessão de mídia. Esse é o veredito; não dá para ouvir o som.
- O YouTube Music pede login, mas toca arquivos locais por "Device files only":

```bash
ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=880:duration=300" -metadata title="Musica teste" <scratchpad>/musica-teste.mp3
adb push <scratchpad>/musica-teste.mp3 /sdcard/Music/
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Music/musica-teste.mp3
adb shell pm grant com.google.android.apps.youtube.music android.permission.READ_MEDIA_AUDIO
# no app: "Device files only" → tocar a faixa. Na limpeza: apagar o mp3 e `pm revoke` a permissão.
```

- Spotify real não está no emulador: marque como **não testado aqui** e cite o YouTube Music como substituto.
- Bloquear a tela: `adb shell input keyevent KEYCODE_SLEEP`; desbloquear: `KEYCODE_WAKEUP` + `adb shell wm dismiss-keyguard`.
- Tela cheia do `expo-video` no Android é a activity `FullscreenPlayerActivity` (`adb shell dumpsys window | grep mCurrentFocus`).
- Para acompanhar ao vivo: `adb logcat -s ReactNativeJS:V ExoPlayerImpl:V AudioFocus:V` (em background, num arquivo do scratchpad).

## Console

- Erros de JavaScript: `adb logcat -s ReactNativeJS:V` e a saída do Metro.
- Crash nativo: `adb logcat -b crash`.
- Diga se cada erro vem da mudança do card ou já existia (rode o mesmo passo no código da `origin/homolog`, se precisar).

## Limpeza

Sozinho, no fim:

- Pare a música do outro app (`adb shell cmd media_session dispatch pause`).
- Volte o emulador ao snapshot do começo: `adb emu avd snapshot load qa-antes-ptf-XXXX`, depois `adb emu avd snapshot delete qa-antes-ptf-XXXX`. Isso desfaz de uma vez o mp3, as permissões, as animações, o `disableFab` e o estado do app. Se o snapshot falhar, desfaça na mão: apague o mp3, `pm revoke` a permissão e volte as três escalas de animação para 1.
- `adb reverse --remove-all`.
- Pare o Metro, desligue o emulador (`adb emu kill`) e remova os worktrees (`git worktree remove --force`).
