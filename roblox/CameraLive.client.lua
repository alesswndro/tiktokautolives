--[[
	CÂMERA DA LIVE

	ONDE COLOCAR: StarterPlayer > StarterPlayerScripts (LocalScript)

	Câmera fixa pensada pra live VERTICAL (9:16). Use o Device Emulator do Studio
	em modo retrato (veja roblox/COMO-INSTALAR.md). Esconde chat, lista de jogadores
	e controles de toque pra captura ficar limpa.

	Quando alguém ganha o PÓDIO, a câmera vai até a pessoa enquanto o pódio sobe
	(girando em volta dela) e depois volta sozinha pra pista toda.

	Enquadramento calculado pras áreas que o TikTok cobre:
	  0-14% da altura: perfil/espectadores  → nada importante
	  14-30%: placa com as regras
	  30-45%: pódio
	  45-70%: dançarinos
	  70-100%: comentários/presentes → só chão decorativo
	Pra ajustar, mexa em CAM_POS / LOOK_AT / FOV.
]]

local CAM_POS = Vector3.new(0, 30, 20) -- de onde a câmera olha
local LOOK_AT = Vector3.new(0, 10, -26) -- pra onde ela olha
local FOV = 70 -- vertical
local SWAY = 1 -- balanço lateral suave (0 = parada)

local FOCUS_DISTANCE = 16 -- distância da câmera até a pessoa no pódio
local FOCUS_FOV = 60
local JOIN_DISTANCE = 11 -- distância no foco rápido de quem entrou
local JOIN_FOV = 55

local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- no emulador de celular aparecem joystick e botão de pulo: some com eles
pcall(function()
	GuiService.TouchControlsEnabled = false
end)
task.spawn(function()
	local ok, playerModule = pcall(function()
		return require(Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 10))
	end)
	if ok and playerModule then
		pcall(function()
			playerModule:GetControls():Disable()
		end)
	end
end)

local camera = workspace.CurrentCamera

-- esconde chat, lista de jogadores etc. (tenta algumas vezes, o Roblox às vezes ainda não carregou)
task.spawn(function()
	for _ = 1, 20 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
		end)
		if ok then
			break
		end
		task.wait(0.5)
	end
end)
UserInputService.MouseIconEnabled = false

-- Texto grande na tela enquanto a câmera está na pessoa do pódio
local screen = Instance.new("ScreenGui")
screen.Name = "PodioTexto"
screen.IgnoreGuiInset = true
screen.ResetOnSpawn = false
screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
local function bigText(y, h, color)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(0.9, 0, h, 0)
	l.Position = UDim2.new(0.05, 0, y, 0)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextColor3 = color
	l.TextStrokeTransparency = 0
	l.TextStrokeColor3 = Color3.fromRGB(40, 0, 60)
	l.Visible = false
	l.Parent = screen
	return l
end
local titleText = bigText(0.16, 0.05, Color3.fromRGB(255, 210, 63))
local nameText = bigText(0.215, 0.07, Color3.new(1, 1, 1))

local focus = ReplicatedStorage:WaitForChild("PistaFocus", 30)

local function wideCFrame(t)
	local offset = Vector3.new(math.sin(t * 0.25) * SWAY, math.sin(t * 0.17) * SWAY * 0.3, 0)
	return CFrame.lookAt(CAM_POS + offset, LOOK_AT)
end

local t = 0
local fov = FOV
camera.CameraType = Enum.CameraType.Scriptable
camera.CFrame = wideCFrame(0)
RunService:BindToRenderStep("CameraLive", Enum.RenderPriority.Camera.Value + 1, function(dt)
	t += dt
	camera.CameraType = Enum.CameraType.Scriptable

	local target = focus and focus.Value
	local now = workspace:GetServerTimeNow()
	local startT = focus and focus:GetAttribute("Start") or 0
	local untilT = focus and focus:GetAttribute("Until") or 0
	local focusing = target and target.Parent and now < untilT

	local desired, desiredFov
	if focusing and focus:GetAttribute("Kind") == "podium" then
		-- começa por cima e vai girando pra frente da pessoa (como no vídeo de referência)
		local p = math.clamp((now - startT) / math.max(untilT - startT, 0.1), 0, 1)
		local ease = 1 - (1 - p) ^ 2
		local center = target:GetPivot().Position
		local angle = math.rad(-70 + 70 * ease) -- gira até ficar de frente
		local height = 14 - 10 * ease -- desce de cima até a altura do rosto
		local pos = center + Vector3.new(math.sin(angle) * FOCUS_DISTANCE, height, math.cos(angle) * FOCUS_DISTANCE)
		desired = CFrame.lookAt(pos, center + Vector3.new(0, 1, 0))
		desiredFov = FOCUS_FOV
	elseif focusing then
		-- foco rápido em quem entrou: chega de frente, um pouco acima
		local center = target:GetPivot().Position
		desired = CFrame.lookAt(center + Vector3.new(0, 3, JOIN_DISTANCE), center + Vector3.new(0, 0.5, 0))
		desiredFov = JOIN_FOV
	else
		desired = wideCFrame(t)
		desiredFov = FOV
	end
	if focusing then
		titleText.Text = focus:GetAttribute("Label") or ""
		nameText.Text = focus:GetAttribute("Name") or ""
	end
	titleText.Visible = focusing and true or false
	nameText.Visible = titleText.Visible

	-- transição suave entre a câmera aberta e o foco no pódio
	local k = 1 - math.exp(-dt * 4)
	camera.CFrame = camera.CFrame:Lerp(desired, k)
	fov += (desiredFov - fov) * k
	camera.FieldOfView = fov
end)
