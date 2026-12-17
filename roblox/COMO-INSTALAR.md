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

## Montar a live no OBS (ou TikTok LIVE Studio)

No modo Roblox o overlay é **transparente**: sozinho ele aparece preto. A cena precisa de duas fontes:

```
CENA
 ├─ Navegador (overlay)   ← EM CIMA: notificações + música
 └─ Captura de janela     ← EMBAIXO: o Roblox Studio rodando
```

1. **Configurações > Vídeo**: resolução base 1080x1920, saída 720x1280, 30 FPS.
2. **+ > Captura de janela**: janela do Roblox Studio, método "Windows 10 (1903 e posterior)", desmarque "Capturar cursor". Segure **Alt e arraste as bordas** pra recortar só a tela do jogo e use **Transformar > Ajustar à tela**.
3. **+ > Navegador**: `http://localhost:3000/overlay.html`, 1080x1920, marque "Controlar áudio via OBS". Deixe **acima** da captura.
4. Se a música ficar duplicada, silencie o "Áudio da área de trabalho" no mixer.

Antes de cada live: `iniciar.bat` aberto com "Pista 3D (Roblox)", Studio em **Play** com o Device Emulator em **Portrait**, e **não minimize o Studio** (captura de janela minimizada fica preta).

**Qualidade:** a captura pega o jogo no tamanho em que ele aparece na tela. Maximize o Studio e encolha os painéis durante a live; um segundo monitor em modo retrato dá a melhor imagem.

O OBS precisa da chave de transmissão do TikTok (nem toda conta tem). Sem ela, monte o mesmo esquema no TikTok LIVE Studio.

## Tela vertical (9:16) pro TikTok

A câmera foi montada pra live **vertical**, respeitando as áreas que o TikTok cobre (perfil em cima, comentários embaixo). Pra o Studio mostrar o jogo em pé:

1. Aba **Test** > **Device** (Device Emulator). Aparece uma barra em cima da tela do jogo.
2. Escolha um celular (ex.: um iPhone ou Pixel) e clique no botão de **girar/orientação** até ficar em **retrato (Portrait)**.
3. **Recomendado:** em **Manage Devices**, crie um aparelho com resolução **1080 x 1920** e use ele. iPhones são mais estreitos que 9:16 e cortam as laterais da pista.
4. Aperte **Play**. Os controles de toque (joystick/pulo) são escondidos pelo `CameraLive`.

No LIVE Studio/OBS, capture só a área do jogo em pé e estique pra tela toda.

## Como a pista funciona

- **Entrar:** qualquer comentário coloca a pessoa na pista com avatar padrão. Com `!rbx SeuNick` entra com o avatar dela (16 vagas, `MAX_DANCERS`). Quem segue o perfil tem prioridade (`FOLLOWER_IDLE_MINUTES`, `SWAP_SECONDS`).
- **Quem entrou só comentando** sai depois de 2 minutos sem interagir. Com a pista cheia, novos comentários esperam vaga.
- **Quem manda presente** tem **lugar garantido**: entra mesmo com a pista cheia (sai quem entrou de graça há mais tempo parado), ganha 🌹 e destaque rosa no nome, e fica 10 minutos.

## Presentes e danças

No começo do script `PistaDeDanca`:

- `FREE_DANCE`: a dança de quem entra comentando.
- `GIFT_DANCES`: cada presente faz uma dança. Em `gifts` vai o **nome** do presente (inglês e/ou português) ou o **ID** (número). O painel mostra nome, moedas e ID de cada presente que chega, inclusive na live real.
- `PARTY`: quando a meta de seguidores é batida, todo mundo faz a mesma dança por 15s com confete na pista. `dance = 1` é a 1ª dança de `FREE_DANCES`.
- Pra usar um emote do Marketplace: copie o número da URL (`roblox.com/catalog/`**`NUMERO`**`/nome`) e use `emoteId = NUMERO`.

Emotes de outros criadores usam o **plano B** (equipa o emote no avatar e usa `PlayEmote`). O Output mostra `Plano B funcionou` ou o motivo de ter falhado.

## Foco em quem entra

Quem entra (ou manda presente) ganha **2,5 segundos de câmera**, com o nome na tela. Se ninguém está entrando, a câmera fica aberta na pista toda.

- Entrou muita gente junto: a câmera vai de uma pessoa pra outra direto, e só as **3 primeiras** da fila ganham foco (`JOIN_FOCUS_MAX_QUEUE`).
- Presente fura a fila (no máximo 1 foco a cada 20s por pessoa).
- O pódio passa na frente de tudo.
- Pra desligar: `JOIN_FOCUS = false`. Dá pra testar uma live com e outra sem e comparar comentários e tempo assistido no LIVE Analytics.

## Pódio do TOP 3

Os **3 maiores presenteadores da live** (soma de moedas de todos os presentes, calculada pelo programa) ficam em pódios no fundo da pista: 🥇 no centro e mais alto, 🥈 à esquerda, 🥉 à direita.

- A pessoa fica lá **enquanto estiver no top 3**. Quem passar toma o lugar: o pódio desce e sobe com a pessoa nova.
- **Novo TOP 1** ganha o show: câmera girando na pessoa por 5s (`PODIUM.focusSeconds`), fogo, chuva de brilho e holofote.
- A placa mostra o placar ao vivo (`🥇 fulano 350 • 🥈 ...`), e o painel também.
- O ranking começa zerado quando você escolhe o jogo no painel, e o botão **Zerar ranking** zera de novo.
- Quem está no top 3 nunca sai da pista por inatividade.

## Problemas comuns

| Placa/Output mostra | Solução |
|---|---|
| "Ative 'Allow HTTP Requests'" | Passo 1.3 (o jogo precisa estar publicado) |
| "KEY errada" | Copie a KEY do painel de novo |
| "Programa não encontrado" | O `iniciar.bat` está aberto? A porta no `SERVER_URL` está certa? |
| "Selecione 'Pista 3D (Roblox)' no painel" | Troque o jogo no painel |
| Erro sobre localhost no Output | Use um túnel (ex.: `cloudflared tunnel --url http://localhost:3000`) e coloque a URL https gerada no `SERVER_URL` |
