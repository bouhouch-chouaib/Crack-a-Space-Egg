-- Stands du vaisseau (Ship.Shops, construits par tools/build-shops.lua) : un peu de vie.
-- - L'icône holographique au-dessus de chaque stand flotte et tourne doucement.
-- - Chaque vendeur astronaute (tag « ShopVendor ») respire en boucle ; quand le joueur arrive à moins
--   de WAVE_RANGE studs, il lui fait coucou (une fois, puis de nouveau s'il revient plus tard).
-- - Marcher sur le tapis (« Mat ») devant un stand ouvre directement son menu, sans touche à appuyer :
--   ITEMS = atelier des foreuses, SELL = fenêtre des créatures en mode vente (7 déc. : plus de stand STORE, la
--   boutique s'ouvre par son bouton) ; à sa place, la boîte aux lettres (fenêtre de retours, FeedbackUI.client) et
--   le cercle JOIN GROUP devant le coffre du groupe (GroupChest.client).
--   Il faut quitter le tapis pour qu'il puisse se rouvrir (on peut donc fermer la fenêtre en restant
--   dessus). Le bouton rouge de la soufflerie s'enfonce sous le pied, et devant le panneau de la base (PenSign, qui
--   remplace le bouton d'agrandissement le 1er déc.) on est aussi « dessus » ; la fenêtre ne s'ouvre que si on
--   appuie (E, X à la manette, ou le bouton UPGRADE à l'écran) : marcher dessus ne suffit plus (26 nov.).
--   3 déc. : devant le panneau de sa base, appuyer achète directement l'agrandissement (PenUI.client, qui dessine
--   aussi le panneau : places et bouton UPGRADE).
--   3 déc. : le bouton de la soufflerie passe du rouge au vert quand on peut payer la soufflerie suivante.
--   En quittant le tapis, ses fenêtres se ferment toutes seules.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ContextActionService = game:GetService("ContextActionService")
local UIKit = require(script.Parent:WaitForChild("UIKit"))
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))
local Device = require(script.Parent:WaitForChild("Device"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Format = require(game:GetService("ReplicatedStorage").Shared:WaitForChild("Format"))
local Icons = require(game:GetService("ReplicatedStorage").Shared:WaitForChild("Icons"))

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
local OPEN = { Store = "Store", Items = "DrillShop", Sell = "Creatures", Mail = "Feedback", Group = "GroupChest" } -- attribut Shop du stand -> fenêtre
-- mode imposé à l'ouverture : le stand SELL ouvre les créatures en mode vente
local MODE = { Creatures = "sell" }
-- fenêtres fermées en quittant le tapis (noms des UIKit.window)
local CLOSE = { Store = { "Store" }, DrillShop = { "DrillShop" }, Creatures = { "CreaturesWindow" }, Feedback = { "Feedback" }, GroupChest = { "GroupChest" }, MachineUp = { "MachineUp" }, TunnelUp = { "TunnelUp" }, PenUp = { "PenUp" } }
local MAT_MARGIN = 1 -- studs autour du tapis qui comptent encore
-- press : bouton rouge de sa base (il faut appuyer pour ouvrir, marcher dessus ne suffit pas)
-- maxed : bouton d'amélioration déjà au dernier niveau (10 déc.) : il ne réagit plus
type Mat = { part: BasePart, window: string, on: boolean, radius: number?, home: CFrame?, press: boolean?, maxed: (() -> boolean)? }
local mats: { Mat } = {}
task.spawn(function()
	local shops = workspace:WaitForChild("Ship"):WaitForChild("Shops", 30)
	if not shops then
		return
	end
	local stands = shops:GetChildren()
	-- boîte aux lettres et coffre du groupe (7 déc., tools/build-mailbox.lua et tools/build-group-chest.lua)
	for _, name in ipairs({ "Mailbox", "GroupChest" }) do
		local extra = workspace.Ship:WaitForChild(name, 10)
		if extra then
			table.insert(stands, extra)
		end
	end
	for _, stand in ipairs(stands) do
		local window = OPEN[stand:GetAttribute("Shop") or ""]
		local mat = stand:FindFirstChild("Mat")
		if window and mat and mat:IsA("BasePart") then
			table.insert(mats, { part = mat, window = window, on = false })
		end
	end
end)

-- boutons rouges de sa propre base
task.spawn(function()
	while not player:GetAttribute("Base") do
		task.wait(0.5)
	end
	local base = workspace:WaitForChild("Ship"):WaitForChild("Bases"):WaitForChild("Base" .. tostring(player:GetAttribute("Base")))
	for _, name in ipairs({ "TunnelButton", "PenSign" }) do
		local button = base:WaitForChild(name, 30)
		local top = button and button:FindFirstChild("RedTop")
		local pad = button and button:FindFirstChild("Pad")
		if button and top and top:IsA("BasePart") then
			local mat: Mat = { part = top, window = button:GetAttribute("Window"), on = false, radius = 3.2, home = top.CFrame, press = true }
			table.insert(mats, mat)
			if name == "TunnelButton" then
				-- 10 déc. : dernière soufflerie achetée : le bouton et son prix disparaissent (chez soi seulement)
				local function tunnelMaxed(): boolean
					return Config.Jetpack.Tunnels[((player:GetAttribute("TunnelTier") or 0) :: number) + 1] == nil
				end
				mat.maxed = tunnelMaxed
				-- vert quand on peut payer la soufflerie suivante, rouge sinon
				local RED, GREEN = top.Color, Color3.fromRGB(70, 210, 60)
				-- 5 déc. : son prix flotte au-dessus du bouton (« UPGRADE » / « BUY » et le montant), vert si on peut
				-- payer ; on le sait sans ouvrir la fenêtre, même quand de grandes créatures cachent le panneau du tube
				-- (accroché à un point au-dessus du bouton : le décalage d'un BillboardGui posé sur ce disque couché
				-- n'avait pas d'effet, le prix restait collé au sol)
				local anchor = Instance.new("Attachment")
				anchor.Name = "PriceAt"
				anchor.Parent = top
				anchor.WorldPosition = top.Position + Vector3.new(0, 5, 0)
				local price = Instance.new("BillboardGui")
				price.Name = "TunnelPrice"
				price.Adornee = anchor
				price.Size = UDim2.fromScale(12, 4.6)
				price.MaxDistance = 90
				price.LightInfluence = 0
				price.Parent = player:WaitForChild("PlayerGui")
				local head = UIKit.text({ Size = UDim2.fromScale(1, 0.45), Text = "", TextColor3 = Color3.new(1, 1, 1), Stroke = 2.5, Parent = price })
				local cost = UIKit.text({ Size = UDim2.fromScale(1, 0.55), Position = UDim2.fromScale(0, 0.45), Text = "", Stroke = 3, Parent = price })
				local function paint()
					local tier = (player:GetAttribute("TunnelTier") or 0) :: number
					local nextTunnel = Config.Jetpack.Tunnels[tier + 1]
					local can = nextTunnel ~= nil and ((player:GetAttribute("Credits") or 0) :: number) >= nextTunnel.Cost
					top.Color = if can then GREEN else RED
					if nextTunnel then
						Icons.Apply(head, if tier >= 1 then "{ArrowUp} UPGRADE" else "{WindTunnel} BUY")
						cost.Text = "$" .. Format.Short(nextTunnel.Cost)
						cost.TextColor3 = if can then Color3.fromRGB(120, 255, 120) else Color3.fromRGB(255, 110, 110)
					end
					local gone = tunnelMaxed()
					price.Enabled = not gone
					for _, d in ipairs(button:GetDescendants()) do
						if d:IsA("BasePart") then
							d.LocalTransparencyModifier = if gone then 1 else 0
							d.CanCollide = d:GetAttribute("Collide") ~= false and not gone
						elseif d:IsA("Decal") or d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
							if d:IsA("Decal") then
								d.Transparency = if gone then 1 else (d:GetAttribute("BaseAlpha") or 0) :: number
							else
								(d :: any).Enabled = not gone
							end
						end
					end
				end
				for _, d in ipairs(button:GetDescendants()) do
					if d:IsA("BasePart") then
						d:SetAttribute("Collide", d.CanCollide)
					elseif d:IsA("Decal") then
						d:SetAttribute("BaseAlpha", d.Transparency)
					end
				end
				paint()
				player:GetAttributeChangedSignal("Credits"):Connect(paint)
				player:GetAttributeChangedSignal("TunnelTier"):Connect(paint)
			end
		elseif button and pad and pad:IsA("BasePart") then
			-- devant le panneau : rien ne s'enfonce ; base au dernier niveau : plus d'invite UPGRADE (10 déc.)
			table.insert(mats, { part = pad, window = button:GetAttribute("Window"), on = false, radius = 4.5, press = true, maxed = function()
				return Config.Pen.Levels[math.max(1, ((player:GetAttribute("PenLevel") or 1) :: number)) + 1] == nil
			end })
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
	return if kind == "Touch" then "UPGRADE" elseif kind == "Gamepad" then Device.PadName(Enum.KeyCode.ButtonX) .. "  UPGRADE" else "[E]  UPGRADE"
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
		local on = alive and not (m.maxed and m.maxed()) and onMat(m, hrp.Position)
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
