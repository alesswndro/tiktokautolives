--[[
	PISTA DE DANÇA 3D — live do TikTok no Roblox

	ONDE COLOCAR: ServerScriptService (Script normal, NÃO LocalScript)

	ANTES DE DAR PLAY:
	  1. Publique o jogo (pode ser privado): File > Publish to Roblox
	  2. Game Settings > Security > ative "Allow HTTP Requests"
	  3. Preencha SERVER_URL e KEY abaixo (aparecem no painel, em "Roblox")
	  4. Deixe o programa (iniciar.bat) aberto com o jogo "Pista 3D (Roblox)" selecionado

	Este script monta o cenário sozinho. Não precisa construir nada.
]]

local CONFIG = {
	SERVER_URL = "http://localhost:3000",
	KEY = "tiktok", -- mesma do painel (com o Studio no mesmo PC nem é conferida)
	POLL_SECONDS = 1,
	MAX_DANCERS = 16, -- vagas na pista (máximo 16: é o número de lugares da pista)
	FREE_IDLE_MINUTES = 2, -- quem entrou só comentando sai depois desse tempo parado
	FOLLOWER_IDLE_MINUTES = 5, -- quem segue o perfil fica mais tempo
	SWAP_SECONDS = 45, -- pista cheia: quem comenta só toma o lugar de alguém parado há esse tempo (do mesmo nível)
	LIKE_FIRE_SECONDS = 60, -- quanto tempo o boneco fica pegando fogo depois de 50 curtidas
	GIFTER_IDLE_MINUTES = 10, -- quem mandou presente fica bem mais
	DANCER_SCALE = 1.6, -- tamanho dos avatares na pista (1 = normal)
	TOP1_CROWN = true, -- coroa 3D no TOP 1 atual do pódio (false = desliga)
	VIP_MIN_COINS = 10, -- quem soma isso em presentes na live ganha o título 💎 VIP (0 = desliga)
	JOIN_FOCUS = true, -- câmera vai rapidinho em quem entra (false = desliga)
	JOIN_FOCUS_SECONDS = 2.5, -- quanto tempo em cada pessoa
	JOIN_FOCUS_MAX_QUEUE = 3, -- entrou muita gente junto: só os primeiros ganham foco
	GIFT_FOCUS_COOLDOWN = 20, -- quem manda presente ganha foco no máximo 1x a cada X segundos
	TIME_OF_DAY = 18.6, -- hora do dia: 17.5 = fim de tarde, 18.6 = pôr do sol, 19.5 = começo da noite
	BRIGHTNESS = 1, -- claridade geral da cena (0.7 = mais escuro, 1.3 = mais claro)
	GLOW = 0, -- brilho "embaçado" em volta das luzes (bloom). 0 = desligado (recomendado), 0.1 = leve
	PODIUM_FX = 0.5, -- força dos efeitos do novo TOP 1 (chuva de brilho e holofote). 0 = desliga, 1 = máximo
	PODIUM_FIRE = true, -- jatos de fogo no novo TOP 1 (false = desliga)
}

-- Danças grátis: quem entra começa com uma delas aleatória, e troca digitando o número
-- da posição na lista no chat (1, 2, 3... até 9). Cada linha pode ser:
--   { name = "Nome", emoteId = NUMERO },                   -- emote do Marketplace (número da URL do catálogo)
--   { name = "Nome", animationId = "rbxassetid://NUMERO" }, -- animação (a 1ª é a padrão do Roblox)
local FREE_DANCES = {
	{ name = "Brazilian Funk Footwork", emoteId = 88693910954718 },
	{ name = "Ya Funk Brazil Hips", emoteId = 92405532263152 },
	{ name = "Passinho Quebradeira", emoteId = 99054845091457 },
	{ name = "Chinese Sinister Shuffle", emoteId = 101641487657752 },
}

-- Cada presente faz uma dança. Em "gifts" coloque o nome do presente (em inglês e/ou português,
-- tanto faz maiúscula) ou o ID dele (número). O painel mostra o ID de cada presente que chega.
-- Presente que não está na lista não muda a dança (a pessoa continua com a que estava).
-- Todo presente conta moedas pro ranking do pódio e dá lugar garantido.
local GIFT_DANCES = {
	{ icon = "🌹", title = "Rosa", gifts = { "Rose", "Rosa" }, dance = { name = "Passinho do Jamal", emoteId = 72000852005319 } },
}

-- META DE SEGUIDORES BATIDA (o programa avisa): todo mundo faz a mesma dança por alguns
-- segundos, com confete caindo na pista, e depois volta cada um pra sua dança.
-- "dance" = posição na lista FREE_DANCES (1 = a primeira).
local PARTY = { dance = 1 }

-- PÓDIO: os 3 maiores presenteadores da live (soma de moedas, quem calcula é o programa).
-- Ficam lá em cima enquanto estiverem no top 3. Novo TOP 1 ganha câmera, fogo e brilho.
local PODIUM = {
	focusSeconds = 5, -- câmera no novo TOP 1 enquanto o pódio sobe
	scaleFirst = 2, -- tamanho do avatar no 1º lugar
	scaleOthers = 1.7, -- tamanho no 2º e 3º
}

-- Usada quando um emote é recusado pelo Roblox (dança padrão 1 do Roblox)
local BACKUP_DANCE_ID = "rbxassetid://507771019"

----------------------------------------------------------------------------------
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local InsertService = game:GetService("InsertService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local function log(...)
	print("[PistaDeDanca]", ...)
end

----------------------------------------------------------------------------------
-- CENÁRIO
----------------------------------------------------------------------------------
local FLOOR_TOP = 0.2
local TILE = 6
local COLS, ROWS = 5, 8 -- pista de 30 x 48 studs (estreita: a live é vertical 9:16)
local FLOOR_MIN_Z = -44
local PALETTE = {
	Color3.fromRGB(255, 47, 208),
	Color3.fromRGB(47, 107, 255),
	Color3.fromRGB(47, 232, 255),
	Color3.fromRGB(138, 47, 255),
	Color3.fromRGB(255, 210, 63),
}
local GOLD = Color3.fromRGB(255, 210, 63)
local RANK_ICON = { "🥇", "🥈", "🥉" }
local RANK_COLOR = { GOLD, Color3.fromRGB(220, 225, 235), Color3.fromRGB(230, 150, 90) }
local RANK_BG = { Color3.fromRGB(70, 45, 0), Color3.fromRGB(55, 60, 75), Color3.fromRGB(70, 35, 10) }

local old = workspace:FindFirstChild("PistaDeDanca")
if old then
	old:Destroy()
end
local root = Instance.new("Folder")
root.Name = "PistaDeDanca"
root.Parent = workspace
local dancersFolder = Instance.new("Folder")
dancersFolder.Name = "Dancarinos"
dancersFolder.Parent = root

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		if k ~= "Parent" then
			p[k] = v
		end
	end
	p.Parent = props.Parent or root
	return p
end

-- some com o chão padrão (mantém a colisão)
local baseplate = workspace:FindFirstChild("Baseplate")
if baseplate and baseplate:IsA("BasePart") then
	baseplate.Transparency = 1
	for _, c in ipairs(baseplate:GetChildren()) do
		if c:IsA("Texture") or c:IsA("Decal") then
			c:Destroy()
		end
	end
end

-- BAILE AO AR LIVRE: luz natural de fim de tarde (não estoura como neon), céu, paredão
-- preto no fundo, varal de lâmpadas nas laterais, casinhas e morro ao longe.
local B = CONFIG.BRIGHTNESS
for _, e in ipairs(Lighting:GetChildren()) do
	if e.Name == "PistaFX" or e:IsA("Sky") or e:IsA("Atmosphere") or e:IsA("PostEffect") then
		e:Destroy()
	end
end
Lighting.ClockTime = CONFIG.TIME_OF_DAY
Lighting.Brightness = 2 * B
Lighting.Ambient = Color3.fromRGB(math.min(255, 70 * B), math.min(255, 70 * B), math.min(255, 90 * B))
Lighting.OutdoorAmbient = Color3.fromRGB(math.min(255, 120 * B), math.min(255, 115 * B), math.min(255, 140 * B))
Lighting.ExposureCompensation = 0
Lighting.GlobalShadows = true
Lighting.FogEnd = 100000
local function fx(class, props)
	local e = Instance.new(class)
	e.Name = "PistaFX"
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = Lighting
	return e
end
fx("Sky", { StarCount = 3000, CelestialBodiesShown = true })
fx("Atmosphere", { Density = 0.3, Offset = 0.15, Color = Color3.fromRGB(200, 160, 200), Decay = Color3.fromRGB(100, 70, 130), Glare = 0, Haze = 1.2 })
fx("BloomEffect", { Intensity = CONFIG.GLOW, Size = 16, Threshold = 2.5, Enabled = CONFIG.GLOW > 0 })
fx("ColorCorrectionEffect", { Saturation = 0.15, Contrast = 0.05 })

-- Chão de concreto em volta + plataforma escura da pista
part({ Name = "Chao", Size = Vector3.new(400, 1, 400), Position = Vector3.new(0, FLOOR_TOP - 1.2, -60), Color = Color3.fromRGB(72, 70, 74), Material = Enum.Material.Concrete })
part({
	Name = "Base",
	Size = Vector3.new(COLS * TILE + 4, 1, ROWS * TILE + 30),
	Position = Vector3.new(0, FLOOR_TOP - 0.7, FLOOR_MIN_Z + ROWS * TILE / 2 - 10),
	Color = Color3.fromRGB(22, 20, 26),
	Material = Enum.Material.SmoothPlastic,
})

-- Azulejos coloridos SEM neon (mudam de cor, mas não brilham nem estouram)
local TILE_PALETTE = PALETTE
local tiles = {}
for c = 0, COLS - 1 do
	for r = 0, ROWS - 1 do
		local t = part({
			Name = "Azulejo",
			Size = Vector3.new(TILE - 0.3, 0.4, TILE - 0.3),
			Position = Vector3.new(-COLS * TILE / 2 + TILE / 2 + c * TILE, FLOOR_TOP - 0.2, FLOOR_MIN_Z + TILE / 2 + r * TILE),
			Material = Enum.Material.SmoothPlastic,
			Reflectance = 0.05,
			Color = TILE_PALETTE[math.random(#TILE_PALETTE)],
		})
		table.insert(tiles, t)
	end
end

-- PAREDÃO: 6 x 3 caixas de som pretas com alto-falantes (pulsam no ritmo)
local PAREDAO_Z = -57
local BOX = 5
local speakers = {} -- { cone, cap, base } pra animação
for col = 0, 5 do
	for row = 0, 2 do
		local cx = -15 + BOX / 2 + col * BOX
		local cy = FLOOR_TOP + BOX / 2 + row * BOX
		local front = PAREDAO_Z + 2
		part({ Name = "Caixa", Size = Vector3.new(BOX - 0.15, BOX - 0.15, 4), Position = Vector3.new(cx, cy, PAREDAO_Z), Color = Color3.fromRGB(14, 14, 17), Material = Enum.Material.SmoothPlastic })
		local facing = CFrame.Angles(0, math.rad(90), 0) -- cilindro virado pra frente (+Z)
		part({ Name = "Aro", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 4.3, 4.3), CFrame = CFrame.new(cx, cy, front + 0.05) * facing, Color = Color3.fromRGB(60, 60, 66), Material = Enum.Material.Metal, CanCollide = false })
		local base = CFrame.new(cx, cy, front + 0.2) * facing
		local cone = part({ Name = "Cone", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 3.7, 3.7), CFrame = base, Color = Color3.fromRGB(32, 32, 36), Material = Enum.Material.SmoothPlastic, CanCollide = false })
		local cap = part({ Name = "Miolo", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.35, 1.2, 1.2), CFrame = base * CFrame.new(0.1, 0, 0), Color = Color3.fromRGB(18, 18, 20), Material = Enum.Material.SmoothPlastic, CanCollide = false })
		table.insert(speakers, { cone = cone, cap = cap, base = base })
	end
end
-- filete de LED roxo em cima do paredão
part({ Name = "LedParedao", Size = Vector3.new(30, 0.3, 0.3), Position = Vector3.new(0, FLOOR_TOP + 3 * BOX + 0.1, PAREDAO_Z + 2), Color = Color3.fromRGB(170, 70, 255), Material = Enum.Material.Neon, CanCollide = false })
-- treliça que segura a placa (a placa fica em cima do paredão)
for _, x in ipairs({ -17.1, 17.1 }) do
	part({ Name = "Trelica", Size = Vector3.new(0.8, 34, 0.8), Position = Vector3.new(x, FLOOR_TOP + 17, -58.6), Color = Color3.fromRGB(45, 45, 50), Material = Enum.Material.Metal })
end
part({ Name = "Trelica", Size = Vector3.new(35, 0.8, 0.8), Position = Vector3.new(0, FLOOR_TOP + 34.4, -58.6), Color = Color3.fromRGB(45, 45, 50), Material = Enum.Material.Metal })

-- Varal de lâmpadas nas laterais da pista (luz quente e suave)
local BULB = Color3.fromRGB(255, 205, 140)
for _, side in ipairs({ -1, 1 }) do
	local x = side * 17.5
	local poles = { -46, -32, -18, -4 }
	for _, z in ipairs(poles) do
		part({ Name = "Poste", Size = Vector3.new(0.5, 14, 0.5), Position = Vector3.new(x, FLOOR_TOP + 7, z), Color = Color3.fromRGB(70, 50, 35), Material = Enum.Material.Wood })
	end
	for i = 1, #poles - 1 do
		local z1, z2 = poles[i], poles[i + 1]
		for b = 0, 9 do
			local k = b / 9
			local sag = math.sin(k * math.pi) * 1.6 -- fio caído entre os postes
			local bulb = part({ Name = "Lampada", Shape = Enum.PartType.Ball, Size = Vector3.new(0.45, 0.45, 0.45), Position = Vector3.new(x, FLOOR_TOP + 13.6 - sag, z1 + (z2 - z1) * k), Color = BULB, Material = Enum.Material.Neon, CanCollide = false })
			if b == 5 then
				local pl = Instance.new("PointLight")
				pl.Brightness = 0.7 * B
				pl.Range = 18
				pl.Color = BULB
				pl.Parent = bulb
			end
		end
	end
end

-- Luz branca suave de frente (rosto dos avatares)
local front = part({ Name = "LuzFrente", Size = Vector3.new(1, 1, 1), Position = Vector3.new(0, 24, 12), Transparency = 1, CanCollide = false })
front.CFrame = CFrame.lookAt(front.Position, Vector3.new(0, 0, -24)) * CFrame.Angles(math.rad(90), 0, 0)
local frontLight = Instance.new("SpotLight")
frontLight.Face = Enum.NormalId.Bottom
frontLight.Brightness = 1.2 * B
frontLight.Range = 60
frontLight.Angle = 90
frontLight.Color = Color3.fromRGB(255, 245, 235)
frontLight.Shadows = false
frontLight.Parent = front

-- 2 holofotes coloridos fracos varrendo a pista (só pra dar movimento)
local spots = {}
for i, x in ipairs({ -12, 12 }) do
	local s = part({ Name = "Holofote", Size = Vector3.new(1, 1, 1), Position = Vector3.new(x, 30, -24), Transparency = 1, CanCollide = false })
	local sl = Instance.new("SpotLight")
	sl.Face = Enum.NormalId.Bottom
	sl.Brightness = 1.2 * B
	sl.Range = 60
	sl.Angle = 28
	sl.Color = i == 1 and Color3.fromRGB(200, 80, 255) or Color3.fromRGB(60, 200, 255)
	sl.Parent = s
	table.insert(spots, { part = s, base = s.Position, phase = i * 2.1 })
end

-- Casinhas dos dois lados (com laje, caixa d'água e janelas acesas)
local HOUSE_COLORS = {
	Color3.fromRGB(232, 205, 160), Color3.fromRGB(205, 125, 95), Color3.fromRGB(150, 180, 205), Color3.fromRGB(225, 222, 210),
	Color3.fromRGB(185, 145, 175), Color3.fromRGB(165, 195, 145), Color3.fromRGB(240, 185, 120), Color3.fromRGB(200, 90, 90),
}
local WINDOW_ON, WINDOW_OFF = Color3.fromRGB(255, 215, 150), Color3.fromRGB(40, 48, 60)
local rng = Random.new(42) -- sempre o mesmo bairro
local function house(x, z, w, d, h)
	local y = FLOOR_TOP - 0.7
	part({ Name = "Casa", Size = Vector3.new(w, h, d), Position = Vector3.new(x, y + h / 2, z), Color = HOUSE_COLORS[rng:NextInteger(1, #HOUSE_COLORS)], Material = Enum.Material.Concrete })
	if rng:NextNumber() < 0.5 then
		part({ Name = "CaixaDagua", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 2.6, 2.6), CFrame = CFrame.new(x + w / 4, y + h + 0.8, z - d / 4) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(40, 90, 170), Material = Enum.Material.SmoothPlastic })
	end
	-- janelas na parede virada pra pista (lado de dentro) e na da frente
	local inner = x > 0 and -1 or 1
	local floors = math.max(1, math.floor(h / 6))
	for f = 1, floors do
		local wy = y + (f - 0.45) * (h / floors)
		for _, dz in ipairs({ -d / 4, d / 4 }) do
			local lit = rng:NextNumber() < 0.6
			part({ Name = "Janela", Size = Vector3.new(0.1, 1.8, 1.6), Position = Vector3.new(x + inner * (w / 2 + 0.05), wy, z + dz), Color = lit and WINDOW_ON or WINDOW_OFF, Material = lit and Enum.Material.Neon or Enum.Material.SmoothPlastic, CanCollide = false })
		end
		local lit = rng:NextNumber() < 0.6
		part({ Name = "Janela", Size = Vector3.new(1.6, 1.8, 0.1), Position = Vector3.new(x, wy, z + d / 2 + 0.05), Color = lit and WINDOW_ON or WINDOW_OFF, Material = lit and Enum.Material.Neon or Enum.Material.SmoothPlastic, CanCollide = false })
	end
end
for _, side in ipairs({ -1, 1 }) do
	for _, ax in ipairs({ 29, 40, 51, 62 }) do
		for z = -108, -12, 12 do
			if rng:NextNumber() < 0.75 then
				house(side * (ax + rng:NextNumber() * 1.5), z + rng:NextNumber() * 2, rng:NextNumber(8, 10), rng:NextNumber(8, 10), rng:NextNumber(7, 17))
			end
		end
	end
end
-- árvores entre a pista e as casas
for _, side in ipairs({ -1, 1 }) do
	for _, z in ipairs({ -52, -36, -22, -8 }) do
		local x = side * 21
		part({ Name = "Tronco", Shape = Enum.PartType.Cylinder, Size = Vector3.new(6, 0.9, 0.9), CFrame = CFrame.new(x, FLOOR_TOP + 2.3, z) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(85, 60, 40), Material = Enum.Material.Wood })
		part({ Name = "Copa", Shape = Enum.PartType.Ball, Size = Vector3.new(5.5, 5.5, 5.5), Position = Vector3.new(x, FLOOR_TOP + 6.8, z), Color = Color3.fromRGB(55, 105, 55), Material = Enum.Material.Grass })
	end
end
-- morro ao longe com luzinhas de casas
for _, hill in ipairs({ { x = -70, r = 90 }, { x = 30, r = 110 }, { x = 120, r = 80 } }) do
	local center = Vector3.new(hill.x, -hill.r * 0.55, -260)
	part({ Name = "Morro", Shape = Enum.PartType.Ball, Size = Vector3.new(hill.r * 2, hill.r * 2, hill.r * 2), Position = center, Color = Color3.fromRGB(45, 60, 50), Material = Enum.Material.Grass, CanCollide = false })
	for _ = 1, 40 do
		local a = rng:NextNumber(math.rad(25), math.rad(155))
		local dir = Vector3.new(math.cos(a) * 0.9, math.sin(a), 0.45).Unit
		part({ Name = "LuzMorro", Size = Vector3.new(1.4, 1.4, 1.4), Position = center + dir * (hill.r + 0.3), Color = WINDOW_ON, Material = Enum.Material.Neon, CanCollide = false })
	end
end

----------------------------------------------------------------------------------
-- PÓDIOS (bolos com lâmpadas, escondidos embaixo do chão até ter alguém no top 3)
----------------------------------------------------------------------------------
local podiums = {}

local function buildPodium(rank, pos, tiers, scale)
	local m = Instance.new("Model")
	m.Name = "Podio" .. rank
	m.Parent = root
	local height = 0
	for _, t in ipairs(tiers) do
		height += t.h
	end
	local pd = {
		rank = rank,
		pos = pos,
		model = m,
		height = height,
		downY = FLOOR_TOP - height - 0.6, -- base quando escondido
		upY = FLOOR_TOP - 0.3, -- base quando levantado
		scale = scale,
		bulbs = {},
		alpha = Instance.new("NumberValue"), -- 0 = escondido, 1 = levantado
		rider = nil, -- { model, feetOffset } quem sobe junto
		occupant = nil, -- tiktokId
	}
	local core = part({ Name = "Centro", Size = Vector3.new(1, 1, 1), Transparency = 1, CanCollide = false, Parent = m })
	core.CFrame = CFrame.new(pos.X, pd.downY, pos.Z)
	m.PrimaryPart = core
	local y = pd.downY
	for i, t in ipairs(tiers) do
		local cy = y + t.h / 2
		part({
			Name = "Andar" .. i,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(t.h, t.d, t.d),
			CFrame = CFrame.new(pos.X, cy, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(22, 18, 32),
			Material = Enum.Material.SmoothPlastic,
			Parent = m,
		})
		-- anel no topo de cada andar, na cor da colocação
		part({
			Name = "Anel" .. i,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.15, t.d + 0.3, t.d + 0.3),
			CFrame = CFrame.new(pos.X, y + t.h, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = rank == 1 and Color3.fromRGB(160, 60, 255) or RANK_COLOR[rank],
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = m,
		})
		-- lâmpadas em volta (estilo letreiro de teatro)
		local count = math.floor(t.d * 1.8)
		for b = 1, count do
			local a = (b / count) * math.pi * 2
			table.insert(pd.bulbs, part({
				Name = "Lampada",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(0.45, 0.45, 0.45),
				Position = Vector3.new(pos.X + math.cos(a) * t.d / 2, cy, pos.Z + math.sin(a) * t.d / 2),
				Color = GOLD,
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = m,
			}))
		end
		y += t.h
	end
	-- placa com a medalha na frente do primeiro andar
	local badge = Instance.new("BillboardGui")
	badge.Size = UDim2.new(2.6, 0, 2.6, 0)
	badge.StudsOffsetWorldSpace = Vector3.new(0, tiers[1].h / 2, tiers[1].d / 2 + 0.6)
	badge.Adornee = core
	badge.LightInfluence = 0
	badge.Parent = core
	local medal = Instance.new("TextLabel")
	medal.Size = UDim2.fromScale(1, 1)
	medal.BackgroundTransparency = 1
	medal.TextScaled = true
	medal.Text = RANK_ICON[rank]
	medal.Parent = badge

	pd.topY = function(a)
		return pd.downY + (pd.upY - pd.downY) * a + pd.height
	end
	pd.alpha.Changed:Connect(function(a)
		m:PivotTo(CFrame.new(pos.X, pd.downY + (pd.upY - pd.downY) * a, pos.Z))
		local r = pd.rider
		if r and r.model.Parent then
			local p = r.model:GetPivot()
			r.model:PivotTo(p + Vector3.new(0, pd.topY(a) + r.feetOffset - p.Position.Y, 0))
		end
	end)
	podiums[rank] = pd
	return pd
end

-- 1º no centro e mais alto, 2º à esquerda, 3º à direita (como pódio de verdade)
buildPodium(1, Vector3.new(0, 0, -50), { { d = 11, h = 2.4 }, { d = 8, h = 2.3 }, { d = 5.2, h = 2.3 } }, PODIUM.scaleFirst)
buildPodium(2, Vector3.new(-10.5, 0, -49), { { d = 8, h = 2.2 }, { d = 5.5, h = 2.1 } }, PODIUM.scaleOthers)
buildPodium(3, Vector3.new(10.5, 0, -49), { { d = 8, h = 1.6 }, { d = 5.5, h = 1.5 } }, PODIUM.scaleOthers)

-- Efeitos do 1º lugar: holofote dourado, jatos de fogo e chuva de brilho
local firstPos = podiums[1].pos
local podiumLightPart = part({ Name = "HolofotePodio", Size = Vector3.new(1, 1, 1), Position = firstPos + Vector3.new(0, 34, 10), Transparency = 1, CanCollide = false })
podiumLightPart.CFrame = CFrame.lookAt(podiumLightPart.Position, firstPos + Vector3.new(0, 8, 0)) * CFrame.Angles(math.rad(90), 0, 0)
local podiumLight = Instance.new("SpotLight")
podiumLight.Face = Enum.NormalId.Bottom
podiumLight.Brightness = 0
podiumLight.Range = 50
podiumLight.Angle = 30
podiumLight.Color = Color3.fromRGB(255, 235, 180)
podiumLight.Parent = podiumLightPart

local flames = {}
for _, x in ipairs({ -15.5, 15.5 }) do
	local f = part({ Name = "JatoFogo", Size = Vector3.new(1, 1, 1), Position = Vector3.new(x, FLOOR_TOP + 0.5, firstPos.Z), Transparency = 1, CanCollide = false })
	local fire = Instance.new("Fire")
	fire.Size = 12
	fire.Heat = 25
	fire.Color = Color3.fromRGB(255, 140, 40)
	fire.SecondaryColor = Color3.fromRGB(255, 230, 120)
	fire.Enabled = false
	fire.Parent = f
	table.insert(flames, fire)
end

local sparklePart = part({ Name = "ChuvaBrilho", Size = Vector3.new(24, 1, 16), Position = firstPos + Vector3.new(0, 34, 8), Transparency = 1, CanCollide = false })
local sparkle = Instance.new("ParticleEmitter")
sparkle.EmissionDirection = Enum.NormalId.Bottom
sparkle.Rate = 50 * CONFIG.PODIUM_FX
sparkle.Lifetime = NumberRange.new(3, 4.5)
sparkle.Speed = NumberRange.new(6, 10)
sparkle.SpreadAngle = Vector2.new(15, 15)
sparkle.Size = NumberSequence.new(0.25)
sparkle.LightEmission = 0.4 * CONFIG.PODIUM_FX -- brilho próprio das partículas (somado ao bloom estoura fácil)
sparkle.Color = ColorSequence.new(Color3.fromRGB(255, 120, 255), Color3.fromRGB(170, 120, 255))
sparkle.Enabled = false
sparkle.Parent = sparklePart

-- Confete da meta de seguidores: cai sobre a pista inteira
local confettiPart = part({ Name = "Confete", Size = Vector3.new(44, 1, 34), Position = Vector3.new(0, FLOOR_TOP + 30, -30), Transparency = 1, CanCollide = false })
local confetti = Instance.new("ParticleEmitter")
confetti.EmissionDirection = Enum.NormalId.Bottom
confetti.Rate = 120
confetti.Lifetime = NumberRange.new(4, 6)
confetti.Speed = NumberRange.new(5, 9)
confetti.SpreadAngle = Vector2.new(25, 25)
confetti.Size = NumberSequence.new(0.35)
confetti.Rotation = NumberRange.new(0, 360)
confetti.RotSpeed = NumberRange.new(-200, 200)
confetti.LightEmission = 0.2
confetti.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 210, 63)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 95, 162)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(61, 220, 132)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(63, 215, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(139, 92, 246)),
})
confetti.Enabled = false
confetti.Parent = confettiPart

-- Quem o celular da live deve focar (o script da câmera lê isto)
local focus = ReplicatedStorage:FindFirstChild("PistaFocus") or Instance.new("ObjectValue")
focus.Name = "PistaFocus"
focus.Value = nil
focus.Parent = ReplicatedStorage

----------------------------------------------------------------------------------
-- PLACA NO FUNDO: título, regras, placar do pódio e status
----------------------------------------------------------------------------------
-- 33 x 18 studs: o máximo sem invadir o perfil do TikTok (em cima), a lista de músicas (direita)
-- e o pódio (embaixo). Vai do topo do paredão até a treliça.
local SIGN_W, SIGN_H = 33, 18
local sign = part({ Name = "Placa", Size = Vector3.new(SIGN_W, SIGN_H, 0.5), Position = Vector3.new(0, FLOOR_TOP + 16 + SIGN_H / 2, -58.6), Color = Color3.fromRGB(12, 8, 28) })
local gui = Instance.new("SurfaceGui")
gui.Face = Enum.NormalId.Back -- virada pra câmera
gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
gui.CanvasSize = Vector2.new(1188, 648) -- mesma proporção da placa (36 px por stud)
gui.LightInfluence = 0
gui.Parent = sign
local function label(text, y, h, size, color)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, -40, 0, h)
	l.Position = UDim2.new(0, 20, 0, y)
	l.Font = Enum.Font.FredokaOne
	-- diminui sozinho se o texto não couber (nunca passa do tamanho pedido)
	l.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = size
	limit.Parent = l
	l.TextColor3 = color or Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0
	l.TextWrapped = true
	l.Text = text
	l.Parent = gui
	return l
end
local giftLine = {}
for _, g in ipairs(GIFT_DANCES) do
	table.insert(giftLine, ("%s %s = %s"):format(g.icon or "🎁", g.title or tostring(g.gifts[1]), g.dance.name))
end
label("PISTA DE DANÇA", 2, 118, 112, GOLD)
local danceNumbers = {}
for i = 1, math.min(#FREE_DANCES, 9) do
	table.insert(danceNumbers, tostring(i))
end
label("💬 COMENTE pra entrar  •  " .. table.concat(danceNumbers, " ") .. " = trocar dança", 120, 66, 54, Color3.fromRGB(47, 232, 255))
label("!rbx SEUNICK = seu avatar  •  💜 Seguir = prioridade  •  🎁 Presente = LUGAR GARANTIDO", 190, 56, 38, Color3.fromRGB(255, 95, 162))
table.insert(giftLine, "❤️ 50 curtidas = 🔥")
label(table.concat(giftLine, "  •  "), 250, 54, 44)
local rankLabel = label("🏆 Top 3 presenteadores sobem no PÓDIO!", 308, 58, 44, GOLD) -- vira "🏆 PÓDIO: 🥇 fulano 31 • ..." 
local countLabel = label("0 dançando", 372, 50, 40, Color3.fromRGB(200, 160, 255))
local musicLabel = label("", 426, 50, 36, Color3.fromRGB(47, 232, 255))
local statusLabel = label("Conectando ao programa...", 482, 110, 40, Color3.fromRGB(200, 200, 255))

-- Animação do cenário: holofotes varrendo, paredão pulsando e azulejos trocando de cor
local t0 = os.clock()
RunService.Heartbeat:Connect(function()
	local t = os.clock() - t0
	for _, sp in ipairs(spots) do
		sp.part.CFrame = CFrame.new(sp.base) * CFrame.Angles(math.sin(t * 0.7 + sp.phase) * 0.5, 0, math.cos(t * 0.5 + sp.phase) * 0.5)
	end
end)
task.spawn(function()
	local beat = 60 / 128 -- batida de funk
	while true do
		for _, sk in ipairs(speakers) do
			sk.cone.CFrame = sk.base * CFrame.new(0.25, 0, 0)
			sk.cap.CFrame = sk.base * CFrame.new(0.35, 0, 0)
		end
		task.wait(0.09)
		for _, sk in ipairs(speakers) do
			sk.cone.CFrame = sk.base
			sk.cap.CFrame = sk.base * CFrame.new(0.1, 0, 0)
		end
		task.wait(beat - 0.09)
	end
end)
task.spawn(function()
	while true do
		for _ = 1, 8 do
			tiles[math.random(#tiles)].Color = TILE_PALETTE[math.random(#TILE_PALETTE)]
		end
		task.wait(0.35)
	end
end)
-- lâmpadas dos pódios ocupados piscam
task.spawn(function()
	local on = false
	while true do
		on = not on
		for _, pd in ipairs(podiums) do
			if pd.occupant then
				for i, b in ipairs(pd.bulbs) do
					b.Color = ((i % 2 == 0) == on) and GOLD or Color3.fromRGB(90, 60, 10)
				end
			end
		end
		task.wait(0.3)
	end
end)

----------------------------------------------------------------------------------
-- DANÇAS
----------------------------------------------------------------------------------
-- Emote do Roblox carrega direto; emote de outro criador usa o plano B (PlayEmote)
local function resolveDance(entry)
	if entry.animationId or not entry.emoteId then
		return entry
	end
	local ok, model = pcall(InsertService.LoadAsset, InsertService, entry.emoteId)
	local id
	if ok and model then
		local anim = model:FindFirstChildWhichIsA("Animation", true)
		if anim then
			id = anim.AnimationId
		end
		model:Destroy()
	end
	if id then
		log(("Emote '%s' carregado (%s)"):format(entry.name, id))
		return { name = entry.name, animationId = id }
	end
	log(("Emote '%s' (%s) vai usar o plano B (PlayEmote)"):format(entry.name, tostring(entry.emoteId)))
	return { name = entry.name, emoteId = entry.emoteId }
end

for i, dance in ipairs(FREE_DANCES) do
	FREE_DANCES[i] = resolveDance(dance)
end
for _, g in ipairs(GIFT_DANCES) do
	g.dance = resolveDance(g.dance)
end

local function giftMatches(list, ev)
	for _, key in ipairs(list or {}) do
		if type(key) == "number" and ev.giftId ~= nil and tonumber(ev.giftId) == key then
			return true
		end
		if type(key) == "string" and ev.giftName and key:lower() == tostring(ev.giftName):lower() then
			return true
		end
	end
	return false
end

local function danceForGift(ev)
	for _, g in ipairs(GIFT_DANCES) do
		if giftMatches(g.gifts, ev) then
			return g.dance
		end
	end
	return nil -- presente sem dança própria: mantém a dança atual
end

----------------------------------------------------------------------------------
-- DANÇARINOS
----------------------------------------------------------------------------------
local dancers = {} -- tiktokId -> dados
local dancerCount = 0
local userIdCache = {}
local rankOf = {} -- tiktokId -> 1/2/3 (top 3 de presentes, vindo do programa)
local coinsById = {} -- tiktokId -> moedas mandadas nesta live (pro título VIP; não some se a pessoa sair da pista)

-- 16 lugares em zigue-zague (cada fileira deslocada da da frente, ninguém fica atrás de ninguém).
-- Calculado pra tela vertical: pés entre 54% e 71% da altura, longe das bordas e dos comentários.
-- "prio" = ordem em que os lugares são ocupados (as fileiras do meio aparecem melhor).
local SLOT_ROWS = {
	{ z = -22, xs = { -10, 0, 10 }, prio = 1 },
	{ z = -28, xs = { -5, 5 }, prio = 2 },
	{ z = -34, xs = { -10, 0, 10 }, prio = 3 },
	{ z = -16, xs = { -5, 5 }, prio = 4 },
	{ z = -40, xs = { -5, 5 }, prio = 5 },
	-- pontas (16%-22% e 78%-84% da largura): só enchem quando a pista já tem 12
	{ z = -28, xs = { -15, 15 }, prio = 6 },
	{ z = -40, xs = { -15, 15 }, prio = 6 },
}
local SLOTS, SLOT_PRIO = {}, {}
for _, row in ipairs(SLOT_ROWS) do
	for _, x in ipairs(row.xs) do
		table.insert(SLOTS, Vector3.new(x, FLOOR_TOP, row.z))
		table.insert(SLOT_PRIO, row.prio)
	end
end
CONFIG.MAX_DANCERS = math.min(CONFIG.MAX_DANCERS, #SLOTS)
local usedSlots = {}

local function setStatus(text)
	statusLabel.Text = text
end
local function refreshCount()
	countLabel.Text = ("%d / %d na pista"):format(dancerCount, CONFIG.MAX_DANCERS)
end
refreshCount()

local function feedback(payload)
	task.spawn(function()
		local url = ("%s/roblox/feedback?key=%s"):format(CONFIG.SERVER_URL, HttpService:UrlEncode(CONFIG.KEY))
		pcall(HttpService.PostAsync, HttpService, url, HttpService:JSONEncode(payload), Enum.HttpContentType.ApplicationJson)
	end)
end

-- Texto de fora do Roblox precisa passar pelo filtro antes de aparecer no jogo
local function filtered(text)
	local p = Players:GetPlayers()[1]
	if not p or not text then
		return nil
	end
	local ok, res = pcall(function()
		return TextService:FilterStringAsync(text, p.UserId):GetNonChatStringForBroadcastAsync()
	end)
	return ok and res or nil
end

-- pega um lugar livre da melhor fileira disponível (sorteado dentro da fileira)
local function freeSlot()
	local best, free = math.huge, {}
	for i = 1, #SLOTS do
		if not usedSlots[i] then
			if SLOT_PRIO[i] < best then
				best, free = SLOT_PRIO[i], { i }
			elseif SLOT_PRIO[i] == best then
				table.insert(free, i)
			end
		end
	end
	if #free == 0 then
		return nil
	end
	return free[math.random(#free)]
end

-- Coloca o modelo com os pés no chão (funciona pra qualquer tamanho de avatar)
local function placeOnGround(model, pos, groundY, yaw)
	model:PivotTo(CFrame.new(pos.X, groundY + 20, pos.Z) * CFrame.Angles(0, yaw, 0))
	local cf, size = model:GetBoundingBox()
	local bottom = cf.Position.Y - size.Y / 2
	model:PivotTo(model:GetPivot() - Vector3.new(0, bottom - groundY, 0))
end

-- w/h em studs: o texto fica menor no fundo da pista, como no mundo real
local function billboard(adornee, offsetY, w, h)
	local b = Instance.new("BillboardGui")
	b.Adornee = adornee
	b.Size = UDim2.new(w, 0, h, 0)
	b.StudsOffset = Vector3.new(0, offsetY, 0)
	b.AlwaysOnTop = false
	b.LightInfluence = 0
	b.MaxDistance = 1000
	b.Parent = adornee
	return b
end

local playDance

-- Plano B pra emotes de outros criadores: equipa no avatar e usa Humanoid:PlayEmote
local function playEmote(d, dance)
	local humanoid = d.model:FindFirstChildOfClass("Humanoid")
	local ok, err = pcall(function()
		local desc = humanoid:GetAppliedDescription()
		desc:SetEmotes({ [dance.name] = { dance.emoteId } })
		desc:SetEquippedEmotes({ { Slot = 1, Name = dance.name } })
		humanoid:ApplyDescription(desc)
	end)
	if not ok then
		warn(("[PistaDeDanca] Plano B falhou ao equipar '%s': %s"):format(dance.name, tostring(err)))
		return false
	end
	local before = {}
	for _, t in ipairs(d.animator:GetPlayingAnimationTracks()) do
		before[t] = true
	end
	local okPlay, played = pcall(humanoid.PlayEmote, humanoid, dance.name)
	if not okPlay or not played then
		warn(("[PistaDeDanca] Plano B: PlayEmote recusou '%s': %s"):format(dance.name, tostring(played)))
		return false
	end
	-- pega a animação que o emote começou, pra deixar em loop
	task.wait(0.1)
	for _, t in ipairs(d.animator:GetPlayingAnimationTracks()) do
		if not before[t] then
			t.Looped = true
			d.track = t
		end
	end
	if not dance.reported then
		dance.reported = true
		log(("Plano B funcionou: '%s' tocando"):format(dance.name))
	end
	return true
end

function playDance(d, dance, keepCurrent)
	if not keepCurrent then
		d.currentDance = dance -- a festa da meta usa isto pra devolver a dança de cada um
	end
	if d.track then
		d.track:Stop(0.3)
		d.track = nil
	end
	if dance.emoteId and not dance.animationId then
		if dance.broken or not playEmote(d, dance) then
			dance.broken = true -- não tenta de novo a cada presente
			return playDance(d, { name = dance.name, animationId = BACKUP_DANCE_ID, speed = 1.6 }, true)
		end
		return
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = dance.animationId
	local ok, track = pcall(function()
		return d.animator:LoadAnimation(anim)
	end)
	if not ok or not track then
		warn("[PistaDeDanca] Falha ao carregar animação", dance.animationId, track)
		return
	end
	track.Looped = true
	track.Priority = Enum.AnimationPriority.Action
	track:Play(0.3)
	track:AdjustSpeed(dance.speed or 1)
	d.track = track
end

-- quem está no top 3 não sai da pista
local function isProtected(id)
	return rankOf[id] ~= nil
end

local function removeDancer(id)
	local d = dancers[id]
	if not d then
		return
	end
	dancers[id] = nil
	usedSlots[d.slot] = nil
	dancerCount -= 1
	if d.track then
		d.track:Stop()
	end
	d.model:Destroy()
	refreshCount()
end

-- Nível na fila: 3 = mandou presente, 2 = segue o perfil, 1 = só comentou/curtiu
local function levelOf(x)
	return x.vip and 3 or x.follower and 2 or 1
end

-- Pista cheia: sai alguém de nível MENOR que o de quem quer entrar (o mais parado primeiro).
-- Do mesmo nível, só se estiver parado há SWAP_SECONDS (presente troca com presente sem esperar).
-- Top 3 nunca sai.
local function findEvictable(job)
	local level = levelOf(job)
	local now = os.clock()
	local candidate
	for id, d in pairs(dancers) do
		if not isProtected(id) and not d.onPodium then
			local dl = levelOf(d)
			local ok = dl < level or (dl == level and (level == 3 or now - d.lastActive >= CONFIG.SWAP_SECONDS))
			if ok and (not candidate or dl < levelOf(candidate) or (dl == levelOf(candidate) and d.lastActive < candidate.lastActive)) then
				candidate = d
			end
		end
	end
	return candidate
end

local kingId = nil -- rei da curtida atual (tiktokId)

local function styleName(d)
	local r = d.onPodium
	if r then
		d.nameLabel.Text = RANK_ICON[r] .. " " .. d.displayName
		d.nameLabel.TextColor3 = RANK_COLOR[r]
		d.nameLabel.BackgroundColor3 = RANK_BG[r]
	elseif d.id == kingId then
		d.nameLabel.Text = "❤️ REI DA CURTIDA " .. d.displayName
		d.nameLabel.TextColor3 = Color3.new(1, 1, 1)
		d.nameLabel.BackgroundColor3 = Color3.fromRGB(220, 30, 70)
	elseif CONFIG.VIP_MIN_COINS > 0 and (coinsById[d.id] or 0) >= CONFIG.VIP_MIN_COINS then
		d.nameLabel.Text = "💎 VIP " .. d.displayName
		d.nameLabel.TextColor3 = Color3.fromRGB(255, 240, 255)
		d.nameLabel.BackgroundColor3 = Color3.fromRGB(110, 40, 200)
	elseif d.vip then
		d.nameLabel.Text = "🌹 " .. d.displayName
		d.nameLabel.TextColor3 = Color3.new(1, 1, 1)
		d.nameLabel.BackgroundColor3 = Color3.fromRGB(200, 40, 120)
	elseif d.follower then
		d.nameLabel.Text = "💜 " .. d.displayName
		d.nameLabel.TextColor3 = Color3.new(1, 1, 1)
		d.nameLabel.BackgroundColor3 = Color3.fromRGB(80, 30, 140)
	else
		d.nameLabel.Text = d.displayName
		d.nameLabel.TextColor3 = Color3.new(1, 1, 1)
		d.nameLabel.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	end
	if d.fire then
		d.nameLabel.Text = "🔥 " .. d.nameLabel.Text -- 50 curtidas: pegando fogo
	end
end

----------------------------------------------------------------------------------
-- FOCO DA CÂMERA (quem entra ganha 2-3s de destaque; novo TOP 1 tem prioridade)
----------------------------------------------------------------------------------
local focusQueue = {} -- { id, isGift, label }
local focusUntil = 0 -- até quando o foco atual vale (os.clock)
local lastGiftFocus = {} -- id -> os.clock
local showingFirst = false -- novo TOP 1 subindo: segura a fila

local function setFocus(d, kind, label, seconds)
	focus.Value = d.model
	focus:SetAttribute("Kind", kind)
	focus:SetAttribute("Label", label)
	focus:SetAttribute("Name", d.displayName)
	focus:SetAttribute("Start", workspace:GetServerTimeNow())
	focus:SetAttribute("Until", workspace:GetServerTimeNow() + seconds)
	focusUntil = os.clock() + seconds
end

local function requestFocus(d, isGift, customLabel)
	if not CONFIG.JOIN_FOCUS then
		return
	end
	for _, f in ipairs(focusQueue) do
		if f.id == d.id then
			return -- já está na fila
		end
	end
	if isGift then
		local last = lastGiftFocus[d.id]
		if last and os.clock() - last < CONFIG.GIFT_FOCUS_COOLDOWN then
			return
		end
		lastGiftFocus[d.id] = os.clock()
		-- presente fura a fila (fica atrás só de outros presentes)
		local pos = 1
		while focusQueue[pos] and focusQueue[pos].isGift do
			pos += 1
		end
		table.insert(focusQueue, pos, { id = d.id, isGift = true, label = customLabel or "🌹 mandou presente!" })
	elseif #focusQueue < CONFIG.JOIN_FOCUS_MAX_QUEUE then
		table.insert(focusQueue, { id = d.id, label = "entrou na pista! 🕺" })
	end
end

local function createDancer(job)
	local existing = dancers[job.tiktokId]
	if existing then
		if not job.robloxName or existing.robloxName == job.robloxName then
			existing.lastActive = os.clock()
			if job.follower and not existing.follower then
				existing.follower = true
				styleName(existing)
			end
			return existing
		end
		if existing.onPodium then
			return existing -- está no pódio: troca de avatar fica pra quando descer
		end
		removeDancer(job.tiktokId) -- trocou de nick: recria com o avatar novo
	end

	-- confere a vaga antes de baixar o avatar (curtida só entra se sobrar vaga)
	if dancerCount >= CONFIG.MAX_DANCERS and (job.soft or not findEvictable(job)) then
		if job.robloxName and not job.soft then
			feedback({ ok = false, tiktokId = job.tiktokId, tiktokNick = job.tiktokNick, robloxName = job.robloxName, reason = "pista cheia: siga o perfil ou mande uma rosa pra ter prioridade" })
			setStatus("💜 Pista cheia! Quem SEGUE tem prioridade • 🌹 rosa = lugar garantido")
		end
		return nil
	end

	local desc
	if job.robloxName then
		local userId = userIdCache[job.robloxName:lower()]
		if not userId then
			local ok, res = pcall(Players.GetUserIdFromNameAsync, Players, job.robloxName)
			if not ok then
				feedback({ ok = false, tiktokId = job.tiktokId, tiktokNick = job.tiktokNick, robloxName = job.robloxName, reason = "nick não encontrado no Roblox" })
				setStatus(("❌ %s não existe no Roblox"):format(job.robloxName))
				return nil
			end
			userId = res
			userIdCache[job.robloxName:lower()] = userId
		end
		local ok, res = pcall(Players.GetHumanoidDescriptionFromUserId, Players, userId)
		if not ok then
			feedback({ ok = false, tiktokId = job.tiktokId, tiktokNick = job.tiktokNick, robloxName = job.robloxName, reason = "erro ao carregar avatar" })
			return nil
		end
		desc = res
	else
		desc = Instance.new("HumanoidDescription") -- avatar padrão pra quem não mandou nick
	end

	local ok, model = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not model then
		warn("[PistaDeDanca] Falha ao criar avatar:", model)
		return nil
	end

	if dancerCount >= CONFIG.MAX_DANCERS then
		local out = not job.soft and findEvictable(job)
		if not out then
			model:Destroy()
			return nil
		end
		removeDancer(out.id)
	end
	local slot = freeSlot()
	if not slot then
		model:Destroy()
		return nil
	end
	usedSlots[slot] = true

	local displayName = job.robloxName or filtered(job.tiktokNick) or "Convidado"
	model.Name = displayName
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local hrp = model:FindFirstChild("HumanoidRootPart")
	local head = model:FindFirstChild("Head")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hrp.Anchored = true
	model.Parent = dancersFolder

	model:ScaleTo(CONFIG.DANCER_SCALE)
	local jitter = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5)
	local home = SLOTS[slot] + jitter
	local yaw = math.pi + (math.random() - 0.5) * 0.5 -- de frente pra câmera
	placeOnGround(model, home, FLOOR_TOP, yaw)

	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)

	local nameGui = billboard(head, 2.6, 6, 1.4)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.fromScale(1, 1)
	nameLabel.BackgroundTransparency = 0.3
	nameLabel.Font = Enum.Font.FredokaOne
	nameLabel.TextScaled = true
	nameLabel.Parent = nameGui
	Instance.new("UICorner", nameLabel).CornerRadius = UDim.new(0.5, 0)

	local d = {
		id = job.tiktokId,
		robloxName = job.robloxName,
		displayName = displayName,
		model = model,
		animator = animator,
		head = head,
		nameLabel = nameLabel,
		slot = slot,
		home = home,
		yaw = yaw,
		lastActive = os.clock(),
		vip = job.vip == true,
		follower = job.follower == true,
		onPodium = nil, -- 1/2/3 quando estiver em cima de um pódio
	}
	dancers[job.tiktokId] = d
	dancerCount += 1
	refreshCount()
	styleName(d)
	playDance(d, FREE_DANCES[job.dance or 0] or FREE_DANCES[math.random(#FREE_DANCES)]) -- dança pedida ou uma grátis aleatória
	if job.robloxName then
		feedback({ ok = true, tiktokId = job.tiktokId, robloxName = job.robloxName })
		setStatus(("🕺 %s entrou na pista!"):format(displayName))
	end
	if not job.vip and not job.replay and not job.soft then
		requestFocus(d, false) -- quem entrou por presente ganha o foco do presente
	end
	return d
end

-- Fila: criar avatar faz chamadas ao Roblox, então um de cada vez
local joinQueue = {}
local function enqueueJoin(job)
	table.insert(joinQueue, job)
end
task.spawn(function()
	while true do
		local job = table.remove(joinQueue, 1)
		if job then
			local d = createDancer(job)
			if d and job.after then
				job.after(d)
			end
			task.wait(0.15)
		else
			task.wait(0.1)
		end
	end
end)

----------------------------------------------------------------------------------
-- PÓDIO DO TOP 3: troca quem está em cima quando o ranking muda
----------------------------------------------------------------------------------
local function tweenAlpha(pd, target, seconds, style)
	local tw = TweenService:Create(pd.alpha, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = target })
	tw:Play()
	tw.Completed:Wait()
end

local function inParallel(fns)
	local pending = #fns
	for _, fn in ipairs(fns) do
		task.spawn(function()
			fn()
			pending -= 1
		end)
	end
	while pending > 0 do
		task.wait()
	end
end

----------------------------------------------------------------------------------
-- COROA 3D: só o TOP 1 atual usa
----------------------------------------------------------------------------------
local CROWN_GOLD = Color3.fromRGB(255, 196, 40)

local function crownPart(props, head, parent)
	local p = Instance.new("Part")
	p.Anchored = false
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent
	local w = Instance.new("WeldConstraint") -- presa na cabeça: acompanha a dança
	w.Part0 = head
	w.Part1 = p
	w.Parent = p
	return p
end

local function buildCrown(d)
	local head = d.head
	local s = head.Size.X -- largura da cabeça (a coroa acompanha o tamanho do avatar)
	-- topo = o mais alto entre a cabeça e chapéu/cabelo, pra coroa não sumir dentro do chapéu
	local top = head.Position.Y + head.Size.Y / 2
	for _, acc in ipairs(d.model:GetChildren()) do
		local h = acc:IsA("Accessory") and acc:FindFirstChild("Handle")
		local att = h and h:FindFirstChildWhichIsA("Attachment")
		if att and (att.Name == "HatAttachment" or att.Name == "HairAttachment") then
			top = math.max(top, h.Position.Y + h.Size.Y / 2)
		end
	end
	top = math.min(top, head.Position.Y + head.Size.Y * 2) -- chapéu gigante: não deixa a coroa voar longe
	local rot = head.CFrame - head.CFrame.Position
	local base = CFrame.new(head.Position.X, top + s * 0.08, head.Position.Z) * rot

	local crown = Instance.new("Model")
	crown.Name = "Coroa"
	crown.Parent = d.model
	-- aro
	crownPart({
		Name = "Aro",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(s * 0.28, s * 1.05, s * 1.05),
		CFrame = base * CFrame.Angles(0, 0, math.rad(90)),
		Color = CROWN_GOLD,
		Material = Enum.Material.Metal,
		Reflectance = 0.25,
	}, head, crown)
	-- pontas com pedras
	local jewels = { Color3.fromRGB(255, 40, 80), Color3.fromRGB(40, 140, 255), Color3.fromRGB(60, 230, 120) }
	for i = 1, 5 do
		local a = (i / 5) * math.pi * 2
		local offset = Vector3.new(math.cos(a) * s * 0.45, s * 0.3, math.sin(a) * s * 0.45)
		crownPart({
			Name = "Ponta",
			Size = Vector3.new(s * 0.2, s * 0.2, s * 0.2),
			CFrame = base * CFrame.new(offset) * CFrame.Angles(math.rad(45), a, math.rad(45)),
			Color = CROWN_GOLD,
			Material = Enum.Material.Metal,
			Reflectance = 0.25,
		}, head, crown)
		crownPart({
			Name = "Pedra",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(s * 0.13, s * 0.13, s * 0.13),
			CFrame = base * CFrame.new(offset + Vector3.new(0, s * 0.17, 0)),
			Color = jewels[(i % #jewels) + 1],
			Material = Enum.Material.Neon,
		}, head, crown)
	end
	return crown
end

local function removeCrown(d)
	if d.crown then
		d.crown:Destroy()
	end
	d.crown = nil
end

-- tira quem estava em cima; volta pro lugar dele na pista se saiu do top 3
local function dismount(pd)
	local d = pd.occupant and dancers[pd.occupant]
	pd.rider = nil
	pd.occupant = nil
	if d and d.onPodium == pd.rank then
		d.onPodium = nil
		removeCrown(d) -- a coroa é do 1º lugar, não da pessoa
		if not rankOf[d.id] then
			d.model:ScaleTo(CONFIG.DANCER_SCALE)
			placeOnGround(d.model, d.home, FLOOR_TOP, d.yaw)
			styleName(d)
		end
	end
end

local function mount(pd, d)
	d.onPodium = pd.rank
	d.model:ScaleTo(pd.scale)
	local topY = pd.topY(pd.alpha.Value)
	placeOnGround(d.model, pd.pos, topY, math.pi)
	pd.rider = { model = d.model, feetOffset = d.model:GetPivot().Position.Y - topY }
	pd.occupant = d.id
	styleName(d)
end

local function refreshRankLabel(top)
	local parts = {}
	for r = 1, 3 do
		local e = top[r]
		if e then
			local d = dancers[e.tiktokId]
			table.insert(parts, ("%s %s %d"):format(RANK_ICON[r], d and d.displayName or "...", e.total))
		end
	end
	rankLabel.Text = #parts > 0 and ("🏆 PÓDIO: " .. table.concat(parts, "  •  ")) or "🏆 Top 3 presenteadores sobem no PÓDIO!"
end

local function applyTop(top)
	local newIds = {}
	for r = 1, 3 do
		newIds[r] = top[r] and top[r].tiktokId or nil
	end
	local oldFirst = podiums[1].occupant
	table.clear(rankOf)
	for r = 1, 3 do
		if newIds[r] then
			rankOf[newIds[r]] = r
		end
	end
	refreshRankLabel(top)

	local changed = {}
	for r = 1, 3 do
		if podiums[r].occupant ~= newIds[r] then
			table.insert(changed, r)
		end
	end
	if #changed == 0 then
		return
	end

	-- 1) desce os pódios que vão trocar de dono (quem está em cima desce junto)
	local lower = {}
	for _, r in ipairs(changed) do
		local pd = podiums[r]
		if pd.alpha.Value > 0 then
			table.insert(lower, function()
				tweenAlpha(pd, 0, 1.2, Enum.EasingStyle.Quad)
			end)
		end
	end
	inParallel(lower)
	for _, r in ipairs(changed) do
		dismount(podiums[r])
	end

	-- 2) coloca os novos (quem mandou presente sem nick pode ainda estar sendo criado)
	for _, r in ipairs(changed) do
		local id = newIds[r]
		if id then
			local waited = 0
			while not dancers[id] and waited < 6 do
				waited += task.wait(0.2)
			end
			local d = dancers[id]
			if d and rankOf[id] == r then
				mount(podiums[r], d)
			end
		end
	end
	refreshRankLabel(top) -- agora com os nomes de quem acabou de entrar

	-- 3) novo TOP 1: câmera, fogo e brilho
	local first = podiums[1].occupant
	local isNewFirst = first and first ~= oldFirst
	if isNewFirst then
		local d = dancers[first]
		for i = #focusQueue, 1, -1 do
			if focusQueue[i].id == first then
				table.remove(focusQueue, i)
			end
		end
		showingFirst = true
		setFocus(d, "podium", "🥇 NOVO TOP 1! 🥇", PODIUM.focusSeconds)
		setStatus(("🥇 %s é o NOVO TOP 1!"):format(d.displayName))
		podiumLight.Brightness = 5 * CONFIG.PODIUM_FX
		sparkle.Enabled = CONFIG.PODIUM_FX > 0
		for _, f in ipairs(flames) do
			f.Enabled = CONFIG.PODIUM_FIRE
		end
		task.delay(2.5, function()
			for _, f in ipairs(flames) do
				f.Enabled = false
			end
		end)
		task.delay(12, function()
			sparkle.Enabled = false
		end)
	end
	if not podiums[1].occupant then
		podiumLight.Brightness = 0
	end

	-- 4) sobe os pódios ocupados
	local raise = {}
	for _, r in ipairs(changed) do
		local pd = podiums[r]
		if pd.occupant then
			table.insert(raise, function()
				if r == 1 and isNewFirst then
					tweenAlpha(pd, 1, 4, Enum.EasingStyle.Back)
				else
					tweenAlpha(pd, 1, 2, Enum.EasingStyle.Back)
				end
			end)
		end
	end
	inParallel(raise)
	showingFirst = false
end

-- Só o ranking mais recente importa: se mudar várias vezes enquanto anima, aplica o último
local pendingTop = nil
task.spawn(function()
	while true do
		if pendingTop then
			local top = pendingTop
			pendingTop = nil
			local ok, err = pcall(applyTop, top)
			if not ok then
				warn("[PistaDeDanca] Erro ao atualizar o pódio:", err)
				showingFirst = false
			end
		end
		task.wait(0.1)
	end
end)

-- Fila de foco: vai de pessoa em pessoa e, quando acaba, a câmera volta pra pista toda
task.spawn(function()
	while true do
		task.wait(0.1)
		if os.clock() >= focusUntil and not showingFirst then
			local nextF = table.remove(focusQueue, 1)
			if nextF then
				local d = dancers[nextF.id]
				if d and d.model.Parent then
					setFocus(d, "join", nextF.label, CONFIG.JOIN_FOCUS_SECONDS)
				end
			end
		end
	end
end)

----------------------------------------------------------------------------------
-- PRESENTES E CORAÇÕES
----------------------------------------------------------------------------------
local function hearts(d, count)
	for i = 1, math.min(count, 6) do
		task.delay(i * 0.15, function()
			if not d.head or not d.head.Parent then
				return
			end
			local b = billboard(d.head, 2, 1, 1)
			local l = Instance.new("TextLabel")
			l.Size = UDim2.fromScale(1, 1)
			l.BackgroundTransparency = 1
			l.TextScaled = true
			l.Text = ({ "❤️", "💖", "💜", "💙" })[math.random(4)]
			l.Parent = b
			local dx = math.random() * 3 - 1.5
			TweenService:Create(b, TweenInfo.new(1.6), { StudsOffset = Vector3.new(dx, 8, 0) }):Play()
			TweenService:Create(l, TweenInfo.new(1.6), { TextTransparency = 1 }):Play()
			task.delay(1.7, function()
				b:Destroy()
			end)
		end)
	end
end

-- 50 curtidas: o boneco pega fogo por LIKE_FIRE_SECONDS (curtir mais renova)
local function setFire(d)
	d.fireUntil = os.clock() + CONFIG.LIKE_FIRE_SECONDS
	if not (d.fire and d.fire.Parent) then
		local hrp = d.model:FindFirstChild("HumanoidRootPart")
		if not hrp then
			return
		end
		local f = Instance.new("Fire")
		f.Size = 6
		f.Heat = 8
		f.Color = Color3.fromRGB(255, 120, 30)
		f.SecondaryColor = Color3.fromRGB(255, 220, 90)
		f.Parent = hrp
		d.fire = f
	end
	styleName(d)
end
task.spawn(function()
	while true do
		task.wait(1)
		for _, d in pairs(dancers) do
			if d.fire and os.clock() > (d.fireUntil or 0) then
				d.fire:Destroy()
				d.fire = nil
				styleName(d)
			end
		end
	end
end)

local partyToken = 0
local function startParty(ev)
	partyToken += 1
	local token = partyToken
	local seconds = math.clamp(tonumber(ev.seconds) or 15, 3, 60)
	local dance = FREE_DANCES[PARTY.dance] or FREE_DANCES[1]
	setStatus(ev.text or "🎉 META BATIDA!")
	confetti.Enabled = true
	if dance then
		for _, d in pairs(dancers) do
			task.spawn(playDance, d, dance, true)
		end
	end
	task.delay(seconds, function()
		if token ~= partyToken then
			return -- outra festa começou no meio: ela que termina
		end
		confetti.Enabled = false
		for _, d in pairs(dancers) do
			if d.currentDance then
				task.spawn(playDance, d, d.currentDance, true)
			end
		end
	end)
end

local function applyGift(d, ev)
	d.lastActive = os.clock()
	d.vip = true -- presente = lugar garantido
	local before = coinsById[d.id] or 0
	coinsById[d.id] = before + (ev.diamonds or 1) * (ev.count or 1)
	local becameVip = CONFIG.VIP_MIN_COINS > 0 and before < CONFIG.VIP_MIN_COINS and coinsById[d.id] >= CONFIG.VIP_MIN_COINS
	local dance = danceForGift(ev)
	if dance then
		playDance(d, dance)
	end
	styleName(d)
	if becameVip then
		setStatus(("💎 %s agora é VIP!"):format(d.displayName))
	else
		setStatus(dance and ("🎁 %s: %s!"):format(d.displayName, dance.name) or ("🎁 %s mandou presente!"):format(d.displayName))
	end
	requestFocus(d, true)
end

-- Quem ficou parado sai (top 3 nunca sai) + coroa sempre no TOP 1
task.spawn(function()
	while true do
		task.wait(1)
		local now = os.clock()
		local first = podiums[1].occupant and dancers[podiums[1].occupant]
		if CONFIG.TOP1_CROWN and first and first.onPodium == 1 and not (first.crown and first.crown.Parent) then
			first.crown = buildCrown(first)
		end
		for id, d in pairs(dancers) do
			local limit = (d.vip and CONFIG.GIFTER_IDLE_MINUTES or d.follower and CONFIG.FOLLOWER_IDLE_MINUTES or CONFIG.FREE_IDLE_MINUTES) * 60
			if not isProtected(id) and not d.onPodium and now - d.lastActive > limit then
				removeDancer(id)
			end
		end
	end
end)

----------------------------------------------------------------------------------
-- EVENTOS DO PROGRAMA
----------------------------------------------------------------------------------
local function handleEvent(ev, replay)
	local d = dancers[ev.tiktokId]
	if ev.type == "join" then
		enqueueJoin({ tiktokId = ev.tiktokId, tiktokNick = ev.tiktokNick, robloxName = ev.robloxName, follower = ev.follower, replay = replay })
	elseif ev.type == "top" then
		pendingTop = ev.top or {} -- ranking vale até no replay (é o estado atual)
	elseif ev.type == "music" then
		if ev.title then
			local title = ev.title
			if utf8.len(title) and utf8.len(title) > 26 then
				title = title:sub(1, utf8.offset(title, 26) - 1) .. "…"
			end
			local num = ev.num and (tostring(ev.num) .. " · ") or ""
			local by = ev.requestedBy and " (pedido)" or ""
			musicLabel.Text = ("🎵 %s%s%s  •  !pular %d/%d  •  !musicas"):format(num, title, by, ev.votes or 0, ev.skipVotes or 5)
		else
			musicLabel.Text = ""
		end
	elseif ev.type == "clear" then
		table.clear(coinsById)
		table.clear(joinQueue)
		table.clear(focusQueue)
		for id in pairs(dancers) do
			removeDancer(id)
		end
		pendingTop = {}
	elseif replay then
		return -- ao reconectar, só recria quem estava na pista (não repete presentes antigos)
	elseif ev.type == "chat" then
		-- comentou: entra na pista (ou continua nela) e, se mandou número, troca a dança
		if d then
			d.lastActive = os.clock()
			if ev.follower and not d.follower then
				d.follower = true
				styleName(d)
			end
			local dance = ev.dance and FREE_DANCES[ev.dance]
			if dance then
				task.spawn(playDance, d, dance)
			end
		else
			enqueueJoin({ tiktokId = ev.tiktokId, tiktokNick = ev.tiktokNick, robloxName = ev.robloxName, follower = ev.follower, dance = ev.dance })
		end
	elseif ev.type == "follower" then
		if d and not d.follower then
			d.follower = true
			styleName(d)
		end
	elseif ev.type == "energy" then
		local function apply(target)
			target.lastActive = os.clock()
			setFire(target)
			if ev.kind == "star" then
				setStatus(("❤️ %s mandou %d curtidas!"):format(target.displayName, ev.likes or 0))
				requestFocus(target, true, ("❤️ %d curtidas!"):format(ev.likes or 0))
			else
				setStatus(("🔥 %s tá pegando fogo! (%d curtidas)"):format(target.displayName, ev.likes or 0))
			end
		end
		if d then
			apply(d)
		else
			enqueueJoin({ tiktokId = ev.tiktokId, tiktokNick = ev.tiktokNick, robloxName = ev.robloxName, follower = ev.follower, after = apply })
		end
	elseif ev.type == "likeking" then
		local old = kingId and dancers[kingId]
		kingId = ev.tiktokId
		if old then
			styleName(old)
		end
		if kingId then
			local function crown(target)
				styleName(target)
				setStatus(("❤️ %s é o REI DA CURTIDA!"):format(target.displayName))
				requestFocus(target, true, "❤️ novo REI DA CURTIDA!")
			end
			if d then
				crown(d)
			else
				enqueueJoin({ tiktokId = ev.tiktokId, tiktokNick = ev.tiktokNick, robloxName = ev.robloxName, follower = ev.follower, after = crown })
			end
		end
	elseif ev.type == "dance" and d then
		-- chat digitou 1, 2, 3...: troca pra essa dança grátis
		d.lastActive = os.clock()
		local dance = FREE_DANCES[ev.index]
		if dance then
			task.spawn(playDance, d, dance)
		end
	elseif ev.type == "active" and d then
		d.lastActive = os.clock()
	elseif ev.type == "gift" then
		if d then
			task.spawn(applyGift, d, ev)
		else
			enqueueJoin({
				tiktokId = ev.tiktokId,
				tiktokNick = ev.tiktokNick,
				robloxName = ev.robloxName,
				follower = ev.follower,
				vip = true,
				after = function(newD)
					applyGift(newD, ev)
				end,
			})
		end
	elseif ev.type == "like" then
		if d then
			d.lastActive = os.clock()
			hearts(d, ev.count or 1)
		else
			-- curtiu sem estar na pista: entra se sobrar vaga (não tira ninguém)
			enqueueJoin({ tiktokId = ev.tiktokId, tiktokNick = ev.tiktokNick, robloxName = ev.robloxName, follower = ev.follower, soft = true })
		end
	elseif ev.type == "party" then
		startParty(ev)
	end
end

-- O jogador (você) fica escondido atrás da câmera
local function hideCharacter(char)
	local hrp = char:WaitForChild("HumanoidRootPart", 10)
	if hrp then
		task.wait(0.2)
		char:PivotTo(CFrame.new(0, 10, 120))
		hrp.Anchored = true
	end
end
local function onPlayer(player)
	player.CharacterAdded:Connect(hideCharacter)
	if player.Character then
		task.spawn(hideCharacter, player.Character)
	end
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	onPlayer(p)
end

if not HttpService.HttpEnabled then
	warn("[PistaDeDanca] HTTP desativado! Game Settings > Security > Allow HTTP Requests (o jogo precisa estar publicado).")
	setStatus("⚠ Ative 'Allow HTTP Requests' nas configurações do jogo")
end

local lastSeq = 0
local boot = nil
local failures = 0
while true do
	local url = ("%s/roblox/events?since=%d&dancers=%d&key=%s"):format(CONFIG.SERVER_URL, lastSeq, dancerCount, HttpService:UrlEncode(CONFIG.KEY))
	local ok, res = pcall(HttpService.GetAsync, HttpService, url, true)
	if ok then
		local okJson, data = pcall(HttpService.JSONDecode, HttpService, res)
		if okJson and type(data) == "table" then
			if failures > 0 or boot == nil then
				setStatus(data.inactive and "Selecione 'Pista 3D (Roblox)' no painel" or "Comente pra entrar na pista!")
			end
			failures = 0
			if boot ~= nil and data.boot ~= boot then
				-- programa reiniciou: busca tudo de novo desde o começo
				log("Programa reiniciou, sincronizando de novo")
				boot = nil
				lastSeq = 0
				continue
			end
			local replay = boot == nil -- primeira busca: só recria quem já estava na pista
			boot = data.boot
			for _, ev in ipairs(data.events or {}) do
				local okEv, err = pcall(handleEvent, ev, replay)
				if not okEv then
					warn("[PistaDeDanca] Erro no evento", ev.type, err)
				end
			end
			lastSeq = data.last or lastSeq
		end
	else
		failures += 1
		if failures == 1 or failures % 30 == 0 then
			warn("[PistaDeDanca] Não consegui falar com o programa em", CONFIG.SERVER_URL, "-", res)
			if tostring(res):find("403") then
				setStatus("⚠ KEY errada: copie a chave do painel")
			else
				setStatus("⚠ Programa não encontrado: ele está aberto? SERVER_URL certo? (" .. tostring(res):sub(1, 60) .. ")")
			end
		end
	end
	task.wait(CONFIG.POLL_SECONDS)
end
