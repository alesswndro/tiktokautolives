--[[
	AVALIADOR DE OUTFIT — "Quanto vale seu outfit?" (live do TikTok no Roblox)

	ONDE COLOCAR: ServerScriptService (Script normal, NÃO LocalScript)
	Use um PLACE SEPARADO do da Pista de Dança (File > New > Baseplate).
	Junto com ele vai o AvaliadorTela.client.lua (StarterPlayer > StarterPlayerScripts).

	ANTES DE DAR PLAY:
	  1. Publique o jogo (pode ser privado): File > Publish to Roblox
	  2. Game Settings > Security > ative "Allow HTTP Requests"
	  3. Preencha SERVER_URL e KEY abaixo (mesma chave da Pista, aparece no painel)
	  4. No painel, selecione o jogo "Avaliador de Outfit"

	Quem calcula os preços é o programa. Este script só monta o cenário,
	coloca o avatar girando no pedestal e passa os dados pra tela (AvaliadorTela).
]]

local CONFIG = {
	SERVER_URL = "http://localhost:3000",
	KEY = "COLE_A_CHAVE_DO_PAINEL_AQUI",
	POLL_SECONDS = 1,
	AVATAR_HEIGHT = 10, -- altura do avatar no pedestal (studs). A câmera foi calculada pra 10
	SPIN_SPEED = 0.6, -- velocidade do giro no pedestal (0 = parado de frente)
	FX = 1, -- força dos efeitos (confete/brilho) nos outfits caros. 0 = desliga
}

-- animação parada do avatar (padrão R15 do Roblox)
local IDLE_ANIM = "rbxassetid://507766388"

----------------------------------------------------------------------------------
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local function log(...)
	print("[Avaliador]", ...)
end

----------------------------------------------------------------------------------
-- dados pra tela (o LocalScript AvaliadorTela lê daqui)
----------------------------------------------------------------------------------
local stateFolder = ReplicatedStorage:FindFirstChild("Avaliador") or Instance.new("Folder")
stateFolder.Name = "Avaliador"
stateFolder.Parent = ReplicatedStorage
local function value(name)
	local v = stateFolder:FindFirstChild(name) or Instance.new("StringValue")
	v.Name = name
	v.Parent = stateFolder
	return v
end
local showValue = value("Show") -- JSON do outfit na tela ("" = ninguém)
local queueValue = value("Queue")
local rankingValue = value("Ranking")
local statusValue = value("Status")
local function setStatus(text)
	statusValue.Value = text
end

----------------------------------------------------------------------------------
-- CENÁRIO
----------------------------------------------------------------------------------
local GOLD = Color3.fromRGB(255, 210, 63)
local PINK = Color3.fromRGB(255, 61, 110)
local PED_TOP = 3 -- altura do topo do pedestal

local old = workspace:FindFirstChild("Avaliador")
if old then
	old:Destroy()
end
local root = Instance.new("Folder")
root.Name = "Avaliador"
root.Parent = workspace

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = props.Parent or root
	return p
end

-- some com o Baseplate padrão e o SpawnLocation pra não aparecerem na câmera
for _, name in ipairs({ "Baseplate", "SpawnLocation" }) do
	local o = workspace:FindFirstChild(name)
	if o and o:IsA("BasePart") then
		o.Transparency = 1
		o.CanCollide = name == "Baseplate"
		local decal = o:FindFirstChildOfClass("Decal") or o:FindFirstChildOfClass("Texture")
		if decal then
			decal:Destroy()
		end
	end
end

-- chão escuro e brilhante
part({ Name = "Chao", Size = Vector3.new(120, 1, 120), Position = Vector3.new(0, -0.5, -20), Color = Color3.fromRGB(12, 12, 16), Material = Enum.Material.Glass, Reflectance = 0.25 })
-- parede do fundo
part({ Name = "Fundo", Size = Vector3.new(120, 60, 1), Position = Vector3.new(0, 30, -16), Color = Color3.fromRGB(16, 12, 22), Material = Enum.Material.SmoothPlastic })
-- faixas neon no fundo
for i, x in ipairs({ -10, -4, 12, 18 }) do
	part({ Name = "Faixa" .. i, Size = Vector3.new(0.5, 60, 0.3), Position = Vector3.new(x, 30, -15.4), Color = i % 2 == 0 and PINK or GOLD, Material = Enum.Material.Neon, Transparency = 0.35 })
end
-- arco atrás do avatar (x = -2.2 porque o fundo está longe: assim fica centralizado atrás dele na câmera)
for i = 0, 23 do
	local a = math.rad(i * 7.5 + 3.75)
	part({
		Name = "Arco",
		Size = Vector3.new(0.6, 0.6, 0.6),
		Shape = Enum.PartType.Ball,
		Position = Vector3.new(-2.2 + math.cos(a) * 6.5, PED_TOP + math.sin(a) * 15, -12),
		Color = GOLD,
		Material = Enum.Material.Neon,
	})
end

-- pedestal
local pedestal = part({
	Name = "Pedestal",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(PED_TOP, 9, 9),
	CFrame = CFrame.new(0, PED_TOP / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
	Color = Color3.fromRGB(28, 26, 34),
	Material = Enum.Material.Marble,
	CanCollide = true,
})
local ring = part({
	Name = "Anel",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(0.25, 9.6, 9.6),
	CFrame = CFrame.new(0, PED_TOP - 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
	Color = PINK,
	Material = Enum.Material.Neon,
})
local ringBase = part({
	Name = "AnelBase",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(0.25, 10.4, 10.4),
	CFrame = CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, math.rad(90)),
	Color = PINK,
	Material = Enum.Material.Neon,
	Transparency = 0.3,
})

-- luzes
local function spot(pos, target, color, brightness)
	local holder = part({ Name = "Luz", Size = Vector3.new(0.5, 0.5, 0.5), Transparency = 1, CFrame = CFrame.lookAt(pos, target) })
	local l = Instance.new("SpotLight")
	l.Face = Enum.NormalId.Front
	l.Angle = 50
	l.Range = 40
	l.Brightness = brightness
	l.Color = color
	l.Shadows = true
	l.Parent = holder
	return l
end
spot(Vector3.new(0, 22, 12), Vector3.new(0, 6, 0), Color3.new(1, 1, 1), 3)
spot(Vector3.new(-12, 14, 6), Vector3.new(0, 6, 0), PINK, 2)
local goldSpot = spot(Vector3.new(12, 14, 6), Vector3.new(0, 6, 0), GOLD, 1.5)

Lighting.ClockTime = 0
Lighting.Brightness = 1
Lighting.Ambient = Color3.fromRGB(70, 60, 80)
Lighting.OutdoorAmbient = Color3.fromRGB(60, 50, 70)
Lighting.FogEnd = 100000
pcall(function()
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0.6
end)
local sky = Lighting:FindFirstChildOfClass("Sky")
if sky then
	sky.StarCount = 0
	sky.CelestialBodiesShown = false
end

-- confete e brilho (outfits caros)
local fxPart = part({ Name = "Efeitos", Size = Vector3.new(16, 1, 4), Position = Vector3.new(2, 22, 0), Transparency = 1 })
local confetti = Instance.new("ParticleEmitter")
confetti.Texture = "rbxasset://textures/particles/sparkles_main.dds"
confetti.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, GOLD),
	ColorSequenceKeypoint.new(0.5, PINK),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(80, 200, 255)),
})
confetti.Size = NumberSequence.new(0.5)
confetti.Lifetime = NumberRange.new(3, 5)
confetti.Speed = NumberRange.new(4, 8)
confetti.SpreadAngle = Vector2.new(40, 40)
confetti.EmissionDirection = Enum.NormalId.Bottom
confetti.Acceleration = Vector3.new(0, -6, 0)
confetti.Rotation = NumberRange.new(0, 360)
confetti.RotSpeed = NumberRange.new(-200, 200)
confetti.Rate = 0
confetti.Parent = fxPart

local sparkle = Instance.new("ParticleEmitter")
sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
sparkle.Color = ColorSequence.new(GOLD)
sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
sparkle.Lifetime = NumberRange.new(0.6, 1.2)
sparkle.Speed = NumberRange.new(6, 12)
sparkle.SpreadAngle = Vector2.new(180, 180)
sparkle.LightEmission = 1
sparkle.Rate = 0
sparkle.Parent = part({ Name = "Brilho", Size = Vector3.new(1, 1, 1), Position = Vector3.new(0, PED_TOP + 1, 0), Transparency = 1 })

----------------------------------------------------------------------------------
-- AVATAR NO PEDESTAL
----------------------------------------------------------------------------------
local avatar = nil -- { model, userId, yaw }
local loadToken = 0

local function feedback(payload)
	task.spawn(function()
		local url = ("%s/roblox/feedback?mode=outfit&key=%s"):format(CONFIG.SERVER_URL, HttpService:UrlEncode(CONFIG.KEY))
		payload.mode = "outfit"
		pcall(HttpService.PostAsync, HttpService, url, HttpService:JSONEncode(payload), Enum.HttpContentType.ApplicationJson)
	end)
end

local function clearAvatar()
	if avatar then
		local m = avatar.model
		avatar = nil
		-- desce e some
		task.spawn(function()
			for i = 1, 10 do
				if not m.Parent then
					break
				end
				m:PivotTo(m:GetPivot() - Vector3.new(0, 0.6, 0))
				task.wait(0.02)
			end
			m:Destroy()
		end)
	end
end

local function setRingColor(color)
	TweenService:Create(ring, TweenInfo.new(0.6), { Color = color }):Play()
	TweenService:Create(ringBase, TweenInfo.new(0.6), { Color = color }):Play()
end

local function loadAvatar(show)
	loadToken += 1
	local token = loadToken
	clearAvatar()
	setRingColor(PINK)
	goldSpot.Brightness = 1.5

	local ok, desc = pcall(Players.GetHumanoidDescriptionFromUserId, Players, show.userId)
	if token ~= loadToken then
		return
	end
	if not ok or not desc then
		warn("[Avaliador] Não consegui pegar o avatar de", show.robloxName, desc)
		feedback({ ok = false, userId = show.userId, robloxName = show.robloxName, reason = "erro ao carregar avatar" })
		return
	end
	local okModel, model = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if token ~= loadToken then
		if okModel and model then
			model:Destroy()
		end
		return
	end
	if not okModel or not model then
		warn("[Avaliador] Falha ao criar avatar:", model)
		feedback({ ok = false, userId = show.userId, robloxName = show.robloxName, reason = "erro ao criar avatar" })
		return
	end

	model.Name = show.robloxName or "Avatar"
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local hrp = model:FindFirstChild("HumanoidRootPart")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hrp.Anchored = true
	model.Parent = root

	-- todo mundo com a mesma altura na tela (avatar pequeno ou gigante)
	local height = model:GetExtentsSize().Y
	if height > 0 then
		model:ScaleTo(math.clamp(CONFIG.AVATAR_HEIGHT / height, 0.4, 4))
	end

	-- pé no pedestal
	local function standY()
		local cf, size = model:GetBoundingBox()
		local bottom = cf.Position.Y - size.Y / 2
		return model:GetPivot().Position.Y - bottom + PED_TOP
	end
	local y = standY()
	local entry = { model = model, userId = show.userId, yaw = math.pi, y = y }
	model:PivotTo(CFrame.new(0, y + 8, 0) * CFrame.Angles(0, entry.yaw, 0))
	avatar = entry

	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	local anim = Instance.new("Animation")
	anim.AnimationId = IDLE_ANIM
	pcall(function()
		local track = animator:LoadAnimation(anim)
		track.Looped = true
		track:Play()
	end)

	-- cai no pedestal
	task.spawn(function()
		local start = os.clock()
		while avatar == entry do
			local p = math.min((os.clock() - start) / 0.5, 1)
			local ease = 1 - (1 - p) ^ 3
			entry.drop = 8 * (1 - ease)
			if p >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		entry.drop = 0
		if avatar == entry and CONFIG.FX > 0 then
			sparkle:Emit(math.floor(40 * CONFIG.FX))
		end
	end)
	feedback({ ok = true, userId = show.userId, robloxName = show.robloxName })
end

-- gira o avatar no pedestal
RunService.Heartbeat:Connect(function(dt)
	local a = avatar
	if not a or not a.model.Parent then
		return
	end
	a.yaw += dt * CONFIG.SPIN_SPEED
	a.model:PivotTo(CFrame.new(0, a.y + (a.drop or 8), 0) * CFrame.Angles(0, a.yaw, 0))
end)

-- final da contagem: comemora conforme o valor
local function celebrate(show, token)
	local t = show.timing or {}
	local delayS = (t.enter or 2.5) + #(show.items or {}) * (t.perItem or 0.7) + (t.count or 2.5)
	task.delay(delayS, function()
		if token ~= loadToken then
			return
		end
		if show.big then
			setRingColor(GOLD)
			goldSpot.Brightness = 4
			if CONFIG.FX > 0 then
				confetti.Rate = 120 * CONFIG.FX
				sparkle:Emit(math.floor(80 * CONFIG.FX))
				task.delay(3, function()
					confetti.Rate = 0
				end)
			end
		elseif (show.total or 0) == 0 then
			setRingColor(Color3.fromRGB(120, 120, 130))
		end
	end)
end

----------------------------------------------------------------------------------
-- EVENTOS DO PROGRAMA
----------------------------------------------------------------------------------
local function handleEvent(ev)
	if ev.type == "show" then
		ev.start = workspace:GetServerTimeNow()
		showValue.Value = HttpService:JSONEncode(ev)
		log(("%s (%s): %d robux, %s"):format(tostring(ev.robloxName), tostring(ev.tiktokNick), ev.total or 0, tostring(ev.tier)))
		task.spawn(loadAvatar, ev)
		celebrate(ev, loadToken) -- loadAvatar já pegou o número novo
	elseif ev.type == "idle" then
		loadToken += 1
		showValue.Value = ""
		clearAvatar()
		setRingColor(PINK)
		goldSpot.Brightness = 1.5
	elseif ev.type == "queue" then
		queueValue.Value = HttpService:JSONEncode({ count = ev.count or 0, next = ev.next or {} })
	elseif ev.type == "ranking" then
		rankingValue.Value = HttpService:JSONEncode(ev.top or {})
	end
end

-- o jogador do Studio fica escondido longe da câmera
local function onPlayer(plr)
	plr.CharacterAdded:Connect(function(char)
		task.wait()
		char:PivotTo(CFrame.new(0, 5, 60))
		local hrp = char:FindFirstChild("HumanoidRootPart")
		if hrp then
			hrp.Anchored = true
		end
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Decal") then
				d.Transparency = 1
			end
		end
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	onPlayer(p)
end

if not HttpService.HttpEnabled then
	warn("[Avaliador] HTTP desativado! Game Settings > Security > Allow HTTP Requests (o jogo precisa estar publicado).")
	setStatus("⚠ Ative 'Allow HTTP Requests' nas configurações do jogo")
end

local lastSeq = 0
local boot = nil
local failures = 0
while true do
	local url = ("%s/roblox/events?since=%d&mode=outfit&key=%s"):format(CONFIG.SERVER_URL, lastSeq, HttpService:UrlEncode(CONFIG.KEY))
	local ok, res = pcall(HttpService.GetAsync, HttpService, url, true)
	if ok then
		local okJson, data = pcall(HttpService.JSONDecode, HttpService, res)
		if okJson and type(data) == "table" then
			failures = 0
			if data.inactive then
				setStatus("Selecione 'Avaliador de Outfit' no painel")
				if boot ~= nil then
					-- trocaram de jogo no painel: limpa a tela
					boot = nil
					lastSeq = 0
					handleEvent({ type = "idle" })
				end
			else
				setStatus("")
				if boot ~= nil and data.boot ~= boot then
					log("Programa reiniciou, sincronizando de novo")
					handleEvent({ type = "idle" })
					boot = nil
					lastSeq = 0
					continue
				end
				boot = data.boot
				for _, ev in ipairs(data.events or {}) do
					local okEv, err = pcall(handleEvent, ev)
					if not okEv then
						warn("[Avaliador] Erro no evento", ev.type, err)
					end
				end
				lastSeq = data.last or lastSeq
			end
		end
	else
		failures += 1
		if failures == 1 or failures % 30 == 0 then
			warn("[Avaliador] Não consegui falar com o programa em", CONFIG.SERVER_URL, "-", res)
			if tostring(res):find("403") then
				setStatus("⚠ KEY errada: copie a chave do painel")
			else
				setStatus("⚠ Programa não encontrado: ele está aberto? SERVER_URL certo?")
			end
		end
	end
	task.wait(CONFIG.POLL_SECONDS)
end
