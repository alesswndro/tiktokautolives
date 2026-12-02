# Pista 3D no Roblox: como instalar

O programa (`iniciar.bat`) lê a live do TikTok. O jogo no Roblox Studio busca os eventos nele a cada 1 segundo e mostra os avatares 3D de quem digitou `!rbx SeuNick` no chat.

## 1. Criar o jogo

1. Abra o **Roblox Studio** e crie um jogo novo com o modelo **Baseplate**.
2. **File > Publish to Roblox** (pode deixar privado). O Roblox só libera HTTP em jogo publicado.
3. **Home > Game Settings > Security** e ative **Allow HTTP Requests**. Salve.

## 2. Colocar os scripts

1. No **Explorer**, clique com o botão direito em **ServerScriptService > Insert Object > Script**. Apague o conteúdo e cole o arquivo `PistaDeDanca.server.lua` inteiro.
2. Clique com o botão direito em **StarterPlayer > StarterPlayerScripts > Insert Object > LocalScript**. Apague o conteúdo e cole o arquivo `CameraLive.client.lua` inteiro.
3. No começo do `PistaDeDanca`, preencha `SERVER_URL` e `KEY` com o que aparece no painel (seção **Roblox**, depois de escolher o jogo "Pista 3D (Roblox)").

## 3. Rodar

1. Abra o `iniciar.bat` e escolha **Pista 3D (Roblox)** no painel.
2. No Studio, aperte **Play** (F5). A placa no fundo da pista mostra se conectou.
3. Teste no painel: mande `!rbx builderman` no campo "Mandar msg como espectador".
4. No **TikTok LIVE Studio/OBS**: capture a janela do Roblox Studio, recorte só a área do jogo e deixe o **overlay** (`http://localhost:3000/overlay.html`) **por cima** (ele é transparente nesse modo e mostra as notificações e a música).

## Tela vertical (9:16) pro TikTok

A câmera foi montada pra live **vertical**, respeitando as áreas que o TikTok cobre (perfil em cima, comentários embaixo). Pra o Studio mostrar o jogo em pé:

1. Aba **Test** > **Device** (Device Emulator). Aparece uma barra em cima da tela do jogo.
2. Escolha um celular (ex.: um iPhone ou Pixel) e clique no botão de **girar/orientação** até ficar em **retrato (Portrait)**.
3. **Recomendado:** em **Manage Devices**, crie um aparelho com resolução **1080 x 1920** e use ele. iPhones são mais estreitos que 9:16 e cortam as laterais da pista.
4. Aperte **Play**. Os controles de toque (joystick/pulo) são escondidos pelo `CameraLive`.

No LIVE Studio/OBS, capture só a área do jogo em pé e estique pra tela toda.

## Danças em alta

Os presentes trocam pra próxima dança da lista `SPECIAL_DANCES` (no começo do script). Pra colocar as trends:

1. No **Marketplace** do Roblox, ache o emote (categoria Animações > Emotes).
2. Copie o número da URL: `roblox.com/catalog/`**`NUMERO`**`/nome`.
3. Adicione na lista: `{ name = "Nome da trend", emoteId = NUMERO },`

Emotes criados pelo próprio Roblox carregam direto. Emotes de **outros criadores** o Roblox não deixa carregar direto; nesse caso o script tenta o **plano B** (equipa o emote no avatar e usa `PlayEmote`). A janela **Output** mostra o que aconteceu:

- `Emote '...' carregado` → funcionou direto
- `Plano B funcionou` → funcionou pelo plano B
- `Plano B: PlayEmote recusou` → o Roblox bloqueou esse emote; o presente usa uma dança padrão no lugar

## Problemas comuns

| Placa/Output mostra | Solução |
|---|---|
| "Ative 'Allow HTTP Requests'" | Passo 1.3 (o jogo precisa estar publicado) |
| "KEY errada" | Copie a KEY do painel de novo |
| "Programa não encontrado" | O `iniciar.bat` está aberto? A porta no `SERVER_URL` está certa? |
| "Selecione 'Pista 3D (Roblox)' no painel" | Troque o jogo no painel |
| Erro sobre localhost no Output | Use um túnel (ex.: `cloudflared tunnel --url http://localhost:3000`) e coloque a URL https gerada no `SERVER_URL` |
