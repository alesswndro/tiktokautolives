# Avaliador de Outfit no Roblox: como instalar

"Quanto vale seu outfit?": o chat manda `!rbx SEUNICK`, o avatar aparece girando numa plataforma, as peças aparecem uma a uma com o preço e o total sobe no fim.

Quem busca os preços é o **programa** (`iniciar.bat`), nas APIs públicas do Roblox. O Studio só mostra.

## 1. Criar um place separado

Use um jogo **diferente** do da Pista de Dança (os scripts montam cenários diferentes no mesmo `workspace`).

1. No **Roblox Studio**: **File > New**, modelo **Baseplate**.
2. **File > Publish to Roblox** (pode deixar privado).
3. **Home > Game Settings > Security** e ative **Allow HTTP Requests**. Salve.

## 2. Colocar os scripts

1. **Explorer > ServerScriptService > Insert Object > Script**. Apague o conteúdo e cole `AvaliadorOutfit.server.lua` inteiro.
2. **Explorer > StarterPlayer > StarterPlayerScripts > Insert Object > LocalScript**. Apague o conteúdo e cole `AvaliadorTela.client.lua` inteiro.
3. No começo do `AvaliadorOutfit`, preencha `SERVER_URL` e `KEY` (é a mesma chave da Pista; aparece no painel, seção **Roblox**).

**Não** coloque o `CameraLive` neste place: a câmera daqui está no `AvaliadorTela`.

## 3. Rodar

1. `iniciar.bat` aberto e, no painel, escolha **Avaliador de Outfit**.
2. Studio: **Test > Device** (Device Emulator) em retrato, igual à Pista, e aperte **Play** (F5).
3. Teste no painel: mande `!rbx builderman` em "Mandar msg como espectador".
4. Live: igual à Pista (captura do Studio embaixo, overlay por cima). Veja [COMO-INSTALAR.md](COMO-INSTALAR.md#montar-a-live-no-obs-ou-tiktok-live-studio).

## Como o chat usa

| Chat | O que acontece |
|---|---|
| `!rbx SEUNICK` (ou `!roblox`, `!avaliar`) | entra na fila (grátis) |
| qualquer presente | fura a fila (fica atrás só de quem também mandou presente) |
| `!rbx OUTRONICK` estando na fila | troca o nick |

A mesma pessoa só volta pra fila 5 minutos depois de ser avaliada (presente libera na hora). No painel: **⏭ Pular avaliação** e **Zerar ranking**.

## Como o preço é calculado

- **Limited**: RAP (preço médio de revenda). Sem RAP, o menor preço à venda.
- **À venda na loja**: preço da loja.
- **Corpo e animações** (Headless, Korblox...): preço do pacote, uma vez só.
- **Fora de venda** (não limited): o preço que a API informar, muitas vezes 0.

É uma **estimativa**. Avatar com 30 peças mostra as 10 mais caras e soma tudo no total.

## Ajustes

No `AvaliadorOutfit`: `AVATAR_HEIGHT` (tamanho na plataforma), `SPIN_SPEED` (giro da plataforma; 0 = parada), `FX` (confete nos outfits caros; 0 = desliga).
Cores do cenário (parede, piso, rodapé, plataforma): `WALL`, `FLOOR`, `BASEBOARD`, `PLATFORM` no começo da parte CENÁRIO do `AvaliadorOutfit`.
No `AvaliadorTela`: `CAM_POS`, `LOOK_AT` e `FOV` (enquadramento). O avatar fica à esquerda porque a câmera está 4 studs à direita dele.

## Problemas

- **"Selecione 'Avaliador de Outfit' no painel"**: o programa está em outro jogo.
- **Nick não existe**: o painel mostra o aviso e passa pro próximo.
- **Preços todos 0 / erro ao buscar**: o PC precisa acessar `roblox.com`. Pra testar sem o Roblox, rode com `OUTFIT_DEMO=1` (itens famosos fixos).
- **Avatar não aparece**: o Roblox recusou o avatar; o programa pula pro próximo.
