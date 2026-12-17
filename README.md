# TikTok Auto Lives

Programa local que transforma sua live do TikTok em um jogo interativo: o chat joga, presentes têm efeito na tela e tudo roda sozinho.

## Jogos

Troque o jogo ativo pelo painel. O overlay troca junto, sem mexer no LIVE Studio/OBS.

### Pista 3D (Roblox) (padrão)
Avatares 3D reais do Roblox, num cenário de balada montado automaticamente no Roblox Studio.
- `!rbx SeuNickDoRoblox` no chat: entra na pista com o seu avatar
- `1`, `2`, `3`: troca a dança · presentes: dança especial (emotes configuráveis), coroa (10+), SUPERSTAR no palco (100+)
- Quem manda presente sem ter mandado o nick entra com avatar padrão

Instalação passo a passo: [roblox/COMO-INSTALAR.md](roblox/COMO-INSTALAR.md)

### Adivinhe a Bandeira
O chat digita o nome do país; o primeiro a acertar leva mais pontos e o ranking aparece na tela. Presentes viram pontos no ranking.
Visual colorido com contornos grossos, cronômetro redondo, dica em quadradinhos e confete quando alguém acerta.

### Conta Rápida
Aparece uma conta (`7 × 8 = ?`) e o chat manda só o número. Os 3 primeiros a acertar pontuam (10, 6, 4) e a rodada acaba. A dificuldade sobe aos poucos: fácil, médio, difícil e insano, e volta pro fácil a cada 30 rodadas. Rodada de 15s (`MATH_SECONDS`). Usa o mesmo ranking da bandeira.

## Meta de seguidores

Barra "💜 META: 7/10 SEGUIDORES" na tela, com "valeu por seguir, fulano!" a cada follow. Bateu a meta: faixa grande com confete e, no Roblox, todo mundo faz a mesma dança por 15s com confete na pista (a dança é `PARTY` no script). Depois a meta sobe. Vem **desligada**: liga em "O que aparece no overlay", no painel. Com ela ligada aparecem os ajustes (primeira meta e quanto ela sobe). Cada pessoa conta uma vez por sessão do programa.

## Música da live

No painel, escolha o modo: **Playlist** (tudo abaixo), **Ambiente** (uma música só, repetindo, sem comandos nem catálogo) ou **Sem música**. A área "O que aparece no overlay", à direita da prévia, liga e desliga a música no topo, o catálogo e os avisos. As escolhas ficam salvas.

Coloque arquivos `.mp3`/`.ogg`/`.m4a`/`.wav` na pasta `musicas/`. Eles tocam em ordem aleatória, em loop, e o nome da música aparece no topo da tela.
**O chat troca a música por votação:** cada pessoa digita `!pular` (1 voto por música) e, com 5 votos, pula pra próxima. O número de votos se ajusta no painel. Dá pra adicionar músicas com o programa aberto. No modo Roblox, o nome da música e os votos aparecem na placa da pista.

**Pedido de música pelo catálogo:** comece o nome dos arquivos com o número (`01 Nome.mp3`, `02 Nome.mp3`...). Cada rosa vale 1 crédito; com 5, a pessoa digita `!musica 12` e a música toca em seguida. `!musicas` mostra o catálogo na tela (ele também aparece sozinho a cada 5 minutos). Na tela aparece só o nome antes do " - " (sem o artista).

- O som sai pelo overlay. No LIVE Studio/OBS, deixe o áudio da fonte de navegador ativado.
- A prévia no painel é muda de propósito, pra não tocar duas vezes.
- **Use só música sem direitos autorais** (YouTube Audio Library, Pixabay Music etc.). Música famosa ou de trend faz o TikTok silenciar ou derrubar a live.

## Como funciona

```
TikTok LIVE ──(chat/presentes)──▶ programa (Node.js) ──(WebSocket)──▶ overlay.html
                                                                         │
                         TikTok LIVE Studio / OBS captura o overlay ◀─────┘
```

- `src/server.js`: conecta na live (lib não oficial `tiktok-live-connector`), roda o jogo, serve o painel e o overlay
- `src/games/*.js`: lógica de cada jogo
- `public/games/*.html`: visual de cada jogo (1080×1920, vertical)
- `public/overlay.html`: URL única do overlay, carrega o jogo ativo
- `public/painel.html`: painel de controle (trocar jogo, conectar, simulador, presentes de teste)

## Rodando

Requer Node.js 20+.

**Windows:** dê dois cliques em `iniciar.bat`. Ele instala as dependências na primeira vez, abre o painel e liga o programa. Feche a janela preta pra desligar.

Se for usar o PowerShell e der erro de "execução de scripts foi desabilitada", use `npm.cmd` no lugar de `npm`.

Pelo terminal:

```bash
npm install
npm start
```

1. Abra `http://localhost:3000` (painel).
2. Clique em **Ligar espectadores falsos** pra testar sem estar ao vivo.
3. No **TikTok LIVE Studio** (ou OBS), adicione uma **Fonte de navegador / Link** com `http://localhost:3000/overlay.html`, tamanho 1080×1920.
4. Entre ao vivo e conecte com seu `@usuario` no painel.

Variáveis opcionais:

| Variável | Pra quê |
|---|---|
| `TIKTOK_USERNAME` | conecta automaticamente ao iniciar |
| `EULER_API_KEY` | chave do serviço de assinatura usado pela lib (sem ela, limite baixo de conexões) |
| `GAME` | jogo inicial: `roblox` (padrão), `guess-flag` ou `quick-math` |
| `ROUND_SECONDS` | duração da rodada da bandeira (padrão 25) |
| `MATH_SECONDS` | duração da rodada da Conta Rápida (padrão 15) |
| `MUSIC_REQUEST_COST` | rosas por pedido de música (padrão 5; também ajustável no painel) |
| `MUSIC_SKIP_VOTES` | votos de `!pular` pra trocar a música (padrão 5; também ajustável no painel) |
| `AUTOSTART=0` | não iniciar o jogo sozinho |
| `PORT` | porta (padrão 3000) |

## Limitações conhecidas

- A conexão com a live usa uma API **não oficial** (engenharia reversa). Pode quebrar quando o TikTok muda algo.
- O programa **lê** a live; quem transmite é o TikTok LIVE Studio/OBS. Precisa ter acesso a LIVE na conta.
- Na tela do celular, o TikTok cobre a parte de baixo com comentários e presentes.
- Fonte Fredoka (SIL Open Font License).
- Bandeiras: [flag-icons](https://github.com/lipis/flag-icons) (MIT).
