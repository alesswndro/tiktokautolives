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
	KEY = "COLE_A_CHAVE_DO_PAINEL_AQUI",
	POLL_SECONDS = 1,
	MAX_DANCERS = 12, -- vagas na pista
	FREE_IDLE_MINUTES = 2, -- quem entrou só comentando sai depois desse tempo parado
	GIFTER_IDLE_MINUTES = 10, -- quem mandou presente fica bem mais
	DANCER_SCALE = 1.6, -- tamanho dos avatares na pista (1 = normal)
	JOIN_FOCUS = true, -- câmera vai rapidinho em quem entra (false = desliga)
	JOIN_FOCUS_SECONDS = 2.5, -- quanto tempo em cada pessoa
	JOIN_FOCUS_MAX_QUEUE = 3, -- entrou muita gente junto: só os primeiros ganham foco
	GIFT_FOCUS_COOLDOWN = 20, -- quem manda presente ganha foco no máximo 1x a cada X segundos
	BRIGHTNESS = 1, -- claridade geral da cena (0.5 = mais escuro, 1.5 = mais claro)
}

-- Dança de quem entra comentando. Pode ser:
--   { name = "Nome", emoteId = NUMERO },                   -- emote do Marketplace (número da URL do catálogo)
--   { name = "Nome", animationId = "rbxassetid://NUMERO" }, -- animação (esta é a padrão do Roblox)
local FREE_DANCE = { name = "Dança padrão", animationId = "rbxassetid://507771019" }

-- Cada presente faz uma dança. Em "gifts" coloque o nome do presente (em inglês e/ou português,
-- tanto faz maiúscula) ou o ID dele (número). O painel mostra o ID de cada presente que chega.
-- Presente que não está na lista: dá lugar garantido e usa a dança da primeira linha.
local GIFT_DANCES = {
	{ icon = "🌹", title = "Rosa", gifts = { "Rose", "Rosa" }, dance = { name = "Passinho do Jamal", emoteId = 72000852005319 } },
	{ icon = "🍩", title = "Donut", gifts = { "Donut", "Rosquinha" }, dance = { name = "Dança 2", animationId = "rbxassetid://507776043" } },
}

-- PÓDIO: o maior prêmio. Sobe do chão com a pessoa dançando em cima, a câmera vai até ela
-- enquanto sobe e depois volta pra pista. Se mais gente mandar, entra na fila.
local PODIUM = {
	gifts = {}, -- nome(s) ou ID do presente do pódio, ex.: { "Galaxy", 1234 }
	minDiamonds = 99, -- E/OU qualquer presente a partir desse valor (0 = desliga essa regra)
	label = "🏆 Presente de 99+ moedas", -- como aparece na placa
	seconds = 60, -- quanto tempo a pessoa fica lá em cima
	focusSeconds = 5, -- quanto tempo a câmera fica nela enquanto sobe
	scale = 2, -- tamanho do avatar no pódio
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
local PODIUM_POS = Vector3.new(0, 0, -48) -- no fundo, atrás da última fileira
local PALETTE = {
	Color3.fromRGB(255, 47, 208),
	Color3.fromRGB(47, 107, 255),
	Color3.fromRGB(47, 232, 255),
	Color3.fromRGB(138, 47, 255),
	Color3.fromRGB(255, 210, 63),
}
local GOLD = Color3.fromRGB(255, 210, 63)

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

-- Iluminação de balada
local B = CONFIG.BRIGHTNESS
Lighting.ClockTime = 0
Lighting.Brightness = 1.5 * B
Lighting.Ambient = Color3.fromRGB(math.min(255, 120 * B), math.min(255, 100 * B), math.min(255, 160 * B))
Lighting.OutdoorAmbient = Color3.fromRGB(math.min(255, 100 * B), math.min(255, 90 * B), math.min(255, 140 * B))
Lighting.ExposureCompensation = 0
Lighting.FogEnd = 100000
for _, e in ipairs(Lighting:GetChildren()) do
	if e.Name == "PistaFX" then
		e:Destroy()
	end
end
local bloom = Instance.new("BloomEffect")
bloom.Name = "PistaFX"
bloom.Intensity = 0.25 -- brilho suave; valores altos estouram a imagem com o neon
bloom.Size = 16
bloom.Threshold = 2.2
bloom.Parent = Lighting
local cc = Instance.new("ColorCorrectionEffect")
cc.Name = "PistaFX"
cc.Saturation = 0.25
cc.Contrast = 0.1
cc.Parent = Lighting

-- Base escura + azulejos neon
part({
	Name = "Base",
	Size = Vector3.new(COLS * TILE + 4, 1, ROWS * TILE + 30),
	Position = Vector3.new(0, FLOOR_TOP - 0.7, FLOOR_MIN_Z + ROWS * TILE / 2 - 10),
	Color = Color3.fromRGB(10, 8, 20),
	Material = Enum.Material.SmoothPlastic,
})
local TILE_PALETTE = {}
for i, c in ipairs(PALETTE) do
	TILE_PALETTE[i] = c:Lerp(Color3.new(0, 0, 0), 0.4)
end
local tiles = {}
for c = 0, COLS - 1 do
	for r = 0, ROWS - 1 do
		local t = part({
			Name = "Azulejo",
			Size = Vector3.new(TILE - 0.3, 0.4, TILE - 0.3),
			Position = Vector3.new(-COLS * TILE / 2 + TILE / 2 + c * TILE, FLOOR_TOP - 0.2, FLOOR_MIN_Z + TILE / 2 + r * TILE),
			Material = Enum.Material.Neon,
			Color = TILE_PALETTE[math.random(#TILE_PALETTE)],
			Transparency = 0.2,
		})
		table.insert(tiles, t)
	end
end

-- Paredes laterais e do fundo com faixas neon
local wallColor = Color3.fromRGB(18, 12, 38)
for _, side in ipairs({ -1, 1 }) do
	part({ Name = "Parede", Size = Vector3.new(2, 50, 90), Position = Vector3.new(side * (COLS * TILE / 2 + 3), 25, -25), Color = wallColor })
	for i = 0, 5 do
		part({
			Name = "Faixa",
			Size = Vector3.new(0.4, 40, 1),
			Position = Vector3.new(side * (COLS * TILE / 2 + 1.8), 22, -60 + i * 14),
			Material = Enum.Material.Neon,
			Color = PALETTE[(i % #PALETTE) + 1],
		})
	end
end
part({ Name = "Fundo", Size = Vector3.new(COLS * TILE + 8, 50, 2), Position = Vector3.new(0, 25, -60), Color = wallColor })

-- Luz branca de frente (ilumina o rosto dos avatares) + luzes em cima da pista
local front = part({ Name = "LuzFrente", Size = Vector3.new(1, 1, 1), Position = Vector3.new(0, 24, 12), Transparency = 1, CanCollide = false })
front.CFrame = CFrame.lookAt(front.Position, Vector3.new(0, 0, -24)) * CFrame.Angles(math.rad(90), 0, 0)
local frontLight = Instance.new("SpotLight")
frontLight.Face = Enum.NormalId.Bottom
frontLight.Brightness = 1.8 * B
frontLight.Range = 60
frontLight.Angle = 90
frontLight.Color = Color3.fromRGB(255, 245, 235)
frontLight.Shadows = false
frontLight.Parent = front
for _, z in ipairs({ -38, -24, -10 }) do
	local p = part({ Name = "LuzTeto", Size = Vector3.new(1, 1, 1), Position = Vector3.new(0, 16, z), Transparency = 1, CanCollide = false })
	local pl = Instance.new("PointLight")
	pl.Brightness = 1.2 * B
	pl.Range = 30
	pl.Color = Color3.fromRGB(235, 225, 255)
	pl.Parent = p
end

-- Globos espelhados
local balls = {}
for _, x in ipairs({ -11, 11 }) do
	local ball = part({
		Name = "Globo",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(5, 5, 5),
		Position = Vector3.new(x, 33, -40),
		Material = Enum.Material.Foil,
		Color = Color3.fromRGB(220, 220, 230),
		Reflectance = 0.5,
		CanCollide = false,
	})
	local pl = Instance.new("PointLight")
	pl.Brightness = 2
	pl.Range = 25
	pl.Color = Color3.fromRGB(200, 160, 255)
	pl.Parent = ball
	table.insert(balls, ball)
end

-- Holofotes que varrem a pista
local spots = {}
for i, x in ipairs({ -12, -4, 4, 12 }) do
	local s = part({ Name = "Holofote", Size = Vector3.new(1, 1, 1), Position = Vector3.new(x, 40, -20), Transparency = 1, CanCollide = false })
	local sl = Instance.new("SpotLight")
	sl.Face = Enum.NormalId.Bottom
	sl.Brightness = 2.5
	sl.Range = 70
	sl.Angle = 30
	sl.Color = PALETTE[i]
	sl.Parent = s
	table.insert(spots, { part = s, base = s.Position, phase = i * 1.7 })
end

----------------------------------------------------------------------------------
-- PÓDIO (bolo de 3 andares com lâmpadas, escondido embaixo do chão até alguém ganhar)
----------------------------------------------------------------------------------
local PODIUM_TIERS = { { d = 12, h = 2.4, bulbs = 22 }, { d = 8.5, h = 2.3, bulbs = 16 }, { d = 5.5, h = 2.3, bulbs = 10 } }
local PODIUM_HEIGHT = 0
for _, t in ipairs(PODIUM_TIERS) do
	PODIUM_HEIGHT += t.h
end
local PODIUM_DOWN_Y = FLOOR_TOP - PODIUM_HEIGHT - 0.6 -- base quando escondido
local PODIUM_UP_Y = FLOOR_TOP - 0.3 -- base quando levantado

local podiumModel = Instance.new("Model")
podiumModel.Name = "Podio"
podiumModel.Parent = root
local podiumBulbs = {}
do
	local core = part({ Name = "Centro", Size = Vector3.new(1, 1, 1), Transparency = 1, CanCollide = false, Parent = podiumModel })
	core.CFrame = CFrame.new(PODIUM_POS.X, PODIUM_DOWN_Y, PODIUM_POS.Z)
	podiumModel.PrimaryPart = core
	local y = PODIUM_DOWN_Y
	for i, t in ipairs(PODIUM_TIERS) do
		local cy = y + t.h / 2
		part({
			Name = "Andar" .. i,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(t.h, t.d, t.d),
			CFrame = CFrame.new(PODIUM_POS.X, cy, PODIUM_POS.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(22, 18, 32),
			Material = Enum.Material.SmoothPlastic,
			Parent = podiumModel,
		})
		-- anel neon no topo de cada andar
		part({
			Name = "Anel" .. i,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.15, t.d + 0.3, t.d + 0.3),
			CFrame = CFrame.new(PODIUM_POS.X, y + t.h, PODIUM_POS.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(160, 60, 255),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = podiumModel,
		})
		-- lâmpadas em volta (estilo letreiro de teatro)
		for b = 1, t.bulbs do
			local a = (b / t.bulbs) * math.pi * 2
			local bulb = part({
				Name = "Lampada",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(0.5, 0.5, 0.5),
				Position = Vector3.new(PODIUM_POS.X + math.cos(a) * t.d / 2, cy, PODIUM_POS.Z + math.sin(a) * t.d / 2),
				Color = GOLD,
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = podiumModel,
			})
			table.insert(podiumBulbs, bulb)
		end
		y += t.h
	end
end

local function setPodiumHeight(alpha)
	local y = PODIUM_DOWN_Y + (PODIUM_UP_Y - PODIUM_DOWN_Y) * alpha
	podiumModel:PivotTo(CFrame.new(PODIUM_POS.X, y, PODIUM_POS.Z))
end

-- Efeitos do pódio: holofote dourado, jatos de fogo e chuva de brilho
local podiumLightPart = part({ Name = "HolofotePodio", Size = Vector3.new(1, 1, 1), Position = PODIUM_POS + Vector3.new(0, 34, 10), Transparency = 1, CanCollide = false })
podiumLightPart.CFrame = CFrame.lookAt(podiumLightPart.Position, PODIUM_POS + Vector3.new(0, 8, 0)) * CFrame.Angles(math.rad(90), 0, 0)
local podiumLight = Instance.new("SpotLight")
podiumLight.Face = Enum.NormalId.Bottom
podiumLight.Brightness = 0
podiumLight.Range = 50
podiumLight.Angle = 30
podiumLight.Color = Color3.fromRGB(255, 235, 180)
podiumLight.Parent = podiumLightPart

local flames = {}
for _, x in ipairs({ -9, 9 }) do
	local f = part({ Name = "JatoFogo", Size = Vector3.new(1, 1, 1), Position = PODIUM_POS + Vector3.new(x, FLOOR_TOP + 0.5, 0), Transparency = 1, CanCollide = false })
	local fire = Instance.new("Fire")
	fire.Size = 12
	fire.Heat = 25
	fire.Color = Color3.fromRGB(255, 140, 40)
	fire.SecondaryColor = Color3.fromRGB(255, 230, 120)
	fire.Enabled = false
	fire.Parent = f
	table.insert(flames, fire)
end

local sparklePart = part({ Name = "ChuvaBrilho", Size = Vector3.new(24, 1, 16), Position = PODIUM_POS + Vector3.new(0, 34, 8), Transparency = 1, CanCollide = false })
local sparkle = Instance.new("ParticleEmitter")
sparkle.EmissionDirection = Enum.NormalId.Bottom
sparkle.Rate = 60
sparkle.Lifetime = NumberRange.new(3, 4.5)
sparkle.Speed = NumberRange.new(6, 10)
sparkle.SpreadAngle = Vector2.new(15, 15)
sparkle.Size = NumberSequence.new(0.35)
sparkle.LightEmission = 1
sparkle.Color = ColorSequence.new(Color3.fromRGB(255, 120, 255), Color3.fromRGB(170, 120, 255))
sparkle.Enabled = false
sparkle.Parent = sparklePart

-- Quem o celular da live deve focar (o script da câmera lê isto)
local focus = ReplicatedStorage:FindFirstChild("PistaFocus") or Instance.new("ObjectValue")
focus.Name = "PistaFocus"
focus.Value = nil
focus.Parent = ReplicatedStorage

----------------------------------------------------------------------------------
-- PLACA NO FUNDO: título, regras e status
----------------------------------------------------------------------------------
local sign = part({ Name = "Placa", Size = Vector3.new(COLS * TILE, 14, 0.5), Position = Vector3.new(0, 27, -58.6), Color = Color3.fromRGB(12, 8, 28) })
local gui = Instance.new("SurfaceGui")
gui.Face = Enum.NormalId.Back -- virada pra câmera
gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
gui.CanvasSize = Vector2.new(1080, 504)
gui.LightInfluence = 0
gui.Parent = sign
local function label(text, y, h, size, color)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, -40, 0, h)
	l.Position = UDim2.new(0, 20, 0, y)
	l.Font = Enum.Font.FredokaOne
	l.TextSize = size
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
label("PISTA DE DANÇA", 0, 100, 92, GOLD)
label("Digite  !rbx SEUNICK  no chat", 95, 56, 48, Color3.fromRGB(47, 232, 255))
label("🎁 Presente = LUGAR GARANTIDO na pista!", 152, 50, 40, Color3.fromRGB(255, 95, 162))
label(table.concat(giftLine, "  •  "), 200, 46, 34)
label(PODIUM.label .. " = PÓDIO por " .. math.floor(PODIUM.seconds) .. "s", 246, 46, 34, GOLD)
local countLabel = label("0 dançando", 300, 50, 42, Color3.fromRGB(200, 160, 255))
local statusLabel = label("Conectando ao programa...", 355, 140, 38, Color3.fromRGB(200, 200, 255))

-- Animação do cenário
local t0 = os.clock()
RunService.Heartbeat:Connect(function()
	local t = os.clock() - t0
	for _, s in ipairs(spots) do
		s.part.CFrame = CFrame.new(s.base) * CFrame.Angles(math.sin(t * 0.8 + s.phase) * 0.6, 0, math.cos(t * 0.6 + s.phase) * 0.6)
	end
	for _, b in ipairs(balls) do
		b.CFrame = CFrame.new(b.Position) * CFrame.Angles(0, t * 0.8, 0)
	end
end)
task.spawn(function()
	while true do
		for _ = 1, 12 do
			tiles[math.random(#tiles)].Color = TILE_PALETTE[math.random(#TILE_PALETTE)]
		end
		task.wait(0.25)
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

local freeDance = resolveDance(FREE_DANCE)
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
	return GIFT_DANCES[1] and GIFT_DANCES[1].dance or freeDance
end

local function isPodiumGift(ev)
	if giftMatches(PODIUM.gifts, ev) then
		return true
	end
	local total = (ev.diamonds or 1) * (ev.count or 1)
	return PODIUM.minDiamonds > 0 and total >= PODIUM.minDiamonds
end

----------------------------------------------------------------------------------
-- DANÇARINOS
----------------------------------------------------------------------------------
local dancers = {} -- tiktokId -> dados
local dancerCount = 0
local userIdCache = {}
local podium = nil -- { id, untilT, busy } quem está no pódio agora
local podiumQueue = {}

local SLOTS = {}
for x = -11, 11.1, 5.5 do
	for z = -42, -18, 6 do -- fileiras da frente ficariam atrás dos comentários do TikTok
		table.insert(SLOTS, Vector3.new(x, FLOOR_TOP, z))
	end
end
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

local function freeSlot()
	local free = {}
	for i = 1, #SLOTS do
		if not usedSlots[i] then
			table.insert(free, i)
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

function playDance(d, dance)
	if d.track then
		d.track:Stop(0.3)
		d.track = nil
	end
	if dance.emoteId and not dance.animationId then
		if dance.broken or not playEmote(d, dance) then
			dance.broken = true -- não tenta de novo a cada presente
			return playDance(d, { name = dance.name, animationId = BACKUP_DANCE_ID, speed = 1.6 })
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

local function isProtected(id)
	return (podium and podium.id == id) or table.find(podiumQueue, id) ~= nil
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

-- Pista cheia: quem entrou só comentando sai primeiro (o mais parado).
-- Quem mandou presente só perde a vaga pra outro que também mandou.
local function findEvictable(forVip)
	local candidate
	for id, d in pairs(dancers) do
		if not isProtected(id) and not d.vip and (not candidate or d.lastActive < candidate.lastActive) then
			candidate = d
		end
	end
	if not candidate and forVip then
		for id, d in pairs(dancers) do
			if not isProtected(id) and (not candidate or d.lastActive < candidate.lastActive) then
				candidate = d
			end
		end
	end
	return candidate
end

local function styleName(d)
	if podium and podium.id == d.id then
		d.nameLabel.Text = "🏆 " .. d.displayName
		d.nameLabel.TextColor3 = GOLD
		d.nameLabel.BackgroundColor3 = Color3.fromRGB(60, 30, 0)
	elseif d.vip then
		d.nameLabel.Text = "🌹 " .. d.displayName
		d.nameLabel.TextColor3 = Color3.new(1, 1, 1)
		d.nameLabel.BackgroundColor3 = Color3.fromRGB(200, 40, 120)
	else
		d.nameLabel.Text = d.displayName
		d.nameLabel.TextColor3 = Color3.new(1, 1, 1)
		d.nameLabel.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	end
end

----------------------------------------------------------------------------------
-- FOCO DA CÂMERA (quem entra ganha 2-3s de destaque; pódio tem prioridade)
----------------------------------------------------------------------------------
local focusQueue = {} -- { id, kind, label }
local focusUntil = 0 -- até quando o foco atual vale (os.clock)
local lastGiftFocus = {} -- id -> os.clock

local function setFocus(d, kind, label, seconds)
	focus.Value = d.model
	focus:SetAttribute("Kind", kind)
	focus:SetAttribute("Label", label)
	focus:SetAttribute("Name", d.displayName)
	focus:SetAttribute("Start", workspace:GetServerTimeNow())
	focus:SetAttribute("Until", workspace:GetServerTimeNow() + seconds)
	focusUntil = os.clock() + seconds
end

local function requestFocus(d, isGift)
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
		table.insert(focusQueue, pos, { id = d.id, isGift = true, label = "🌹 mandou presente!" })
	elseif #focusQueue < CONFIG.JOIN_FOCUS_MAX_QUEUE then
		table.insert(focusQueue, { id = d.id, label = "entrou na pista! 🕺" })
	end
end

local function createDancer(job)
	local existing = dancers[job.tiktokId]
	if existing then
		if not job.robloxName or existing.robloxName == job.robloxName then
			existing.lastActive = os.clock()
			return existing
		end
		removeDancer(job.tiktokId) -- trocou de nick: recria com o avatar novo
	end

	-- confere a vaga antes de baixar o avatar
	if dancerCount >= CONFIG.MAX_DANCERS and not findEvictable(job.vip) then
		feedback({ ok = false, tiktokId = job.tiktokId, tiktokNick = job.tiktokNick, robloxName = job.robloxName, reason = "pista cheia: mande uma rosa pra garantir lugar" })
		setStatus("🌹 Pista cheia! Mande uma rosa pra garantir seu lugar")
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
		local out = findEvictable(job.vip)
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
	local jitter = Vector3.new(math.random() * 2 - 1, 0, math.random() * 2 - 1)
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
	}
	dancers[job.tiktokId] = d
	dancerCount += 1
	refreshCount()
	styleName(d)
	playDance(d, freeDance)
	if job.robloxName then
		feedback({ ok = true, tiktokId = job.tiktokId, robloxName = job.robloxName })
		setStatus(("🕺 %s entrou na pista!"):format(displayName))
	end
	if not job.vip and not job.replay then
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
-- PÓDIO: subir, ficar, descer
----------------------------------------------------------------------------------
local podiumAlpha = Instance.new("NumberValue") -- 0 = escondido, 1 = levantado
local podiumRider = nil -- { model, feetOffset } quem sobe junto
podiumAlpha.Changed:Connect(function(a)
	setPodiumHeight(a)
	if podiumRider and podiumRider.model.Parent then
		local topY = PODIUM_DOWN_Y + (PODIUM_UP_Y - PODIUM_DOWN_Y) * a + PODIUM_HEIGHT
		local p = podiumRider.model:GetPivot()
		podiumRider.model:PivotTo(p + Vector3.new(0, topY + podiumRider.feetOffset - p.Position.Y, 0))
	end
end)
setPodiumHeight(0)

local function tweenPodium(target, seconds, style)
	local tw = TweenService:Create(podiumAlpha, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = target })
	tw:Play()
	tw.Completed:Wait()
end

local blinking = false
task.spawn(function()
	local on = false
	while true do
		if blinking then
			on = not on
			for i, b in ipairs(podiumBulbs) do
				b.Color = ((i % 2 == 0) == on) and GOLD or Color3.fromRGB(90, 60, 10)
			end
		end
		task.wait(0.3)
	end
end)

local startNextPodium

local function startPodium(d)
	podium = { id = d.id, untilT = math.huge, busy = true }
	d.lastActive = os.clock()
	styleName(d)
	setStatus(("🏆 %s SUBIU NO PÓDIO! 🏆"):format(d.displayName))

	-- avatar maior, em cima do pódio ainda escondido (sobe junto)
	d.model:ScaleTo(PODIUM.scale)
	local topY = PODIUM_DOWN_Y + PODIUM_HEIGHT
	placeOnGround(d.model, PODIUM_POS, topY, math.pi)
	podiumRider = { model = d.model, feetOffset = d.model:GetPivot().Position.Y - topY }

	-- câmera vai até a pessoa enquanto sobe (passa na frente da fila de quem entrou)
	setFocus(d, "podium", "🏆 SUBIU NO PÓDIO! 🏆", PODIUM.focusSeconds)

	blinking = true
	podiumLight.Brightness = 6
	sparkle.Enabled = true
	for _, f in ipairs(flames) do
		f.Enabled = true
	end
	tweenPodium(1, 4, Enum.EasingStyle.Back)
	task.delay(2, function()
		for _, f in ipairs(flames) do
			f.Enabled = false
		end
	end)
	podium.untilT = os.clock() + PODIUM.seconds
	podium.busy = false
end

local function endPodium()
	local current = podium
	if not current or current.busy then
		return
	end
	current.busy = true
	local d = dancers[current.id]
	podiumRider = nil
	if d then
		d.model:ScaleTo(CONFIG.DANCER_SCALE)
		placeOnGround(d.model, d.home, FLOOR_TOP, d.yaw)
	end
	sparkle.Enabled = false
	podiumLight.Brightness = 0
	tweenPodium(0, 2.5)
	blinking = false
	for _, b in ipairs(podiumBulbs) do
		b.Color = GOLD
	end
	podium = nil
	if d then
		styleName(d)
	end
	startNextPodium()
end

function startNextPodium()
	while #podiumQueue > 0 and not podium do
		local nextD = dancers[table.remove(podiumQueue, 1)]
		if nextD then
			startPodium(nextD)
		end
	end
end

local function queuePodium(d)
	if podium and podium.id == d.id then
		podium.untilT += PODIUM.seconds -- mandou de novo: fica mais tempo
	elseif not table.find(podiumQueue, d.id) then
		table.insert(podiumQueue, d.id)
		if podium then
			setStatus(("🏆 %s está na fila do pódio (%dº)"):format(d.displayName, #podiumQueue))
		end
	end
	if not podium then
		task.spawn(startNextPodium)
	end
end

-- Fila de foco: vai de pessoa em pessoa e, quando acaba, a câmera volta pra pista toda
task.spawn(function()
	while true do
		task.wait(0.1)
		if os.clock() >= focusUntil and not (podium and podium.busy) then
			local nextF = table.remove(focusQueue, 1)
			if nextF then
				local d = dancers[nextF.id]
				if d and d.model.Parent and not (podium and podium.id == d.id) then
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

local function applyGift(d, ev)
	d.lastActive = os.clock()
	d.vip = true -- presente = lugar garantido
	local dance = danceForGift(ev)
	playDance(d, dance)
	styleName(d)
	if isPodiumGift(ev) then
		queuePodium(d)
	elseif not podium or podium.id ~= d.id then
		setStatus(("🎁 %s: %s!"):format(d.displayName, dance.name))
		requestFocus(d, true)
	end
end

-- Pódio que acabou e quem ficou parado
task.spawn(function()
	while true do
		task.wait(1)
		local now = os.clock()
		if podium and not podium.busy and podium.untilT < now then
			task.spawn(endPodium)
		end
		for id, d in pairs(dancers) do
			local limit = (d.vip and CONFIG.GIFTER_IDLE_MINUTES or CONFIG.FREE_IDLE_MINUTES) * 60
			if not isProtected(id) and now - d.lastActive > limit then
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
		enqueueJoin({ tiktokId = ev.tiktokId, tiktokNick = ev.tiktokNick, robloxName = ev.robloxName, replay = replay })
	elseif ev.type == "clear" then
		table.clear(joinQueue)
		table.clear(focusQueue)
		table.clear(podiumQueue)
		if podium then
			podium.busy = false
			podium.untilT = 0
			endPodium()
		end
		for id in pairs(dancers) do
			removeDancer(id)
		end
	elseif replay then
		return -- ao reconectar, só recria quem estava na pista (não repete presentes antigos)
	elseif ev.type == "active" and d then
		d.lastActive = os.clock()
	elseif ev.type == "gift" then
		if d then
			task.spawn(applyGift, d, ev)
		else
			enqueueJoin({
				tiktokId = ev.tiktokId,
				tiktokNick = ev.tiktokNick,
				vip = true,
				after = function(newD)
					applyGift(newD, ev)
				end,
			})
		end
	elseif ev.type == "like" and d then
		d.lastActive = os.clock()
		hearts(d, ev.count or 1)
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
	local url = ("%s/roblox/events?since=%d&key=%s"):format(CONFIG.SERVER_URL, lastSeq, HttpService:UrlEncode(CONFIG.KEY))
	local ok, res = pcall(HttpService.GetAsync, HttpService, url, true)
	if ok then
		local okJson, data = pcall(HttpService.JSONDecode, HttpService, res)
		if okJson and type(data) == "table" then
			if failures > 0 or boot == nil then
				setStatus(data.inactive and "Selecione 'Pista 3D (Roblox)' no painel" or "Digite !rbx SEUNICK no chat!")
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
				setStatus("⚠ Programa não encontrado: ele está aberto? SERVER_URL certo?")
			end
		end
	end
	task.wait(CONFIG.POLL_SECONDS)
end
