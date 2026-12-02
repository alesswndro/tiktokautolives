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
	MAX_DANCERS = 25,
	IDLE_MINUTES = 5, -- sai da pista quem fica esse tempo sem interagir
	CROWN_DIAMONDS = 10, -- presente a partir disso dá coroa
	SUPERSTAR_DIAMONDS = 100, -- presente a partir disso vira SUPERSTAR no palco
	CROWN_SECONDS = 60,
	SUPERSTAR_SECONDS = 30,
	DANCER_SCALE = 1.6, -- tamanho dos avatares na pista (1 = normal)
	SUPERSTAR_SCALE = 2.6,
	BRIGHTNESS = 1, -- claridade geral da cena (0.5 = mais escuro, 1.5 = mais claro)
}

-- Danças grátis: o chat digita o número da posição na lista (1, 2, 3... até 9).
-- Cada linha pode ser de dois jeitos:
--   { name = "Nome", emoteId = NUMERO },                   -- emote do Marketplace (número da URL do catálogo)
--   { name = "Nome", animationId = "rbxassetid://NUMERO" }, -- animação (ex.: as padrão do Roblox abaixo)
-- Pra trocar a dança 1, por exemplo, troque a primeira linha. A ordem é o número que o chat digita.
local FREE_DANCES = {
	{ name = "Dança 1", animationId = "rbxassetid://507771019" },
	{ name = "Dança 2", animationId = "rbxassetid://507776043" },
	{ name = "Dança 3", animationId = "rbxassetid://507777268" },
}

-- Danças especiais (cada presente troca pra próxima da lista).
-- COLOQUE AQUI OS EMOTES EM ALTA: abra o emote no Marketplace do Roblox e copie
-- o número da URL (roblox.com/catalog/NUMERO/nome-do-emote).
-- Ex.: { name = "Nome da trend", emoteId = 1234567890 },
-- Se a lista ficar vazia, os presentes usam as danças grátis mais rápidas + brilho.
local SPECIAL_DANCES = {
	{ name = "Passinho do Jamal", emoteId = 72000852005319 },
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
local STAGE_CENTER = Vector3.new(0, 0, -50)
local STAGE_TOP = FLOOR_TOP + 3
local PALETTE = {
	Color3.fromRGB(255, 47, 208),
	Color3.fromRGB(47, 107, 255),
	Color3.fromRGB(47, 232, 255),
	Color3.fromRGB(138, 47, 255),
	Color3.fromRGB(255, 210, 63),
}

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

-- Palco do SUPERSTAR
part({
	Name = "Palco",
	Size = Vector3.new(22, 3, 12),
	Position = STAGE_CENTER + Vector3.new(0, FLOOR_TOP + 1.5, 0),
	Color = Color3.fromRGB(30, 20, 60),
	Material = Enum.Material.SmoothPlastic,
})
part({
	Name = "BordaPalco",
	Size = Vector3.new(22.4, 0.4, 0.4),
	Position = STAGE_CENTER + Vector3.new(0, STAGE_TOP, 6),
	Material = Enum.Material.Neon,
	Color = Color3.fromRGB(255, 210, 63),
})
local starLightPart = part({
	Name = "HolofoteSuperstar",
	Size = Vector3.new(1, 1, 1),
	Position = STAGE_CENTER + Vector3.new(0, 30, 6),
	Transparency = 1,
	CanCollide = false,
})
starLightPart.CFrame = CFrame.lookAt(starLightPart.Position, STAGE_CENTER) * CFrame.Angles(math.rad(90), 0, 0)
local starLight = Instance.new("SpotLight")
starLight.Face = Enum.NormalId.Bottom
starLight.Brightness = 0
starLight.Range = 45
starLight.Angle = 35
starLight.Color = Color3.fromRGB(255, 240, 190)
starLight.Parent = starLightPart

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

-- Placa no fundo: título, regras e linha de status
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
label("PISTA DE DANÇA", 0, 110, 100, Color3.fromRGB(255, 210, 63))
label("Digite  !rbx SEUNICK  no chat", 105, 60, 50, Color3.fromRGB(47, 232, 255))
local danceNumbers = {}
for i = 1, math.min(#FREE_DANCES, 9) do
	table.insert(danceNumbers, tostring(i))
end
label(table.concat(danceNumbers, " / ") .. " = trocar dança  •  🌹 = dança especial", 170, 50, 38)
label(("👑 %d+ moedas = coroa  •  ⭐ %d+ = SUPERSTAR"):format(CONFIG.CROWN_DIAMONDS, CONFIG.SUPERSTAR_DIAMONDS), 222, 50, 38)
local countLabel = label("0 dançando", 285, 55, 46, Color3.fromRGB(255, 95, 162))
local statusLabel = label("Conectando ao programa...", 345, 140, 40, Color3.fromRGB(200, 200, 255))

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
local specials = {}
for _, entry in ipairs(SPECIAL_DANCES) do
	local id = entry.animationId
	local loadError
	if not id and entry.emoteId then
		local ok, model = pcall(InsertService.LoadAsset, InsertService, entry.emoteId)
		if not ok then
			loadError = model
		elseif model then
			local anim = model:FindFirstChildWhichIsA("Animation", true)
			if anim then
				id = anim.AnimationId
			end
			model:Destroy()
		end
	end
	if id then
		table.insert(specials, { name = entry.name, animationId = id, speed = 1 })
		log(("Emote '%s' carregado (%s)"):format(entry.name, id))
	elseif entry.emoteId then
		-- Emote de outro criador: o Roblox não deixa carregar direto. Plano B: equipar
		-- o emote no avatar e mandar dançar (PlayEmote), como o Roblox faz com jogadores.
		table.insert(specials, { name = entry.name, emoteId = entry.emoteId, speed = 1 })
		log(("Emote '%s' (%s) vai usar o plano B (PlayEmote). Motivo: %s"):format(entry.name, tostring(entry.emoteId), tostring(loadError or "sem animação dentro")))
	end
end
local specialsAreFallback = #specials == 0
if specialsAreFallback then
	for _, d in ipairs(FREE_DANCES) do
		table.insert(specials, { name = d.name .. " turbo", animationId = d.animationId, emoteId = d.emoteId, speed = 1.6 })
	end
	log("Nenhum emote especial configurado: usando as danças grátis aceleradas.")
end

----------------------------------------------------------------------------------
-- DANÇARINOS
----------------------------------------------------------------------------------
local dancers = {} -- tiktokId -> dados
local dancerCount = 0
local userIdCache = {}
local superstar = nil -- { id, untilT }
local superstarQueue = {}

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
	countLabel.Text = ("%d dançando"):format(dancerCount)
end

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
	if d.sparkles then
		d.sparkles.Enabled = specialsAreFallback and dance.speed ~= 1
	end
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

local function evictOne()
	local oldest
	for id, d in pairs(dancers) do
		local protected = d.crownUntil > os.clock() or (superstar and superstar.id == id)
		if not protected and (not oldest or d.lastActive < oldest.lastActive) then
			oldest = d
		end
	end
	if oldest then
		removeDancer(oldest.id)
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
		evictOne()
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
	nameLabel.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	nameLabel.BackgroundTransparency = 0.35
	nameLabel.Font = Enum.Font.FredokaOne
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = Color3.new(1, 1, 1)
	nameLabel.Text = displayName
	nameLabel.Parent = nameGui
	Instance.new("UICorner", nameLabel).CornerRadius = UDim.new(0.5, 0)

	local crownGui = billboard(head, 3.9, 1.8, 1.8)
	local crownLabel = Instance.new("TextLabel")
	crownLabel.Size = UDim2.fromScale(1, 1)
	crownLabel.BackgroundTransparency = 1
	crownLabel.TextScaled = true
	crownLabel.Text = "👑"
	crownLabel.Parent = crownGui
	crownGui.Enabled = false

	local sparkles = Instance.new("Sparkles")
	sparkles.Enabled = false
	sparkles.Parent = hrp

	local d = {
		id = job.tiktokId,
		robloxName = job.robloxName,
		displayName = displayName,
		model = model,
		animator = animator,
		head = head,
		nameLabel = nameLabel,
		crownGui = crownGui,
		sparkles = sparkles,
		slot = slot,
		home = home,
		yaw = yaw,
		lastActive = os.clock(),
		crownUntil = 0,
		specialIndex = 0,
	}
	dancers[job.tiktokId] = d
	dancerCount += 1
	refreshCount()
	playDance(d, FREE_DANCES[math.random(#FREE_DANCES)])
	if job.robloxName then
		feedback({ ok = true, tiktokId = job.tiktokId, robloxName = job.robloxName })
		setStatus(("🕺 %s entrou na pista!"):format(displayName))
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
-- SUPERSTAR / COROA / CORAÇÕES
----------------------------------------------------------------------------------
local function startSuperstar(d)
	superstar = { id = d.id, untilT = os.clock() + CONFIG.SUPERSTAR_SECONDS }
	d.model:ScaleTo(CONFIG.SUPERSTAR_SCALE)
	placeOnGround(d.model, STAGE_CENTER, STAGE_TOP, math.pi)
	starLight.Brightness = 8
	d.nameLabel.TextColor3 = Color3.fromRGB(255, 210, 63)
	setStatus(("⭐ SUPERSTAR: %s ⭐"):format(d.displayName))
end

local function endSuperstar()
	local d = superstar and dancers[superstar.id]
	superstar = nil
	starLight.Brightness = 0
	if d then
		d.model:ScaleTo(CONFIG.DANCER_SCALE)
		placeOnGround(d.model, d.home, FLOOR_TOP, d.yaw)
		d.nameLabel.TextColor3 = d.crownUntil > os.clock() and Color3.fromRGB(255, 229, 122) or Color3.new(1, 1, 1)
	end
	while #superstarQueue > 0 do
		local nextD = dancers[table.remove(superstarQueue, 1)]
		if nextD then
			startSuperstar(nextD)
			break
		end
	end
end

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
	local total = (ev.diamonds or 1) * (ev.count or 1)
	local special = specials[(d.specialIndex % #specials) + 1]
	d.specialIndex += (ev.count or 1)
	playDance(d, special)
	if total >= CONFIG.CROWN_DIAMONDS then
		d.crownUntil = math.max(d.crownUntil, os.clock()) + CONFIG.CROWN_SECONDS
		d.crownGui.Enabled = true
		d.nameLabel.TextColor3 = Color3.fromRGB(255, 229, 122)
	end
	if total >= CONFIG.SUPERSTAR_DIAMONDS then
		if superstar and superstar.id == d.id then
			superstar.untilT += CONFIG.SUPERSTAR_SECONDS
		elseif not superstar then
			startSuperstar(d)
		elseif not table.find(superstarQueue, d.id) then
			table.insert(superstarQueue, d.id)
		end
	end
	if not superstar or superstar.id ~= d.id then
		setStatus(("🎁 %s: %s!"):format(d.displayName, special.name))
	end
end

-- Coroas que vencem, superstar que acaba e quem ficou parado
task.spawn(function()
	while true do
		task.wait(1)
		local now = os.clock()
		if superstar and superstar.untilT < now then
			endSuperstar()
		end
		for id, d in pairs(dancers) do
			if d.crownUntil > 0 and d.crownUntil < now then
				d.crownUntil = 0
				d.crownGui.Enabled = false
				if not (superstar and superstar.id == id) then
					d.nameLabel.TextColor3 = Color3.new(1, 1, 1)
				end
			end
			local protected = d.crownUntil > now or (superstar and superstar.id == id)
			if not protected and now - d.lastActive > CONFIG.IDLE_MINUTES * 60 then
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
		enqueueJoin({ tiktokId = ev.tiktokId, tiktokNick = ev.tiktokNick, robloxName = ev.robloxName })
	elseif ev.type == "clear" then
		table.clear(joinQueue)
		for id in pairs(dancers) do
			removeDancer(id)
		end
		if superstar then
			endSuperstar()
		end
		superstarQueue = {}
	elseif replay then
		return -- ao reconectar, só recria quem estava na pista (não repete presentes antigos)
	elseif ev.type == "dance" and d then
		d.lastActive = os.clock()
		local dance = FREE_DANCES[ev.index]
		if dance then
			playDance(d, dance)
		end
	elseif ev.type == "active" and d then
		d.lastActive = os.clock()
	elseif ev.type == "gift" then
		if d then
			applyGift(d, ev)
		else
			enqueueJoin({
				tiktokId = ev.tiktokId,
				tiktokNick = ev.tiktokNick,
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
