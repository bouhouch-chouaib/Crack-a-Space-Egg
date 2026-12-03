-- La base du joueur : son panneau d'agrandissement, l'animation quand elle grandit, et le skin arc-en-ciel.
-- 3 déc. (demande de Chouaib) : plus de fenêtre BIGGER BASE ni de fenêtre BASE SKINS.
--   - Le panneau devant l'enclos de sa base montre les places (maintenant -> après) et un bouton UPGRADE avec le
--     prix, gris sans l'argent, vert avec. Un clic dessus, ou E devant lui (ShipShops.client envoie « PenUp »),
--     achète directement. Le serveur décide (PenService, Remotes.PenUp).
--   - Quand une base grandit (attribut PenLevel, chez tous les joueurs) : le sol s'étire jusqu'à sa nouvelle
--     taille et la barrière neuve, au skin du nouveau niveau (Config.PenSkin), surgit pièce par pièce depuis
--     l'entrée, avec des étincelles sur les poteaux.
--   - Skin arc-en-ciel (derniers niveaux) : les couleurs défilent, sur les bases de tout le serveur.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Format = require(ReplicatedStorage.Shared:WaitForChild("Format"))
local BaseSkin = require(ReplicatedStorage.Shared:WaitForChild("BaseSkin"))
local PenBuilder = require(ReplicatedStorage.Shared:WaitForChild("PenBuilder"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local player = Players.LocalPlayer
local new = UIKit.new
local LEVELS = Config.Pen.Levels
local GREEN = Color3.fromRGB(150, 240, 110)

local bases = workspace:WaitForChild("Ship"):WaitForChild("Bases")

-- AGRANDISSEMENT : le sol s'étire, la barrière surgit -------------------------------------------------
local function sparkle(at: Vector3, color: Color3)
	local a = Instance.new("Attachment")
	a.WorldPosition = at
	a.Parent = workspace.Terrain
	local e = Instance.new("ParticleEmitter")
	e.Texture = UIKit.Art.FxSparkle
	e.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.25, 1.1), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.35, 0.6)
	e.Speed = NumberRange.new(5, 11)
	e.SpreadAngle = Vector2.new(180, 180)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Enabled = false
	e.Parent = a
	e:Emit(6)
	task.delay(0.8, function()
		a:Destroy()
	end)
end

local function grow(base: Instance, from: number, to: number)
	local floor = base:FindFirstChild("Floor")
	local walls = base:FindFirstChild("Walls")
	local origin = PenBuilder.Origin(base)
	if not floor or not floor:IsA("BasePart") or not walls or not origin then
		return
	end
	RunService.Heartbeat:Wait() -- le temps que les pièces de la barrière neuve arrivent
	local T = Config.Pen.GrowTime
	-- le sol repart de son ancienne taille
	local goalSize, goalCF = floor.Size, floor.CFrame
	local old = Config.PenLevel(from)
	floor.Size = Vector3.new(old.Size.X, goalSize.Y, old.Size.Y)
	floor.CFrame = origin * CFrame.new(PenBuilder.Center(base, from))
	UIKit.tween(floor, T, { Size = goalSize, CFrame = goalCF }, Enum.EasingStyle.Back)
	task.delay(T + 0.05, function()
		-- la base a encore changé entre-temps (joueur parti) : on se recale sur son niveau du moment
		local now = (base:GetAttribute("PenLevel") or 1) :: number
		if now ~= to and floor.Parent then
			local def = Config.PenLevel(now)
			floor.Size = Vector3.new(def.Size.X, floor.Size.Y, def.Size.Y)
			floor.CFrame = origin * CFrame.new(PenBuilder.Center(base, now))
		end
	end)
	-- la barrière : chaque pièce part minuscule et surgit, de l'entrée vers le fond
	local front = (goalCF * CFrame.new(0, 0, goalSize.Z / 2)).Position
	local pieces: { BasePart } = {}
	local far = 1
	for _, p in ipairs(walls:GetDescendants()) do
		if p:IsA("BasePart") then
			table.insert(pieces, p)
			far = math.max(far, (p.Position - front).Magnitude)
		end
	end
	local trim = Config.BaseSkin(Config.PenSkin(to)).Trim or GREEN
	for _, p in ipairs(pieces) do
		local size, cf = p.Size, p.CFrame
		local wait = T * 0.4 + (p.Position - front).Magnitude / far * T
		p.Size = size * 0.05
		p.CFrame = cf - Vector3.new(0, 1.2, 0)
		task.delay(wait, function()
			if p.Parent then
				UIKit.tween(p, 0.28, { Size = size, CFrame = cf }, Enum.EasingStyle.Back)
				if p.Name == "Post" then
					sparkle(cf.Position + Vector3.new(0, size.Y / 2, 0), trim)
				end
			end
		end)
	end
end

local shown: { [Instance]: number } = {}
local function watch(base: Instance)
	shown[base] = (base:GetAttribute("PenLevel") or 1) :: number
	base:GetAttributeChangedSignal("PenLevel"):Connect(function()
		local to = (base:GetAttribute("PenLevel") or 1) :: number
		local from = shown[base] or to
		shown[base] = to
		if to > from then
			task.spawn(grow, base, from, to)
		end
	end)
end
for _, base in ipairs(bases:GetChildren()) do
	watch(base)
end
bases.ChildAdded:Connect(watch)

-- ARC-EN-CIEL : les bases de tout le serveur ---------------------------------------------------------------
local rainbowKey: string? = nil
for _, s in ipairs(Config.BaseSkins) do
	if s.Rainbow then
		rainbowKey = s.Key
	end
end
local TICK = 0.1
local wasRainbow: { [Instance]: boolean } = {}
local last = 0
RunService.RenderStepped:Connect(function()
	local t = os.clock()
	if t - last < TICK then
		return
	end
	last = t
	for _, base in ipairs(bases:GetChildren()) do
		local skin = base:GetAttribute("Skin")
		if skin == rainbowKey then
			wasRainbow[base] = true
			BaseSkin.Rainbow(base, t)
		elseif wasRainbow[base] then
			-- le serveur peut ne rien renvoyer si sa couleur n'a pas changé : on repeint nous-mêmes
			wasRainbow[base] = nil
			BaseSkin.Apply(base, skin)
		end
	end
end)

-- PANNEAU DE SA BASE : places et bouton UPGRADE ----------------------------------------------------------------
local function level(): number
	return math.clamp((player:GetAttribute("PenLevel") or 1) :: number, 1, #LEVELS)
end
local function credits(): number
	return (player:GetAttribute("Credits") or 0) :: number
end
local function nextCost(): number?
	if not LEVELS[level() + 1] then
		return nil
	end
	-- le prix suit l'anneau le plus loin débloqué (Config.PenCost)
	return Config.PenCost(level() + 1, (player:GetAttribute("Ring") or 1) :: number)
end

local button: TextButton? = nil
local busy = false
local function buy()
	local cost = nextCost()
	if busy or not cost then
		return
	end
	if credits() < cost then
		Sfx.Play("Error")
		if button then
			UIKit.shake(button)
		end
		UIKit.toast("Not enough $!", "bad")
		return
	end
	busy = true
	local ok, res = pcall(function()
		return Remotes:WaitForChild("PenUp"):InvokeServer("buy")
	end)
	busy = false
	if ok and type(res) == "table" and res.ok then
		Sfx.Play("Buy")
		if button then
			UIKit.burst(button, UDim2.fromScale(0.5, 0.5), GREEN)
		end
	else
		Sfx.Play("Error")
	end
end

local function label(parent: Instance, x: number, y: number, w: number, h: number, size: number, color: Color3?): TextLabel
	local t = UIKit.text({ Size = UDim2.fromOffset(w, h), Position = UDim2.fromOffset(x, y), Text = "", TextColor3 = color or Color3.new(1, 1, 1), Stroke = 3, Parent = parent })
	new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 10, Parent = t })
	return t
end

task.spawn(function()
	while not player:GetAttribute("Base") do
		task.wait(0.5)
	end
	local base = bases:WaitForChild("Base" .. tostring(player:GetAttribute("Base")))
	local sign = base:WaitForChild("PenSign", 30)
	local board = sign and sign:WaitForChild("SignBoard", 10)
	if not board or not board:IsA("BasePart") then
		return
	end
	-- le dessin fixe du panneau (un bouton UPGRADE, tools/build-yard.lua) laisse la place au nôtre
	local drawn = board:FindFirstChild("Sign")
	if drawn and drawn:IsA("SurfaceGui") then
		drawn.Enabled = false
	end
	-- dans PlayerGui : un bouton d'un SurfaceGui du monde ne reçoit pas les clics
	local PX = 50
	local sg = new("SurfaceGui", {
		Name = "PenSign",
		Adornee = board,
		Face = Enum.NormalId.Back, -- vers la cour
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = PX,
		LightInfluence = 0,
		MaxDistance = 70,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ResetOnSpawn = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	-- entre les deux poteaux, qui cachent les bords de la planche
	local W, H = 300, math.floor(board.Size.Y * PX) - 10
	local area = new("Frame", { Name = "Area", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, Parent = sg })
	-- « 5 -> 6 SLOTS »
	local nowText = label(area, 0, 0, 66, 58, 54)
	local arrow = UIKit.icon("ArrowUp", { Size = UDim2.fromOffset(40, 40), Position = UDim2.fromOffset(68, 9), Rotation = 90, Parent = area })
	local nextText = label(area, 110, 0, 66, 58, 54, GREEN)
	local slotsText = label(area, 178, 6, W - 178, 48, 38)
	slotsText.Text = "SLOTS"
	local b, text, grad = UIKit.priceButton({ parent = area, text = "", size = UDim2.fromOffset(W, H - 64), position = UDim2.fromOffset(0, 62) })
	b.Name = "Upgrade"
	text.TextSize = 36
	button = b
	b.MouseButton1Click:Connect(buy)

	local function refresh()
		local lv = level()
		local cur, nextDef = LEVELS[lv], LEVELS[lv + 1]
		-- places réelles (passe +5 compris) ; au niveau suivant : la différence entre les deux niveaux en plus
		local slots = (player:GetAttribute("BaseSlots") or (Config.Hatch.Slots + cur.Slots)) :: number
		local cost = nextCost()
		if nextDef and cost then
			nowText.Text = tostring(slots)
			nextText.Text = tostring(slots + nextDef.Slots - cur.Slots)
			arrow.Visible, nextText.Visible = true, true
			text.Text = "UPGRADE $" .. Format.Short(cost)
			UIKit.recolor(grad, if credits() >= cost then "Green" else "Grey")
		else
			-- dernier niveau : plus rien à acheter
			nowText.Text = tostring(slots)
			arrow.Visible, nextText.Visible = false, false
			text.Text = "MAX"
			UIKit.recolor(grad, "Gold")
		end
	end
	refresh()
	player.AttributeChanged:Connect(function(name)
		if name == "Credits" or name == "PenLevel" or name == "BaseSlots" or name == "Ring" then
			refresh()
		end
	end)
end)

-- E (ou le bouton de l'écran) devant le panneau : ShipShops.client demande « PenUp »
UIKit.Open.Event:Connect(function(what: string)
	if what == "PenUp" then
		buy()
	end
end)
