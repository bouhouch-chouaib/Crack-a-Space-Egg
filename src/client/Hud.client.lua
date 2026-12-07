-- HUD permanent (docs/Interfaces.md §1), dans le style des jeux d'œufs :
-- argent en énorme, colonne de gros boutons à pastilles, soute, minuteur d'événement, jauges.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Format = require(ReplicatedStorage.Shared:WaitForChild("Format"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))
local Device = require(script.Parent:WaitForChild("Device"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")

local new = UIKit.new
local player = Players.LocalPlayer

local gui = new("ScreenGui", {
	Name = "MainHUD",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = player:WaitForChild("PlayerGui"),
})

-- Un groupe par coin de l'écran, chacun à l'échelle de l'écran
local function group(name: string, anchor: Vector2, pos: UDim2, size: UDim2, factor: number?): Frame
	local f = new("Frame", { Name = name, AnchorPoint = anchor, Position = pos, Size = size, BackgroundTransparency = 1, Parent = gui })
	UIKit.autoScale(f, factor)
	return f
end

-- STATS (en bas à gauche) : la Speed du jetpack au-dessus, l'argent en énorme dessous -------
-- 5 déc. : 20 % plus petit qu'avant, plus discret. 7 déc. : plus de barre du jetpack ici (moins de HUD) ; le
-- niveau a sa grande barre pendant l'entraînement (trainGroup plus bas). Plus d'argent par seconde ici non plus :
-- il est sur l'étoile au-dessus de chaque base (BaseStar.client) ; billet et argent plus petits.
local moneyGroup = group("Money", Vector2.new(0, 1), UDim2.new(0, 18, 1, -18), UDim2.fromOffset(420, 116), 0.8)
local speedIcon = UIKit.icon("Jetpack", { Size = UDim2.fromOffset(56, 56), Position = UDim2.fromOffset(26, -6), ZIndex = 2, Parent = moneyGroup })
local JET_COLOR = Color3.fromRGB(110, 235, 255)
local speedText = UIKit.text({
	Size = UDim2.fromOffset(300, 36),
	Position = UDim2.fromOffset(100, 2),
	Text = "0 Speed",
	TextColor3 = JET_COLOR,
	TextXAlignment = Enum.TextXAlignment.Left,
	Stroke = 3.5,
	Parent = moneyGroup,
})
local cashIcon = UIKit.icon("Cash", { Size = UDim2.fromOffset(76, 76), Position = UDim2.fromOffset(14, 44), ZIndex = 2, Parent = moneyGroup })
local moneyText = UIKit.text({
	Size = UDim2.fromOffset(300, 50),
	Position = UDim2.fromOffset(100, 56),
	Text = "$0",
	TextColor3 = UIKit.Money,
	TextXAlignment = Enum.TextXAlignment.Left,
	Stroke = 3.5,
	Parent = moneyGroup,
})

-- BARRE DE NIVEAU PENDANT L'ENTRAÎNEMENT (7 déc.) : en haut au centre, seulement dans la soufflerie (InTunnel),
-- plus grosse que celle du coin : « LEVEL 42 » et le chemin jusqu'au 43. Tout en haut de l'écran : plus bas, les
-- bulles « +XP » qui montent du joueur la cachaient.
local trainGroup = group("Training", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 10), UDim2.fromOffset(560, 92))
trainGroup.Visible = false
local trainText = UIKit.text({
	Size = UDim2.new(1, 0, 0, 44),
	Text = "LEVEL 1",
	TextColor3 = JET_COLOR,
	Stroke = 4.5,
	Parent = trainGroup,
})
local trainBar = UIKit.new("Frame", {
	Name = "LevelBar",
	Size = UDim2.new(1, 0, 0, 36),
	Position = UDim2.fromOffset(0, 52),
	BackgroundColor3 = Color3.fromRGB(25, 30, 48),
	Parent = trainGroup,
}, { UIKit.corner(), UIKit.stroke(3) })
local trainFill = UIKit.new("Frame", {
	Name = "Fill",
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Color3.new(1, 1, 1),
	Parent = trainBar,
}, { UIKit.corner(), UIKit.gradient(Color3.fromRGB(150, 245, 255), Color3.fromRGB(40, 150, 255)) })
-- XP faite dans ce niveau / XP du niveau, en blanc par-dessus la barre (7 déc.)
local trainXP = UIKit.text({
	Name = "XP",
	Size = UDim2.new(1, -20, 1, -8),
	Position = UDim2.fromOffset(10, 4),
	Text = "",
	TextColor3 = Color3.new(1, 1, 1),
	ZIndex = 3,
	Stroke = 3,
	Parent = trainBar,
})
local function refreshTraining()
	trainGroup.Visible = player:GetAttribute("InTunnel") == true
end
refreshTraining()

-- Montée de niveau : petit coup de zoom de la caméra et flash blanc très léger sur les bords de l'écran.
-- Un seul effet même si on passe plusieurs niveaux d'un coup, et pas plus d'un toutes les LEVEL_FX_GAP s
-- (dans les souffleries un niveau peut tomber chaque seconde). Pas de « +1 » (demande de Chouaib, 7 déc.).
local LEVEL_FX_GAP = 1.5
local LEVEL_ZOOM = 4 -- degrés de champ de vision (le x2 / x3 attrapé dans la soufflerie en fait 9)
local edges = {}
for _, side in ipairs({ 0, 1 }) do
	local edge = new("Frame", {
		Name = "LevelFlash",
		AnchorPoint = Vector2.new(side, 0),
		Position = UDim2.fromScale(side, 0),
		Size = UDim2.fromScale(0.22, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = 50,
		Parent = gui,
	})
	-- opaque côté bord, transparent vers le milieu de l'écran
	new("UIGradient", {
		Rotation = if side == 0 then 0 else 180,
		Transparency = NumberSequence.new(0, 1),
		Parent = edge,
	})
	table.insert(edges, edge)
end
local lastLevelFx = -math.huge
-- newJetpack : ce niveau apporte aussi un nouveau jetpack, dont le son (LevelUp, Audio.client) suffit
local function levelUpFx(newJetpack: boolean)
	if os.clock() - lastLevelFx < LEVEL_FX_GAP then
		return
	end
	lastLevelFx = os.clock()
	for _, edge in ipairs(edges) do
		edge.BackgroundTransparency = 0.55
		TweenService:Create(edge, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
	end
	-- petit son de montée (Config.Sounds.Sfx.LevelTick : l'air du nouveau jetpack, plus aigu et plus doux)
	if not newJetpack then
		Sfx.Play("LevelTick")
	end
	UIKit.bump(if trainGroup.Visible then trainBar else speedIcon, 0.12)
	-- pas pendant la présentation d'une créature (HatchCinema tient la caméra)
	if not player:GetAttribute("HatchCinema") then
		local cam = workspace.CurrentCamera
		local fov = cam.FieldOfView
		cam.FieldOfView = fov - LEVEL_ZOOM
		TweenService:Create(cam, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { FieldOfView = fov }):Play()
	end
end

-- Vitesse du jetpack : un chiffre « Speed » (l'XP totale du jetpack ; les monstres en demandent un
-- minimum) qui marche comme l'argent (19 nov.) : il grimpe sans arrêt, avec un « +X » à chaque gain.
-- 7 déc. : le NIVEAU est l'objectif (« LEVEL 42 », la barre repart de zéro à chaque niveau), toujours proche
-- alors qu'un nouveau jetpack est long à avoir ; sa barre ne se montre que pendant l'entraînement, mais chaque
-- montée de niveau a son effet partout. Le palier reste sur la jauge de droite et le nouveau jetpack garde sa
-- grosse fête (« NEW JETPACK! »).
local shownSpeed = -1
local shownJetTier = 0
local shownLevel = 0
local function speedLabel(n: number): string
	return Format.Short(n) .. " Speed"
end
local function refreshSpeed()
	local level = player:GetAttribute("JetLevel") or 1
	local speed = (player:GetAttribute("JetSpeed") or 0) :: number
	if speed ~= shownSpeed then
		if shownSpeed >= 0 and speed > shownSpeed then
			UIKit.flyText(moneyGroup, "+" .. Format.Short(speed - shownSpeed), UDim2.fromOffset(110, -10), JET_COLOR)
			UIKit.bump(speedIcon, 0.15)
		end
		UIKit.countTo(speedText, math.max(0, shownSpeed), speed, speedLabel, 0.6)
		shownSpeed = speed
	end
	-- niveau et progression dans ce niveau, tirés de l'XP totale
	local lv, into, need = Config.JetpackLevel(speed)
	local ratio = if need > 0 then math.clamp(into / need, 0, 1) else 1
	trainText.Text = ("LEVEL %d"):format(lv)
	trainXP.Text = ("%s / %s XP"):format(Format.Short(math.floor(into)), Format.Short(need))
	local i = Config.JetpackTier(level)
	if shownLevel > 0 and lv > shownLevel then
		-- la barre repart de zéro
		trainFill.Size = UDim2.fromScale(0, 1)
		levelUpFx(shownJetTier > 0 and i > shownJetTier)
	end
	shownLevel = lv
	TweenService:Create(trainFill, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(ratio, 1) }):Play()
	if shownJetTier > 0 and i > shownJetTier then
		UIKit.flyText(moneyGroup, "NEW JETPACK!", UDim2.fromOffset(110, -34), JET_COLOR)
		UIKit.bump(speedIcon, 0.35)
		UIKit.burst(moneyGroup, UDim2.fromOffset(52, 36), JET_COLOR)
	end
	shownJetTier = i
end

local shownMoney = 0
local function money(n: number): string
	return "$" .. Format.Short(n)
end
local function refreshMoney()
	local credits = player:GetAttribute("Credits") or 0
	if credits ~= shownMoney then
		-- « +$ » qui s'envole : seulement pour un vrai gain (vente, récompense…), pas pour l'argent que les
		-- créatures rapportent chaque seconde (il couvrait l'argent en permanence, 7 déc.)
		local perSecond = (player:GetAttribute("Income") or 0) :: number
		if credits > shownMoney and shownMoney > 0 and credits - shownMoney > perSecond * 3 then
			UIKit.flyText(moneyGroup, "+" .. money(credits - shownMoney), UDim2.fromOffset(110, 76))
			UIKit.bump(cashIcon, 0.2)
		end
		UIKit.countTo(moneyText, shownMoney, credits, money, 0.6)
		shownMoney = credits
	end
end

-- GROS BOUTONS (à gauche) : la boutique (améliorations, passes, potions, récompenses…
-- tout s'y trouve en faisant défiler), l'index des créatures et les récompenses.
-- 30 nov. : l'écran se dévoile au fil du tutoriel (Config.Guide.Reveal), pour ne pas tout montrer à un joueur qui
-- ne sait pas encore voler : INDEX apparaît quand sa première créature est née, STORE et REWARDS à la fin.
local menu = group("Menu", Vector2.new(0, 0.5), UDim2.new(0, 34, 0.5, -46), UDim2.fromOffset(220, 3 * 76))
new("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = menu })
local buttons = {}
for i, b in ipairs({
	{ "Store", "STORE", "Shop", "Green" }, -- tout ce qui s'achète en Robux (Store.client)
	{ "Index", "INDEX", "Index", "Blue" },
	{ "Rewards", "REWARDS", "Rewards", "Purple" }, -- cadeaux, quêtes, codes (RewardsUI.client)
}) do
	local button, badge = UIKit.menuButton({ name = b[1], text = b[2], art = b[3], color = b[4], parent = menu })
	button.Parent.LayoutOrder = i
	UIKit.popIn(button.Parent :: Frame, 0.08 * i)
	buttons[b[1]] = { button = button, badge = badge }
	button.MouseButton1Click:Connect(function()
		UIKit.Open:Fire(b[1])
	end)
end

-- La pastille de STORE s'allume tant que l'offre de bienvenue (Starter Pack) est disponible
local function refreshBadges()
	local ends = (player:GetAttribute("StarterEnds") or 0) :: number
	buttons.Store.badge.Visible = Config.Shop.Featured.Id ~= 0 and not player:GetAttribute("StarterBought") and ends > os.time()
	-- REWARDS : cadeaux, quêtes et connexion quotidienne à réclamer (RewardService)
	buttons.Rewards.badge.Visible = ((player:GetAttribute("RewardsReady") or 0) :: number) > 0
	-- cachés au début du tutoriel ; chacun saute aux yeux quand il arrive
	local step = player:GetAttribute("GuideStep")
	local reveal = Config.Guide.Reveal
	for name, from in pairs({ Index = reveal.Index, Store = reveal.Store, Rewards = Config.Guide.Steps }) do
		local holder = buttons[name].button.Parent :: Frame
		local unlocked = type(step) == "number" and step >= from
		if unlocked and not holder.Visible then
			holder.Visible = true
			UIKit.popIn(holder)
			UIKit.burst(holder, UDim2.fromScale(0.5, 0.5), if name == "Index" then Color3.fromRGB(110, 205, 255) elseif name == "Store" then Color3.fromRGB(176, 245, 70) else Color3.fromRGB(190, 120, 255))
		end
		holder.Visible = unlocked
	end
end

-- Emplacement en haut à droite (5 déc. : la jauge d'oxygène qui s'y accrochait est retirée du jeu)
group("Egg", Vector2.new(1, 0), UDim2.new(1, -18, 0, 14), UDim2.fromOffset(280, 92))

-- POTIONS ACTIVES (en bas à droite) : icône qui flotte et temps restant ---------
-- 30 nov. : elles étaient sous l'œuf, en haut à droite, où la jauge du jetpack les cachait. Sur un écran
-- tactile, le coin est pris par les boutons de saut et de forage : elles se rangent juste à leur gauche.
local boostGroup = group("Boosts", Vector2.new(1, 1), UDim2.new(1, -18, 1, -18), UDim2.fromOffset(260, 84))
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 6), Parent = boostGroup })
local function placeBoosts()
	local x = -18
	if Device.IsTouch() then
		local v = workspace.CurrentCamera.ViewportSize
		local touchGui = player.PlayerGui:FindFirstChild("TouchGui")
		local jump = touchGui and touchGui:FindFirstChild("JumpButton", true) :: GuiObject?
		if jump and jump.AbsoluteSize.X > 10 then
			-- le bouton de forage (Mobile.client) fait 1,25 fois le bouton de saut et dépasse à sa gauche
			local drill = math.clamp(jump.AbsoluteSize.X * 1.25, 80, 140)
			x = -(v.X - jump.AbsolutePosition.X + drill * 1.12 + 14)
		else
			x = -(math.clamp(math.min(v.X, v.Y) * 0.22, 80, 140) * 2.6 + 14)
		end
	end
	boostGroup.Position = UDim2.new(1, x, 1, -18)
end
local boostCards: { [string]: { frame: Frame, time: TextLabel, server: boolean? } } = {}
for i, potion in ipairs(Config.Shop.Potions) do
	do
		local f = new("Frame", { Name = potion.Key, Size = UDim2.fromOffset(70, 84), BackgroundTransparency = 1, LayoutOrder = i, Visible = false, Parent = boostGroup })
		local icon = UIKit.icon(potion.Art, { Size = UDim2.fromOffset(62, 62), Position = UDim2.fromOffset(4, 0), Parent = f })
		UIKit.float(icon, 3, 4, 1.4, i)
		UIKit.glow(f, { color = Color3.fromRGB(255, 230, 120), size = 80, transparency = 0.6, position = UDim2.fromOffset(35, 31), z = 0, pulse = 1.5 })
		local t = UIKit.text({ Size = UDim2.fromOffset(70, 24), Position = UDim2.fromOffset(0, 60), Text = "", Stroke = 2.5, Parent = f })
		boostCards[potion.Key] = { frame = f, time = t }
	end
end
-- 7 déc. : boosts de serveur (Config.Shop.ServerBoosts) : même icône, petit « SERVER » violet au-dessus,
-- temps restant lu sur ReplicatedStorage (ServerBoost_<Clé>)
for i, boost in ipairs(Config.Shop.ServerBoosts.List) do
	local f = new("Frame", { Name = "Server" .. boost.Key, Size = UDim2.fromOffset(70, 84), BackgroundTransparency = 1, LayoutOrder = 10 + i, Visible = false, Parent = boostGroup })
	local icon = UIKit.icon(boost.Art, { Size = UDim2.fromOffset(62, 62), Position = UDim2.fromOffset(4, 0), Parent = f })
	UIKit.float(icon, 3, 4, 1.4, i + 3)
	UIKit.glow(f, { color = Color3.fromRGB(200, 150, 255), size = 80, transparency = 0.5, position = UDim2.fromOffset(35, 31), z = 0, pulse = 1.5 })
	UIKit.text({ Size = UDim2.fromOffset(70, 18), Position = UDim2.fromOffset(0, -6), Text = "SERVER", TextColor3 = Color3.fromRGB(215, 175, 255), Stroke = 2.5, Parent = f })
	local t = UIKit.text({ Size = UDim2.fromOffset(70, 24), Position = UDim2.fromOffset(0, 60), Text = "", Stroke = 2.5, Parent = f })
	boostCards[boost.Key .. "@server"] = { frame = f, time = t, server = true }
end
task.spawn(function()
	while true do
		placeBoosts() -- l'appareil, la taille de l'écran et les boutons tactiles de Roblox peuvent changer
		local now = os.time()
		for key, card in pairs(boostCards) do
			local ends = (if card.server
				then ReplicatedStorage:GetAttribute("ServerBoost_" .. key:gsub("@server$", ""))
				else player:GetAttribute("Boost_" .. key)) :: number?
			local left = if ends then ends - now else 0
			card.frame.Visible = left > 0
			if left > 0 then
				card.time.Text = ("%d:%02d"):format(left // 60, left % 60)
			end
		end
		task.wait(1)
	end
end)

-- JAUGES (bord droit) ---------------------------------------------------------
-- 5 déc. : sous le bouton des créatures (Inventory.client), qui est au milieu du bord droit
local gauges = group("Gauges", Vector2.new(1, 0), UDim2.new(1, -18, 0.5, -100), UDim2.fromOffset(200, 300))
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Right,
	VerticalAlignment = Enum.VerticalAlignment.Top,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 8),
	Parent = gauges,
})
local noiseGauge, noiseFill = UIKit.gauge({ name = "Noise", art = "Noise", color = "Purple", parent = gauges })

-- JAUGE DU JETPACK : elle grandit et devient plus stylée à chaque palier (Config.Jetpack.Tiers) :
-- couleur du palier, contour coloré (palier 2), halo qui pulse (3), reflet qui balaie (4),
-- étincelles (5), rayons qui tournent (6), contour brillant (7), contour arc-en-ciel (8).
-- Elle clignote en rouge quand le carburant passe sous 25 %.
local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII" }
local jetHolder = new("Frame", { Name = "Jetpack", BackgroundTransparency = 1, LayoutOrder = 2, Size = UDim2.fromOffset(70, 212), Parent = gauges })
local fuelFill: Frame = new("Frame")
local lowFlash: Frame = new("Frame")
local function buildJetGauge(tier: number)
	for _, c in ipairs(jetHolder:GetChildren()) do
		c:Destroy()
	end
	local tiers = Config.Jetpack.Tiers
	local t = tiers[tier] or tiers[1]
	local k = (tier - 1) / math.max(1, #tiers - 1) -- 0 au palier 1, 1 au dernier
	local w, h = math.floor(26 + 14 * k), math.floor(150 + 80 * k)
	local W = w + 46
	jetHolder.Size = UDim2.fromOffset(W, h + 68)
	local mid = UDim2.fromOffset(W / 2, 30 + h / 2)
	local dark = t.Color:Lerp(Color3.new(0, 0, 0), 0.35)
	-- derrière la jauge
	if tier >= 6 then
		UIKit.rays(jetHolder, { color = t.Color, size = h * 1.25, speed = 20 + 6 * tier, transparency = 0.55, position = mid, z = 0 })
	end
	if tier >= 3 then
		UIKit.glow(jetHolder, { color = t.Color, size = h * (0.9 + 0.3 * k), transparency = 0.6 - 0.15 * k, position = mid, z = 0, pulse = 1.4 })
	end
	local back = new("Frame", {
		Name = "Back",
		Size = UDim2.fromOffset(w, h),
		Position = UDim2.fromOffset((W - w) / 2, 30),
		BackgroundColor3 = UIKit.Colors.Dark[2],
		ZIndex = 2,
		Parent = jetHolder,
	}, { UIKit.corner(), UIKit.stroke(3 + 2 * k, if tier >= 2 then dark else nil) })
	fuelFill = new("Frame", {
		Name = "Fill",
		AnchorPoint = Vector2.new(0, 1),
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 3,
		Parent = back,
	}, { UIKit.corner(), UIKit.gradient(t.Color:Lerp(Color3.new(1, 1, 1), 0.45), t.Color:Lerp(Color3.new(0, 0, 0), 0.2)) })
	lowFlash = new("Frame", { Name = "Low", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 50, 50), BackgroundTransparency = 1, ZIndex = 5, Parent = back }, { UIKit.corner() })
	-- graduations : un quart, une moitié, trois quarts
	for i = 1, 3 do
		new("Frame", {
			Size = UDim2.new(0.5, 0, 0, 2),
			Position = UDim2.new(0.25, 0, i / 4, -1),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			ZIndex = 4,
			Parent = back,
		})
	end
	if tier >= 4 then
		UIKit.shine(fuelFill, 3)
	end
	if tier >= 5 then
		UIKit.sparkles(jetHolder, { count = tier - 2, color = t.Color:Lerp(Color3.new(1, 1, 1), 0.4), size = 14 + 2 * tier, z = 7 })
	end
	if tier >= 8 then
		UIKit.shinyStroke(back, UIKit.Rainbow, 5, 120)
	elseif tier >= 7 then
		UIKit.shinyStroke(back, UIKit.GoldShine, 5, 90)
	end
	-- palier en chiffres romains (en haut), icône du jetpack (en bas)
	local badge = new("Frame", {
		Name = "Tier",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(math.max(40, w + 14), 26),
		Position = UDim2.fromOffset(W / 2, 0),
		BackgroundColor3 = t.Color,
		ZIndex = 6,
		Parent = jetHolder,
	}, { UIKit.corner(), UIKit.stroke(3), UIKit.gradient(t.Color:Lerp(Color3.new(1, 1, 1), 0.35), dark) })
	UIKit.text({ Text = ROMAN[tier] or tostring(tier), Size = UDim2.new(1, -6, 1, -4), Position = UDim2.fromOffset(3, 2), ZIndex = 7, Parent = badge })
	local size = math.floor(48 + 18 * k)
	local icon = UIKit.icon("Jetpack", { Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(W / 2, 30 + h - size * 0.35), ZIndex = 8, Parent = jetHolder })
	if tier >= 5 then
		UIKit.float(icon, 2 + k * 2, 4, 2.2)
	end
	UIKit.popIn(back)
end
local shownTier = 0
local function refreshJetGauge()
	local tier = (player:GetAttribute("JetTier") or 1) :: number
	if tier ~= shownTier then
		local upgraded = shownTier > 0 and tier > shownTier
		shownTier = tier
		buildJetGauge(tier)
		if upgraded then
			UIKit.burst(jetHolder, UDim2.fromScale(0.5, 0.5), Config.Jetpack.Tiers[tier].Color)
		end
	end
end
refreshJetGauge()
player:GetAttributeChangedSignal("JetTier"):Connect(refreshJetGauge)

-- CHUTE DANS LE VIDE : tout l'écran devient noir, puis on réapparaît à la base.
-- 30 nov. : le noir couvre vraiment tout l'écran, barre du haut comprise (il est dans sa propre interface, qui
-- ignore la marge de Roblox ; avant, une bande restait claire en haut), et le texte « LOST IN THE VOID » est
-- retiré : le message du serveur (« EGG LOST! » / « YOU FELL! », affiché par-dessus) suffit.
local voidGui = new("ScreenGui", {
	Name = "VoidFall",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 15, -- sous les messages (Toasts : 20), au-dessus du reste du jeu
	Parent = player:WaitForChild("PlayerGui"),
})
local voidScreen = new("Frame", { Name = "Void", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = voidGui })
local function watchVoid(character: Model)
	voidScreen.Visible = false
	voidScreen.BackgroundTransparency = 1
	character:GetAttributeChangedSignal("VoidDead"):Connect(function()
		if character:GetAttribute("VoidDead") then
			voidScreen.Visible = true
			TweenService:Create(voidScreen, TweenInfo.new(0.8), { BackgroundTransparency = 0.05 }):Play()
		end
	end)
end
if player.Character then
	watchVoid(player.Character)
end
player.CharacterAdded:Connect(watchVoid)

-- AIDE (en bas au centre) : cachée pendant le guide de la première minute (Guide.client) ; elle
-- nomme les commandes de l'appareil utilisé (souris, tactile, manette) et change avec lui
local hint = UIKit.text({
	Name = "Hint",
	AnchorPoint = Vector2.new(0.5, 1),
	Size = UDim2.new(0.6, 0, 0, 26),
	Position = UDim2.new(0.5, 0, 1, -12),
	Text = "",
	TextColor3 = Color3.fromRGB(230, 235, 255),
	Stroke = 2,
	Parent = gui,
})
local function refreshHint()
	local kind = Device.Kind()
	hint.Visible = player:GetAttribute("Guide") == nil
	local text = if kind == "Touch"
		then "{Tap} Land on an asteroid, hold DRILL   ·   Hold jump to fly, steer to glide"
		elseif kind == "Gamepad" then ("Land on an asteroid, hold %s to drill   ·   Hold %s to fly   ·   D-pad: menus"):format(Device.Key("drill"), Device.Key("jump"))
		else "{Mouse} Land on an asteroid, hold click to drill   ·   Hold Space to fly, steer to glide"
	UIKit.setIconText(hint, text)
end
player:GetAttributeChangedSignal("Guide"):Connect(refreshHint)

-- MANETTE : croix gauche = STORE, croix droite = INDEX, croix haut = REWARDS (petite flèche) ------
local padTags: { GuiObject } = {}
for name, dir in pairs({ Store = -1, Index = 1, Rewards = 0 }) do
	local b = buttons[name].button
	local tag = new("Frame", {
		Name = "PadTag",
		-- à droite du bouton, sans le recouvrir (au milieu de son bord, elle cachait la fin de STORE / REWARDS)
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 10, 0.5, 0),
		Size = UDim2.fromOffset(40, 40),
		BackgroundColor3 = Color3.fromRGB(30, 32, 46),
		ZIndex = 6,
		Visible = false,
		Parent = b,
	}, { UIKit.corner(20), UIKit.stroke(3) })
	UIKit.icon("ArrowUp", { Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), Rotation = 90 * dir, ZIndex = 7, Parent = tag })
	table.insert(padTags, tag)
end
local function padShortcut(window: string)
	return function(_, state: Enum.UserInputState)
		-- quand la manette navigue dans un menu, la croix sert à se déplacer
		if state ~= Enum.UserInputState.Begin or GuiService.SelectedObject ~= nil then
			return Enum.ContextActionResult.Pass
		end
		UIKit.Open:Fire(window)
		return Enum.ContextActionResult.Sink
	end
end
ContextActionService:BindAction("PadStore", padShortcut("Store"), false, Device.Pad.Store)
ContextActionService:BindAction("PadIndex", padShortcut("Index"), false, Device.Pad.Index)
ContextActionService:BindAction("PadRewards", function(name, state, input)
	-- pas de raccourci tant que le bouton REWARDS est caché (tutoriel)
	if not (buttons.Rewards.button.Parent :: Frame).Visible then
		return Enum.ContextActionResult.Pass
	end
	return padShortcut("Rewards")(name, state, input)
end, false, Device.Pad.Rewards)

-- TÉLÉPHONE : le joystick de Roblox est en bas à gauche ; on monte l'argent en haut à gauche et les
-- gros boutons juste dessous, pour que le pouce ne les cache pas.
-- 5 déc. : sur les petits téléphones (Galaxy A06, 800 × 360), la colonne descendait jusque sur le joystick :
-- elle passe alors à droite de l'argent, en haut.
-- Haut du joystick de Roblox (dans les mêmes coordonnées que le HUD), s'il est affiché
local function thumbstickTop(): number?
	local touchGui = player.PlayerGui:FindFirstChild("TouchGui")
	local stick = touchGui
		and (touchGui:FindFirstChild("ThumbstickStart", true) or touchGui:FindFirstChild("ThumbstickFrame", true)) :: GuiObject?
	if stick and stick.Visible and stick.AbsoluteSize.Y > 10 then
		return stick.AbsolutePosition.Y - gui.AbsolutePosition.Y
	end
	return nil
end
local function layout()
	local kind = Device.Kind()
	for _, tag in ipairs(padTags) do
		tag.Visible = kind == "Gamepad"
	end
	local scale = (moneyGroup:FindFirstChildOfClass("UIScale") :: UIScale).Scale
	if kind == "Touch" then
		moneyGroup.AnchorPoint = Vector2.new(0, 0)
		moneyGroup.Position = UDim2.fromOffset(12, 8)
		menu.AnchorPoint = Vector2.new(0, 0)
		local top = 8 + moneyGroup.Size.Y.Offset * scale + 6
		local stick = thumbstickTop()
		if stick and top + menu.Size.Y.Offset * scale > stick - 6 then
			-- à droite de l'argent (le texte de l'argent et la barre du jetpack s'arrêtent vers 380)
			menu.Position = UDim2.fromOffset(12 + 380 * scale + 10, 8)
		else
			menu.Position = UDim2.fromOffset(20, top)
		end
	else
		moneyGroup.AnchorPoint = Vector2.new(0, 1)
		moneyGroup.Position = UDim2.new(0, 18, 1, -18)
		menu.AnchorPoint = Vector2.new(0, 0.5)
		menu.Position = UDim2.new(0, 34, 0.5, -46)
	end
	refreshHint()
end
Device.Changed:Connect(layout)
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
layout()
-- le joystick de Roblox arrive avec le personnage
player.CharacterAdded:Connect(function()
	task.delay(1, layout)
end)
task.delay(1.5, layout)

-- MISE À JOUR ---------------------------------------------------------------
player.AttributeChanged:Connect(function(name)
	if name == "Credits" or name == "Income" then
		refreshMoney()
	elseif name == "JetLevel" or name == "JetXP" or name == "JetXPNeed" or name == "JetSpeed" then
		refreshSpeed()
	elseif name == "InTunnel" then
		refreshTraining()
	elseif name == "StarterBought" or name == "StarterEnds" or name == "RewardsReady" or name == "GuideStep" then
		refreshBadges()
	end
end)
refreshMoney()
refreshSpeed()
refreshBadges()

RunService.RenderStepped:Connect(function()
	local fuel = math.clamp(player:GetAttribute("Fuel") or 1, 0, 1)
	fuelFill.Size = UDim2.fromScale(1, fuel)
	-- presque vide : la jauge clignote en rouge
	lowFlash.BackgroundTransparency = if fuel < 0.25 then 0.45 + 0.35 * math.sin(os.clock() * 14) else 1
	-- Le bruit n'apparaît que lorsque le serveur le publie
	local noise = player:GetAttribute("Noise")
	noiseGauge.Visible = noise ~= nil
	if noise then
		noiseFill.Size = UDim2.fromScale(1, math.clamp(noise, 0, 1))
	end
end)
