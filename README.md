# TikTok Auto Lives

Programa local que transforma sua live do TikTok em um jogo interativo: o chat joga, presentes dão pontos, e as rodadas rodam sozinhas em loop.

Jogo incluído: **Adivinhe a Bandeira**. O chat digita o nome do país, o primeiro a acertar leva mais pontos e o ranking aparece na tela.

## Como funciona

```
TikTok LIVE ──(chat/presentes)──▶ programa (Node.js) ──(WebSocket)──▶ overlay.html
                                                                         │
                         TikTok LIVE Studio / OBS captura o overlay ◀─────┘
```

- `src/server.js`: conecta na live (lib não oficial `tiktok-live-connector`), roda o jogo, serve o painel e o overlay
- `src/games/guessFlag.js`: lógica do jogo
- `public/painel.html`: painel de controle (conectar, pausar, simulador)
- `public/overlay.html`: tela do jogo em 1080×1920 (vertical)

## Rodando

Requer Node.js 20+.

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
| `ROUND_SECONDS` | duração da rodada (padrão 25) |
| `AUTOSTART=0` | não iniciar o jogo sozinho |
| `PORT` | porta (padrão 3000) |

## Limitações conhecidas

- A conexão com a live usa uma API **não oficial** (engenharia reversa). Pode quebrar quando o TikTok muda algo.
- O programa **lê** a live; quem transmite é o TikTok LIVE Studio/OBS. Precisa ter acesso a LIVE na conta.
- Bandeiras: [flag-icons](https://github.com/lipis/flag-icons) (MIT).
