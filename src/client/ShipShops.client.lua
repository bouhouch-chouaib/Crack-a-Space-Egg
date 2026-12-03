-- Stands du vaisseau (Ship.Shops, construits par tools/build-shops.lua) : un peu de vie.
-- - L'icône holographique au-dessus de chaque stand flotte et tourne doucement.
-- - Chaque vendeur astronaute (tag « ShopVendor ») respire en boucle ; quand le joueur arrive à moins
--   de WAVE_RANGE studs, il lui fait coucou (une fois, puis de nouveau s'il revient plus tard).
-- - Marcher sur le tapis (« Mat ») devant un stand ouvre directement son menu, sans touche à appuyer :
--   STORE = boutique Robux, ITEMS = atelier des foreuses, SELL = fenêtre des créatures en mode vente.
--   Il faut quitter le tapis pour qu'il puisse se rouvrir (on peut donc fermer la fenêtre en restant
--   dessus). Le bouton rouge de la soufflerie s'enfonce sous le pied, et devant le panneau de la base (PenSign, qui
--   remplace le bouton d'agrandissement le 1er déc.) on est aussi « dessus » ; la fenêtre ne s'ouvre que si on
--   appuie (E, X à la manette, ou le bouton UPGRADE à l'écran) : marcher dessus ne suffit plus (26 nov.).
--   3 déc. : devant le panneau de sa base, appuyer achète directement l'agrandissement (PenUI.client, qui dessine
--   aussi le panneau : places et bouton UPGRADE) ; la petite planche INCUBATOR, sous ce panneau, ouvre
--   les améliorations de l'incubateur et se clique aussi directement.
--   En quittant le tapis, ses fenêtres se ferment toutes seules.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ContextActionService = game:GetService("ContextActionService")
local UIKit = require(script.Parent:WaitForChild("UIKit"))
local Device = require(script.Parent:WaitForChild("Device"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local player = Players.LocalPlayer
local IDLE = "rbxassetid://507766388" -- animations R15 de base de Roblox
local WAVE = "rbxassetid://507770239"
local WAVE_RANGE = 22
local WAVE_AGAIN = 12 -- secondes avant de pouvoir refaire coucou

type Vendor = { model: Model, root: BasePart, wave: AnimationTrack?, near: boolean, lastWave: number }
local vendors: { [Model]: Vendor } = {}

local function load(hum: Humanoid, id: string, looped: boolean, priority: Enum.AnimationPriority): AnimationTrack?
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = hum
	local anim = Instance.new("Animation")
	anim.AnimationId = id
	local ok, track = pcall(animator.LoadAnimation, animator, anim)
	if not ok then
		return nil
	end
	track.Looped = looped
	track.Priority = priority
	return track
end

local function track(m: Instance)
	if not m:IsA("Model") or vendors[m] then
		return
	end
	local hum = m:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = m:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not hum or not root then
		return
	end
	local idle = load(hum, IDLE, true, Enum.AnimationPriority.Idle)
	if idle then
		idle:Play(0.3, 1, 0.9 + math.random() * 0.2)
	end
	vendors[m] = { model = m, root = root, wave = load(hum, WAVE, false, Enum.AnimationPriority.Action), near = false, lastWave = -100 }
end

CollectionService:GetInstanceAddedSignal("ShopVendor"):Connect(track)
CollectionService:GetInstanceRemovedSignal("ShopVendor"):Connect(function(m)
	vendors[m :: Model] = nil
end)
for _, m in ipairs(CollectionService:GetTagged("ShopVendor")) do
	task.spawn(track, m)
end

-- TAPIS DES STANDS : fenêtre ouverte en marchant dessus ----------------------------------------
local OPEN = { Store = "Store", Items = "DrillShop", Sell = "Creatures" } -- attribut Shop du stand -> fenêtre
-- mode imposé à l'ouverture : le stand SELL ouvre les créatures en mode vente
local MODE = { Creatures = "sell" }
-- fenêtres fermées en quittant le tapis (noms des UIKit.window)
local CLOSE = { Store = { "Store" }, DrillShop = { "DrillShop" }, Creatures = { "CreaturesWindow" }, MachineUp = { "MachineUp" }, TunnelUp = { "TunnelUp" }, PenUp = { "PenUp" } }
local MAT_MARGIN = 1 -- studs autour du tapis qui comptent encore
-- press : bouton rouge de sa base (il faut appuyer pour ouvrir, marcher dessus ne suffit pas)
type Mat = { part: BasePart, window: string, on: boolean, radius: number?, home: CFrame?, press: boolean? }
local mats: { Mat } = {}
task.spawn(function()
	local shops = workspace:WaitForChild("Ship"):WaitForChild("Shops", 30)
	if not shops then
		return
	end
	local stands = shops:GetChildren()
	for _, stand in ipairs(stands) do
		local window = OPEN[stand:GetAttribute("Shop") or ""]
		local mat = stand:FindFirstChild("Mat")
		if window and mat and mat:IsA("BasePart") then
			table.insert(mats, { part = mat, window = window, on = false })
		end
	end
end)

-- Le bouton dessiné sur le panneau INCUBATOR de sa base devient cliquable : un bouton invisible posé par-dessus,
-- dans PlayerGui (un bouton d'un SurfaceGui du monde ne reçoit pas les clics). Le panneau de la base, lui, est
-- dessiné et rendu cliquable par PenUI.client.
local function signButton(sign: Instance)
	local board = sign:FindFirstChild("SignBoard")
	if not board or not board:IsA("BasePart") then
		return
	end
	local sg = UIKit.new("SurfaceGui", {
		Name = "IncubatorSignClick",
		Adornee = board,
		Face = Enum.NormalId.Back,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 40,
		MaxDistance = 60,
		ResetOnSpawn = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local click = UIKit.new("TextButton", { Name = "Open", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", Parent = sg })
	click.MouseButton1Click:Connect(function()
		Sfx.Play("Open")
		UIKit.Open:Fire(sign:GetAttribute("Window"))
	end)
end

-- boutons rouges de sa propre base
task.spawn(function()
	while not player:GetAttribute("Base") do
		task.wait(0.5)
	end
	local base = workspace:WaitForChild("Ship"):WaitForChild("Bases"):WaitForChild("Base" .. tostring(player:GetAttribute("Base")))
	for _, name in ipairs({ "TunnelButton", "PenSign", "IncubatorSign" }) do
		local button = base:WaitForChild(name, 30)
		local top = button and button:FindFirstChild("RedTop")
		local pad = button and button:FindFirstChild("Pad")
		if button and top and top:IsA("BasePart") then
			table.insert(mats, { part = top, window = button:GetAttribute("Window"), on = false, radius = 3.2, home = top.CFrame, press = true })
		elseif button and pad and pad:IsA("BasePart") then
			-- devant le panneau : rien ne s'enfonce
			table.insert(mats, { part = pad, window = button:GetAttribute("Window"), on = false, radius = button:GetAttribute("PadRadius") or 4.5, press = true })
			if name == "IncubatorSign" then
				signButton(button)
			end
		end
	end
end)

-- BOUTONS ROUGES : debout dessus, un bouton « UPGRADE » apparaît à l'écran ; E (X à la manette) ou un
-- toucher ouvre la fenêtre. Tant qu'on est sur un bouton, la touche E n'active pas la machine à côté.
local hintGui = UIKit.new("ScreenGui", { Name = "ButtonHint", ResetOnSpawn = false, DisplayOrder = 4, Parent = player:WaitForChild("PlayerGui") })
local hint, hintText = UIKit.priceButton({ parent = hintGui, text = "", size = UDim2.fromOffset(230, 56), position = UDim2.new(0.5, -115, 0.58, 0) })
hint.Name = "Upgrade"
hint.Visible = false
hintText.TextSize = 27
UIKit.autoScale(hint)
local pressMat: Mat? = nil
local mutedPrompt: ProximityPrompt? = nil
local function hintLabel(): string
	local kind = Device.Kind()
	local what = if pressMat and pressMat.window == "MachineUp" then "INCUBATOR" else "UPGRADE"
	return if kind == "Touch" then what elseif kind == "Gamepad" then Device.PadName(Enum.KeyCode.ButtonX) .. "  " .. what else "[E]  " .. what
end

local function press()
	local m = pressMat
	if m then
		Sfx.Play("Open")
		UIKit.Open:Fire(m.window)
	end
end
hint.MouseButton1Click:Connect(press)
Device.Changed:Connect(function()
	hintText.Text = hintLabel()
end)

local function setPress(m: Mat?)
	pressMat = m
	player:SetAttribute("OnButton", if m then m.window else nil) -- lu par le guide (Guide.client)
	if mutedPrompt then
		if mutedPrompt.Parent then
			mutedPrompt.Enabled = true
		end
		mutedPrompt = nil
	end
	if m then
		hintText.Text = hintLabel()
		hint.Visible = true
		UIKit.popIn(hint)
		ContextActionService:BindActionAtPriority("BaseButton", function(_, state)
			if state == Enum.UserInputState.Begin then
				press()
			end
			return Enum.ContextActionResult.Sink
		end, false, 3000, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
		-- la machine à dérocher utilise la même touche : son invite se tait le temps qu'on est sur le bouton
		local base = m.part:FindFirstAncestorWhichIsA("Model")
		base = base and base.Parent
		local prompt = base and base:FindFirstChild("DerockPrompt", true)
		if prompt and prompt:IsA("ProximityPrompt") and prompt.Enabled then
			prompt.Enabled = false
			mutedPrompt = prompt
		end
	else
		hint.Visible = false
		ContextActionService:UnbindAction("BaseButton")
	end
end

local function onMat(m: Mat, pos: Vector3): boolean
	local mat = m.part
	if m.radius then
		local d = Vector2.new(pos.X - mat.Position.X, pos.Z - mat.Position.Z).Magnitude
		return d <= m.radius and pos.Y > mat.Position.Y - 1 and pos.Y < mat.Position.Y + 7
	end
	local p = mat.CFrame:PointToObjectSpace(pos)
	return math.abs(p.X) <= mat.Size.X / 2 + MAT_MARGIN and math.abs(p.Z) <= mat.Size.Z / 2 + MAT_MARGIN and p.Y > -1 and p.Y < 7
end

-- icônes holographiques
local holos: { { part: BasePart, base: CFrame, phase: number } } = {}
task.spawn(function()
	local shops = workspace:WaitForChild("Ship"):WaitForChild("Shops", 30)
	if not shops then
		return
	end
	local function add(d: Instance)
		if d:IsA("BasePart") and d.Name == "Holo" then
			table.insert(holos, { part = d, base = d.CFrame, phase = #holos * 1.3 })
		end
	end
	for _, d in ipairs(shops:GetDescendants()) do
		add(d)
	end
	shops.DescendantAdded:Connect(add)
end)

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for _, h in ipairs(holos) do
		if h.part.Parent then
			h.part.CFrame = h.base * CFrame.new(0, math.sin(t * 1.6 + h.phase) * 0.8, 0)
			local bb = h.part:FindFirstChildOfClass("BillboardGui")
			local img = bb and bb:FindFirstChildOfClass("ImageLabel")
			if img then
				img.Rotation = math.sin(t * 1.2 + h.phase) * 8
			end
		end
	end
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	local alive = hum ~= nil and hum.Health > 0
	for _, m in ipairs(mats) do
		local on = alive and onMat(m, hrp.Position)
		if m.home and on ~= m.on then
			m.part.CFrame = if on then m.home - Vector3.new(0, 0.28, 0) else m.home -- le bouton s'enfonce
		end
		if on and not m.on then
			if m.press then
				setPress(m) -- bouton rouge : on attend l'appui
			else
				Sfx.Play("Open")
				UIKit.Open:Fire(m.window, MODE[m.window] or player:GetAttribute("ShopTab"))
				player:SetAttribute("ShopTab", nil)
			end
		elseif m.on and not on then
			if pressMat == m then
				setPress(nil)
			end
			for _, name in ipairs(CLOSE[m.window] or {}) do
				local w = UIKit.Windows[name]
				if w and w.isOpen() then
					w.close()
				end
			end
		end
		m.on = on
	end
	-- le bouton UPGRADE se cache tant que sa fenêtre est ouverte
	if pressMat then
		local w = UIKit.Windows[pressMat.window]
		hint.Visible = not (w and w.isOpen())
	end
	for _, v in pairs(vendors) do
		local near = (v.root.Position - hrp.Position).Magnitude < WAVE_RANGE
		if near and not v.near and t - v.lastWave > WAVE_AGAIN and v.wave then
			v.lastWave = t
			v.wave:Play(0.2)
		end
		v.near = near
	end
end)
