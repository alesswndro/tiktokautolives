--[[
	CÂMERA DA LIVE

	ONDE COLOCAR: StarterPlayer > StarterPlayerScripts (LocalScript)

	Deixa a câmera parada mostrando a pista inteira e esconde a interface do Roblox
	(chat, lista de jogadores, menu) pra captura ficar limpa no LIVE Studio/OBS.
	Pra enquadrar melhor, mexa em CAM_POS / LOOK_AT / FOV.
]]

local CAM_POS = Vector3.new(0, 32, 42) -- de onde a câmera olha
local LOOK_AT = Vector3.new(0, 6, -26) -- pra onde ela olha
local FOV = 60
local SWAY = 2.5 -- balanço lateral suave (0 = parada)

local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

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
