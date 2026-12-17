--[[
	TELA DO AVALIADOR DE OUTFIT

	ONDE COLOCAR: StarterPlayer > StarterPlayerScripts (LocalScript)
	Vai junto com o AvaliadorOutfit.server.lua (ServerScriptService), no mesmo place.

	Câmera fixa e a tela com as peças, pensadas pra live VERTICAL (9:16).
	Use o Device Emulator do Studio em modo retrato (igual à Pista).

	Onde fica cada coisa (altura da tela):
	  0-14%:   perfil do TikTok (nada importante)
	  14-24%:  mais caro da live + nome de quem está sendo avaliado
	  25-58%:  avatar girando no pedestal (esquerda) + peças com preço (direita)
	  59-65%:  VALOR TOTAL + selo (LENDÁRIO, RICO...)
	  65-69%:  barras de meta do overlay (se estiverem ligadas)
	  70-85%:  fila (direita; a esquerda é dos comentários do TikTok)
]]

local CAM_POS = Vector3.new(4, 2.6, 22) -- câmera (o avatar fica no x=0, por isso ele aparece à esquerda)
local LOOK_AT = Vector3.new(4, 2.6, 0)
local FOV = 70

local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")

-- some com joystick, chat, lista de jogadores...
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
task.spawn(function()
	for _ = 1, 20 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
			pcall(function()
				StarterGui:SetCore("TopbarEnabled", false) -- botões do Roblox no canto de cima (nem sempre o Roblox deixa)
			end)
		end)
		if ok then
			break
		end
		task.wait(0.5)
	end
end)
UserInputService.MouseIconEnabled = false

local camera = workspace.CurrentCamera
RunService:BindToRenderStep("CameraAvaliador", Enum.RenderPriority.Camera.Value + 1, function()
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(CAM_POS, LOOK_AT)
	camera.FieldOfView = FOV
end)

----------------------------------------------------------------------------------
-- TELA
----------------------------------------------------------------------------------
-- cartões brancos estilo catálogo do Roblox, texto escuro, preço em verde
local GOLD = Color3.fromRGB(255, 196, 40) -- borda dos limiteds
local GOLD_TEXT = Color3.fromRGB(176, 118, 20) -- dourado legível no branco
local GREEN = Color3.fromRGB(0, 160, 80)
local PINK = Color3.fromRGB(230, 40, 100)
local INK = Color3.fromRGB(31, 35, 41) -- texto
local MUTED = Color3.fromRGB(107, 114, 128)
local CARD = Color3.new(1, 1, 1)
local LINE = Color3.fromRGB(213, 216, 222) -- borda dos cartões
local KIND = {
	limited = { text = "LIMITED", color = GOLD_TEXT },
	offsale = { text = "FORA DE VENDA", color = MUTED },
	free = { text = "GRÁTIS", color = GREEN },
	bundle = { text = "PACOTE", color = Color3.fromRGB(40, 110, 220) },
}
local FONT = Enum.Font.FredokaOne

local gui = Instance.new("ScreenGui")
gui.Name = "AvaliadorTela"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- texto dentro dos cartões sempre por cima do cartão
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local function corner(parent, scale)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(scale or 0.15, 0)
	c.Parent = parent
	return c
end

local function stroke(parent, color, thickness)
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color
	s.Thickness = thickness or 2
	s.Parent = parent
	return s
end

-- sombrinha embaixo de um cartão (estilo catálogo)
local function shadow(frame)
	local sh = Instance.new("Frame")
	sh.BackgroundColor3 = Color3.new(0, 0, 0)
	sh.BackgroundTransparency = 0.88
	sh.BorderSizePixel = 0
	sh.Position = frame.Position + UDim2.fromOffset(0, 6)
	sh.Size = frame.Size
	sh.ZIndex = frame.ZIndex - 1
	sh.Parent = frame.Parent
	local c = frame:FindFirstChildOfClass("UICorner")
	if c then
		c:Clone().Parent = sh
	end
end

local function label(parent, x, y, w, h, color, align)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromScale(x, y)
	l.Size = UDim2.fromScale(w, h)
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = color or INK
	l.TextStrokeTransparency = 1
	l.TextXAlignment = align or Enum.TextXAlignment.Center
	l.Text = ""
	l.Parent = parent
	return l
end

-- 2500000 -> "2,5M", 180000 -> "180K" (cabe grande no quadradinho)
local function short(n)
	n = n or 0
	local function trim(x)
		local s = ("%.1f"):format(x):gsub("%.0$", ""):gsub("%.", ",")
		return s
	end
	if n >= 1e6 then
		return trim(n / 1e6) .. "M"
	elseif n >= 1e4 then
		return trim(n / 1e3) .. "K"
	end
	return tostring(math.floor(n))
end

local function fmt(n)
	local s = tostring(math.floor((n or 0) + 0.5))
	local out = s:reverse():gsub("(%d%d%d)", "%1."):reverse()
	if out:sub(1, 1) == "." then
		out = out:sub(2)
	end
	return out
end

-- topo
local rankLine = label(gui, 0.04, 0.145, 0.92, 0.026, GOLD_TEXT)
local title = label(gui, 0.04, 0.174, 0.92, 0.05, INK)
local subtitle = label(gui, 0.04, 0.224, 0.92, 0.022, MUTED)

-- lugar do avatar quando não tem ninguém
local idleHint = label(gui, 0.04, 0.36, 0.44, 0.08, MUTED)
idleHint.Text = "SEU AVATAR\nAQUI"
idleHint.TextTransparency = 0.3

-- grade de peças (2 x 5)
local grid = Instance.new("Frame")
grid.BackgroundTransparency = 1
grid.Position = UDim2.fromScale(0.5, 0.255)
grid.Size = UDim2.fromScale(0.46, 0.318)
grid.Parent = gui
local layout = Instance.new("UIGridLayout")
layout.CellSize = UDim2.new(0.5, -6, 0.2, -6)
layout.CellPadding = UDim2.fromOffset(12, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = grid

local tiles = {}
for i = 1, 10 do
	local f = Instance.new("Frame")
	f.LayoutOrder = i
	f.BackgroundColor3 = CARD
	f.BackgroundTransparency = 0
	f.Parent = grid
	corner(f, 0.12)
	local st = stroke(f, LINE, 2)
	local scale = Instance.new("UIScale")
	scale.Parent = f
	local img = Instance.new("ImageLabel")
	img.BackgroundColor3 = Color3.fromRGB(241, 242, 244)
	img.Position = UDim2.fromScale(0.04, 0.07)
	img.Size = UDim2.fromScale(0.66, 0.66)
	img.SizeConstraint = Enum.SizeConstraint.RelativeYY
	img.ScaleType = Enum.ScaleType.Fit
	img.Parent = f
	corner(img, 0.12)
	local q = label(img, 0, 0, 1, 1, MUTED)
	q.Text = "?"
	-- preço grande do lado da foto, selo embaixo dele e o nome da peça na linha de baixo
	local price = label(f, 0.38, 0.08, 0.58, 0.4, GREEN, Enum.TextXAlignment.Left)
	local tag = label(f, 0.38, 0.5, 0.58, 0.2, GOLD, Enum.TextXAlignment.Left)
	tag.TextStrokeTransparency = 1
	local name = label(f, 0.04, 0.76, 0.92, 0.2, INK, Enum.TextXAlignment.Left)
	name.TextStrokeTransparency = 1
	tiles[i] = { frame = f, stroke = st, scale = scale, img = img, q = q, name = name, tag = tag, price = price }
end

local extraLabel = label(gui, 0.5, 0.574, 0.46, 0.016, MUTED, Enum.TextXAlignment.Right)

-- valor total
local totalBox = Instance.new("Frame")
totalBox.BackgroundColor3 = CARD
totalBox.BackgroundTransparency = 0
totalBox.Position = UDim2.fromScale(0.04, 0.593)
totalBox.Size = UDim2.fromScale(0.92, 0.052)
totalBox.Parent = gui
corner(totalBox, 0.25)
local totalStroke = stroke(totalBox, LINE, 3)
totalBox.ZIndex = 2
shadow(totalBox)
local totalCaption = label(totalBox, 0.04, 0.08, 0.3, 0.3, MUTED, Enum.TextXAlignment.Left)
totalCaption.Text = "VALOR TOTAL"
local totalText = label(totalBox, 0.04, 0.34, 0.56, 0.6, INK, Enum.TextXAlignment.Left)
local stamp = label(totalBox, 0.58, 0.1, 0.4, 0.8, GOLD_TEXT, Enum.TextXAlignment.Right)
local stampScale = Instance.new("UIScale")
stampScale.Parent = stamp

-- fila
local queueBox = Instance.new("Frame")
queueBox.BackgroundColor3 = CARD
queueBox.BackgroundTransparency = 0
queueBox.Position = UDim2.fromScale(0.54, 0.705)
queueBox.Size = UDim2.fromScale(0.42, 0.14)
queueBox.Parent = gui
corner(queueBox, 0.08)
stroke(queueBox, LINE, 2)
queueBox.ZIndex = 2
shadow(queueBox)
local queueTitle = label(queueBox, 0.06, 0.04, 0.88, 0.16, PINK, Enum.TextXAlignment.Left)
local queueLines = {}
for i = 1, 5 do
	local l = label(queueBox, 0.06, 0.22 + (i - 1) * 0.15, 0.88, 0.13, INK, Enum.TextXAlignment.Left)
	l.TextStrokeTransparency = 1
	queueLines[i] = l
end

-- avisos (HTTP desligado, programa fechado...)
-- fica na coluna do avatar, sem cobrir as peças
local statusLabel = label(gui, 0.04, 0.46, 0.44, 0.06, Color3.fromRGB(220, 38, 38))

----------------------------------------------------------------------------------
-- DADOS
----------------------------------------------------------------------------------
local folder = ReplicatedStorage:WaitForChild("Avaliador", 60)
local showValue = folder:WaitForChild("Show")
local queueValue = folder:WaitForChild("Queue")
local rankingValue = folder:WaitForChild("Ranking")
local statusValue = folder:WaitForChild("Status")

local function decode(v)
	if v == "" then
		return nil
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, v)
	return ok and data or nil
end

local function resetTile(t, visible)
	t.frame.Visible = visible
	t.stroke.Color = LINE
	t.img.Image = ""
	t.q.Visible = true
	t.name.Text = ""
	t.tag.Text = ""
	t.price.Text = ""
	t.scale.Scale = 1
end

local function fillTile(t, item)
	t.img.Image = ("rbxthumb://type=%s&id=%d&w=150&h=150"):format(item.thumb == "Bundle" and "BundleThumbnail" or "Asset", item.id)
	t.q.Visible = false
	t.name.Text = item.name or ""
	local k = KIND[item.kind]
	t.tag.Text = k and k.text or ""
	t.tag.TextColor3 = k and k.color or MUTED
	t.price.Text = (item.value or 0) > 0 and short(item.value) or "0"
	t.price.TextColor3 = (item.value or 0) > 0 and GREEN or MUTED
	t.stroke.Color = item.kind == "limited" and GOLD or LINE
	t.scale.Scale = 0.6
	TweenService:Create(t.scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function idleScreen()
	title.Text = "QUANTO VALE SEU OUTFIT?"
	title.TextColor3 = INK
	subtitle.Text = "Comente !rbx SEUNICK pra ser avaliado • 🌹 fura a fila"
	idleHint.Visible = true
	for _, t in ipairs(tiles) do
		resetTile(t, true)
	end
	extraLabel.Text = ""
	totalText.Text = "???"
	totalText.TextColor3 = INK
	stamp.Text = ""
	totalStroke.Color = LINE
end

local showToken = 0
local function runShow(show)
	showToken += 1
	local token = showToken
	if not show then
		idleScreen()
		return
	end
	local timing = show.timing or {}
	local enter = timing.enter or 2.5
	local perItem = timing.perItem or 0.7
	local countS = timing.count or 2.5
	local items = show.items or {}

	idleHint.Visible = false
	local name = show.displayName and show.displayName ~= show.robloxName and (show.displayName .. " (@" .. show.robloxName .. ")") or ("@" .. tostring(show.robloxName))
	title.Text = name
	title.TextColor3 = INK
	subtitle.Text = (show.priority and "🌹 " or "") .. "pedido por " .. tostring(show.tiktokNick)
	for i, t in ipairs(tiles) do
		resetTile(t, i <= math.max(#items, 1))
	end
	if #items == 0 then
		tiles[1].name.Text = "nenhuma peça"
	end
	extraLabel.Text = ""
	totalText.Text = "0"
	totalText.TextColor3 = INK
	stamp.Text = ""
	totalStroke.Color = LINE

	-- se a tela conectou no meio da avaliação, começa de onde está
	local function waitUntil(t)
		local now = workspace:GetServerTimeNow() - (show.start or workspace:GetServerTimeNow())
		if t > now then
			task.wait(t - now)
		end
		return token == showToken
	end

	task.spawn(function()
		local sum = 0
		for i, item in ipairs(items) do
			if not waitUntil(enter + (i - 1) * perItem) then
				return
			end
			fillTile(tiles[i], item)
			sum += item.value or 0
			totalText.Text = fmt(sum)
		end
		if (show.extra or 0) > 0 then
			extraLabel.Text = ("+%d peças baratas"):format(show.extra)
		end
		-- contagem final até o total (inclui as peças que não couberam)
		local countStart = enter + #items * perItem
		if not waitUntil(countStart) then
			return
		end
		local from, to = sum, show.total or sum
		local t0 = os.clock()
		while token == showToken do
			local p = math.min((os.clock() - t0) / countS, 1)
			local ease = 1 - (1 - p) ^ 3
			totalText.Text = fmt(from + (to - from) * ease) .. " robux"
			if p >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
		if token ~= showToken then
			return
		end
		stamp.Text = (show.tierIcon or "") .. " " .. (show.tier or "")
		stamp.TextColor3 = show.big and GOLD_TEXT or INK
		totalText.TextColor3 = show.big and GOLD_TEXT or GREEN
		totalStroke.Color = show.big and GOLD or LINE
		stampScale.Scale = 2.2
		TweenService:Create(stampScale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		if show.newFirst then
			title.Text = "👑 NOVO MAIS CARO DA LIVE!"
			title.TextColor3 = GOLD_TEXT
		end
	end)
end

local function renderQueue()
	local q = decode(queueValue.Value) or { count = 0, next = {} }
	local nextList = q.next or {}
	queueTitle.Text = ("PRÓXIMOS (%d)"):format(q.count or 0)
	for i, l in ipairs(queueLines) do
		local n = nextList[i]
		if n then
			l.Text = ("%d. %s%s"):format(i, n.priority and "🌹 " or "", tostring(n.robloxName))
			l.TextColor3 = n.priority and PINK or INK
		elseif i == 1 then
			l.Text = "fila vazia: !rbx SEUNICK"
			l.TextColor3 = MUTED
		else
			l.Text = ""
		end
	end
end

local function renderRanking()
	local top = decode(rankingValue.Value) or {}
	local first = top[1]
	rankLine.Text = first and ("👑 Mais caro da live: %s • %s robux"):format(tostring(first.robloxName), fmt(first.total)) or "👑 Ninguém avaliado ainda: seja o primeiro!"
end

local function renderStatus()
	statusLabel.Text = statusValue.Value
	statusLabel.Visible = statusValue.Value ~= ""
end

showValue.Changed:Connect(function()
	runShow(decode(showValue.Value))
end)
queueValue.Changed:Connect(renderQueue)
rankingValue.Changed:Connect(renderRanking)
statusValue.Changed:Connect(renderStatus)

runShow(decode(showValue.Value))
renderQueue()
renderRanking()
renderStatus()
