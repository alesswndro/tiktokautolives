--[[
	CÂMERA DA LIVE

	ONDE COLOCAR: StarterPlayer > StarterPlayerScripts (LocalScript)

	Câmera fixa pensada pra live VERTICAL (9:16). Use o Device Emulator do Studio
	em modo retrato (veja roblox/COMO-INSTALAR.md). Esconde chat, lista de jogadores
	e controles de toque pra captura ficar limpa.

	Enquadramento calculado pras áreas que o TikTok cobre:
	  0-14% da altura: perfil/espectadores  → nada importante
	  14-30%: placa com as regras
	  35-70%: dançarinos e palco do superstar
	  70-100%: comentários/presentes → só chão decorativo
	Pra ajustar, mexa em CAM_POS / LOOK_AT / FOV.
]]

local CAM_POS = Vector3.new(0, 30, 20) -- de onde a câmera olha
local LOOK_AT = Vector3.new(0, 10, -26) -- pra onde ela olha
local FOV = 70 -- vertical
local SWAY = 1 -- balanço lateral suave (0 = parada)

local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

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

local t = 0
RunService:BindToRenderStep("CameraLive", Enum.RenderPriority.Camera.Value + 1, function(dt)
	t += dt
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FOV
	local offset = Vector3.new(math.sin(t * 0.25) * SWAY, math.sin(t * 0.17) * SWAY * 0.3, 0)
	camera.CFrame = CFrame.lookAt(CAM_POS + offset, LOOK_AT)
end)
