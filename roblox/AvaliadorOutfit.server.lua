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
	coloca o avatar girando na plataforma e passa os dados pra tela (AvaliadorTela).
]]

local CONFIG = {
	SERVER_URL = "http://localhost:3000",
	KEY = "COLE_A_CHAVE_DO_PAINEL_AQUI",
	POLL_SECONDS = 1,
	AVATAR_HEIGHT = 10, -- altura do avatar na plataforma (studs). A câmera foi calculada pra 10
	SPIN_SPEED = 0.6, -- velocidade do giro da plataforma (0 = parada, avatar de frente)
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
local GOLD = Color3.fromRGB(255, 196, 40)
local PINK = Color3.fromRGB(255, 61, 110)
-- cores do cenário (estilo Roblox, claro e minimalista)
local WALL = Color3.fromRGB(238, 240, 243) -- parede branca
local FLOOR = Color3.fromRGB(225, 227, 231) -- piso cinza-claro
local BASEBOARD = Color3.fromRGB(169, 173, 181) -- rodapé cinza que separa parede e piso
local PLATFORM = Color3.fromRGB(201, 204, 210) -- plataforma giratória
local PLATFORM_EDGE = Color3.fromRGB(150, 154, 162)
local PED_TOP = 0.4 -- altura da plataforma (baixinha, quase no chão)
local PLATFORM_RADIUS = 4.5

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

-- piso e parede
part({ Name = "Piso", Size = Vector3.new(160, 1, 120), Position = Vector3.new(0, -0.5, -10), Color = FLOOR, Material = Enum.Material.SmoothPlastic })
part({ Name = "Parede", Size = Vector3.new(160, 80, 1), Position = Vector3.new(0, 40, -16.5), Color = WALL, Material = Enum.Material.SmoothPlastic })
part({ Name = "Rodape", Size = Vector3.new(160, 1.2, 0.4), Position = Vector3.new(0, 0.6, -15.8), Color = BASEBOARD, Material = Enum.Material.SmoothPlastic })

-- plataforma giratória (gira junto com o personagem; as marcas mostram o giro)
local platform = Instance.new("Model")
platform.Name = "Plataforma"
platform.Parent = root
local function cylinder(name, height, radius, y, color)
	return part({
		Name = name,
		Parent = platform,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, radius * 2, radius * 2),
		CFrame = CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = true,
	})
end
local platformEdge = cylinder("Borda", PED_TOP, PLATFORM_RADIUS, PED_TOP / 2, PLATFORM_EDGE)
local platformTop = cylinder("Topo", 0.05, PLATFORM_RADIUS - 0.25, PED_TOP + 0.02, PLATFORM)
platform.PrimaryPart = platformTop
for i = 0, 7 do
	local a = math.rad(i * 45)
	local r = PLATFORM_RADIUS - 0.9
	part({
		Name = "Marca",
		Parent = platform,
		Size = Vector3.new(0.12, 0.04, 0.8),
		CFrame = CFrame.new(math.sin(a) * r, PED_TOP + 0.06, math.cos(a) * r) * CFrame.Angles(0, a, 0),
		Color = PLATFORM_EDGE,
		Material = Enum.Material.SmoothPlastic,
	})
end
local platformYaw = 0

-- luz de dia, suave (sem neon nem luz colorida)
Lighting.ClockTime = 14
Lighting.GeographicLatitude = 20
Lighting.Brightness = 2
Lighting.Ambient = Color3.fromRGB(170, 170, 172)
Lighting.OutdoorAmbient = Color3.fromRGB(175, 175, 178)
Lighting.FogEnd = 100000
Lighting.GlobalShadows = true
pcall(function()
	Lighting.EnvironmentDiffuseScale = 0 -- sem tom azul do céu na parede
	Lighting.EnvironmentSpecularScale = 0.3
	Lighting.ShadowSoftness = 0.4
end)
-- o Baseplate novo vem com "Atmosphere" (névoa azulada): deixava a parede azul-acinzentada
for _, a in ipairs(Lighting:GetChildren()) do
	if a:IsA("Atmosphere") then
		a.Density = 0
		a.Haze = 0
		a.Glare = 0
	end
end
for _, fx in ipairs(Lighting:GetChildren()) do
	if fx:IsA("BloomEffect") or fx:IsA("SunRaysEffect") or fx:IsA("DepthOfFieldEffect") then
		fx.Enabled = false
	end
end
local fill = part({ Name = "LuzFrente", Size = Vector3.new(0.5, 0.5, 0.5), Transparency = 1, Position = Vector3.new(0, 8, 14) })
local fillLight = Instance.new("PointLight")
fillLight.Range = 30
fillLight.Brightness = 0.6
fillLight.Color = Color3.new(1, 1, 1)
fillLight.Shadows = false
fillLight.Parent = fill

-- confete e brilho (só nos outfits caros)
local fxPart = part({ Name = "Efeitos", Size = Vector3.new(16, 1, 4), Position = Vector3.new(2, 19, 0), Transparency = 1 })
local confetti = Instance.new("ParticleEmitter")
confetti.Texture = "rbxasset://textures/particles/sparkles_main.dds"
confetti.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, GOLD),
	ColorSequenceKeypoint.new(0.5, PINK),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(80, 170, 255)),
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

-- borda da plataforma fica dourada nos outfits caros
local function setRingColor(color)
	TweenService:Create(platformEdge, TweenInfo.new(0.6), { Color = color }):Play()
end

local function loadAvatar(show)
	loadToken += 1
	local token = loadToken
	clearAvatar()
	setRingColor(PLATFORM_EDGE)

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

	-- pé na plataforma
	-- usa a altura do quadril do Humanoid (o mesmo que o Roblox usa pra andar no chão):
	-- a caixa do modelo erra com acessórios e com a animação parada abaixando o corpo
	local GROUND = PED_TOP + 0.1 -- topo do disco + marcas
	local function standY()
		local hrpY = GROUND + humanoid.HipHeight + hrp.Size.Y / 2
		return model:GetPivot().Position.Y - hrp.Position.Y + hrpY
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

	-- cai na plataforma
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

-- gira a plataforma o tempo todo; o avatar gira junto com ela
RunService.Heartbeat:Connect(function(dt)
	platformYaw += dt * CONFIG.SPIN_SPEED
	platform:PivotTo(CFrame.new(0, PED_TOP + 0.02, 0) * CFrame.Angles(0, platformYaw, 0) * CFrame.Angles(0, 0, math.rad(90)))
	local a = avatar
	if not a or not a.model.Parent then
		return
	end
	a.model:PivotTo(CFrame.new(0, a.y + (a.drop or 8), 0) * CFrame.Angles(0, math.pi + platformYaw, 0))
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
			if CONFIG.FX > 0 then
				confetti.Rate = 120 * CONFIG.FX
				sparkle:Emit(math.floor(80 * CONFIG.FX))
				task.delay(3, function()
					confetti.Rate = 0
				end)
			end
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
		setRingColor(PLATFORM_EDGE)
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
