-- ATELIER (WORKSHOP) : ce qui s'achète en $ (docs/Boutique.md). Ouvert au stand ITEMS de la cour
-- (Remotes.OpenShop). Refait le 2 déc. sur une référence de Chouaib : dans chaque onglet, une rangée de grandes
-- cartes qu'on fait défiler de gauche à droite. Une carte = un objet : son nom, son palier, l'aperçu 3D du vrai
-- objet (3 déc. : foreuses et combinaisons tournent lentement sur elles-mêmes), ce qu'il apporte, et un seul bouton qui change d'état (EQUIPPED en bleu,
-- OWNED en gris, le prix en vert ou en rouge, LOCKED). La carte de l'objet porté a un contour blanc.
-- Un onglet par famille d'outils :
--   DRILLS   : les 15 foreuses (la vraie foreuse ; les 4 dernières sont les meilleurs anciens skins) et leurs
--              dégâts par coup
--   SUITS    : les combinaisons (casque et plastron sur un buste, shared/SuitModel)
--   UPGRADES : le scanner (chance des œufs rares)
-- 3 déc. : tout s'achète en $ seulement (plus de petit bouton Robux sur les foreuses et les combinaisons), et
-- plus d'onglet SKINS (skins de foreuse et de base retirés : la base change de skin en grandissant).
-- (1er déc. : plus d'onglet GEAR ; les battes sont retirées du jeu, tapis, bottes, grappin et bouclier ne se
-- vendent plus que dans le STORE)
-- Le serveur décide de tout : BuyDrill, BuySuit, BuyUpgrade.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Format = require(ReplicatedStorage.Shared:WaitForChild("Format"))
local DrillSkin = require(ReplicatedStorage.Shared:WaitForChild("DrillSkin"))
local SuitModel = require(ReplicatedStorage.Shared:WaitForChild("SuitModel"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local player = Players.LocalPlayer
local new = UIKit.new

local W_SIZE = Vector2.new(1060, 650)
local win = UIKit.window({ name = "DrillShop", title = "{Lightning} WORKSHOP", color = "Orange", size = W_SIZE })
win.body.Visible = false

local GAP = 14
local PAGE_Y = 160
local PAGE_H = W_SIZE.Y - PAGE_Y - GAP
local PAGE_W = W_SIZE.X - GAP * 2
local WHITE = Color3.new(1, 1, 1)
local SOFT = Color3.fromRGB(226, 232, 248)

local function money(n: number): string
	return "$" .. Format.Short(n)
end

local function credits(): number
	return (player:GetAttribute("Credits") or 0) :: number
end

local function label(parent: Instance, text: string, x: number, y: number, w: number, h: number, size: number, color: Color3?, align: Enum.TextXAlignment?): TextLabel
	local t = UIKit.text({
		Size = UDim2.fromOffset(w, h),
		Position = UDim2.fromOffset(x, y),
		Text = text,
		TextColor3 = color or UIKit.Ink,
		TextXAlignment = align or Enum.TextXAlignment.Center,
		ZIndex = 5,
		Stroke = 3,
		Parent = parent,
	})
	new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 10, Parent = t })
	return t
end

-- APERÇUS 3D FIXES --------------------------------------------------------------------------------
local drillAssets = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Drills")

-- Objets qui tournent dans leur carte. C'est la caméra de la vue qui tourne autour de l'objet : le déplacer
-- lui-même à chaque image faisait une rotation saccadée.
local spinners: { { tab: string, view: ViewportFrame, cam: Camera, center: Vector3, dist: number, phase: number } } = {}

-- Cadre l'objet posé dans la vue : caméra de trois quarts, un peu au-dessus, l'objet entier dans l'image.
-- spinTab : l'objet tourne lentement tant que cet onglet est affiché
local function frameModel(view: ViewportFrame, model: Model, zoom: number?, spinTab: string?)
	model.Parent = view
	local cf, size = model:GetBoundingBox()
	local cam = new("Camera", { FieldOfView = 30, Parent = view })
	local dist = size.Magnitude / 2 / math.tan(math.rad(15)) * (zoom or 1.02)
	if spinTab then
		table.insert(spinners, { tab = spinTab, view = view, cam = cam, center = cf.Position, dist = dist, phase = #spinners * 0.7 })
	end
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0.22, 1).Unit * dist, cf.Position)
	view.CurrentCamera = cam
end

-- La vraie foreuse d'un palier (son modèle et ses couleurs : Config.Drills[n].Model, Skin), penchée, pointe vers le bas
local function showDrill(view: ViewportFrame, tier: number)
	view:ClearAllChildren()
	local def = Config.Drills[tier]
	local template = drillAssets:FindFirstChild("Drill" .. (def.Model or tier)) :: Model?
	if not template then
		return
	end
	local m = template:Clone()
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("ParticleEmitter") then
			d:Destroy()
		end
	end
	DrillSkin.Apply(m, def.Skin, false)
	m:PivotTo(CFrame.Angles(0, 0.55, math.rad(-28)))
	frameModel(view, m, 0.92, "Drills")
end

-- ONGLETS ----------------------------------------------------------------------------------------
local TABS = {
	{ key = "Drills", text = "DRILLS", art = "UpDrill", color = "Orange" },
	{ key = "Suits", text = "SUITS", art = "Suit", color = "Blue" },
	{ key = "Upgrades", text = "UPGRADES", art = "UpScanner", color = "Teal" },
}
local pages: { [string]: Frame } = {}
local rows: { [string]: ScrollingFrame } = {}
local tabButtons: { [string]: { button: TextButton, stroke: UIStroke } } = {}
local currentTab = "Drills"

local CARD_W = 252
local CARD_H = PAGE_H - 26
local CARD_GAP = 14

local TAB_W = 190
local tabRow = new("Frame", { Size = UDim2.fromOffset(PAGE_W, 54), Position = UDim2.fromOffset(GAP, 96), BackgroundTransparency = 1, ZIndex = 2, Parent = win.frame }, {
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }),
})
for i, tab in ipairs(TABS) do
	local page = new("Frame", {
		Name = tab.key,
		Size = UDim2.fromOffset(PAGE_W, PAGE_H),
		Position = UDim2.fromOffset(GAP, PAGE_Y),
		BackgroundColor3 = Color3.fromRGB(22, 26, 34),
		BackgroundTransparency = 0.25,
		Visible = false,
		ZIndex = 2,
		Parent = win.frame,
	}, { UIKit.corner(16) })
	pages[tab.key] = page
	-- la rangée de cartes : elle défile de gauche à droite (doigt, barre du bas, molette)
	local row = new("ScrollingFrame", {
		Name = "Row",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 10,
		ScrollBarImageColor3 = Color3.fromRGB(200, 205, 220),
		ScrollingDirection = Enum.ScrollingDirection.X,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		ZIndex = 2,
		Parent = page,
	}, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, CARD_GAP), SortOrder = Enum.SortOrder.LayoutOrder }),
		new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingBottom = UDim.new(0, 16) }),
	})
	rows[tab.key] = row
	local colors = UIKit.Colors[tab.color]
	local b = new("TextButton", {
		Name = tab.key,
		Size = UDim2.fromOffset(TAB_W, 54),
		BackgroundColor3 = WHITE,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = i,
		ZIndex = 3,
		Parent = tabRow,
	}, { UIKit.corner(14), UIKit.gradient(colors[1], colors[2]) })
	local stroke = UIKit.stroke(3.5)
	stroke.Parent = b
	UIKit.studs(b, 0.45, "Weld", 22, "button")
	UIKit.icon(tab.art, { Size = UDim2.fromOffset(52, 52), Position = UDim2.fromOffset(4, 1), ZIndex = 4, Parent = b })
	label(b, tab.text, 58, 10, TAB_W - 64, 34, 26, WHITE, Enum.TextXAlignment.Left)
	UIKit.juice(b)
	tabButtons[tab.key] = { button = b, stroke = stroke }
end

-- la molette fait défiler la rangée de l'onglet ouvert (une rangée horizontale ne la suit pas toute seule)
UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseWheel and win.isOpen() then
		local row = rows[currentTab]
		local max = math.max(0, row.AbsoluteCanvasSize.X - row.AbsoluteWindowSize.X)
		row.CanvasPosition = Vector2.new(math.clamp(row.CanvasPosition.X - input.Position.Z * (CARD_W + CARD_GAP) / 2, 0, max), 0)
	end
end)

-- CARTE D'UN OBJET ------------------------------------------------------------------------------
type Card = {
	frame: Frame,
	stroke: UIStroke,
	sub: TextLabel,
	view: ViewportFrame,
	stat: TextLabel,
	gain: TextLabel,
	button: TextButton,
	text: TextLabel,
	grad: UIGradient,
	glow: GuiObject,
	mode: string,
}

local BUTTON_W = CARD_W - 24

-- opts : premium = contour doré qui brille ; art = image à la place de l'aperçu 3D
local function makeCard(tab: string, order: number, name: string, color: Color3, opts: { premium: boolean?, art: string? }?): Card
	local o = opts or {}
	local c = new("Frame", { Name = name, Size = UDim2.fromOffset(CARD_W, CARD_H), BackgroundColor3 = WHITE, LayoutOrder = order, ZIndex = 3, Parent = rows[tab] }, {
		UIKit.corner(16),
		UIKit.gradient(color:Lerp(Color3.fromRGB(176, 190, 226), 0.62), color:Lerp(Color3.fromRGB(58, 64, 92), 0.82)),
	})
	local stroke = UIKit.stroke(4)
	stroke.Parent = c
	UIKit.studs(c, 0.6, "Studs", 24)
	UIKit.hoverCard(c)
	if o.premium then
		UIKit.shinyStroke(c, UIKit.GoldShine, 4)
	end
	label(c, name, 8, 10, CARD_W - 16, 34, 28, WHITE)
	local sub = label(c, "", 8, 44, CARD_W - 16, 22, 18, SOFT)
	-- lueur douce derrière l'objet, à sa couleur
	local fx = new("Frame", { Name = "Fx", Size = UDim2.fromOffset(CARD_W - 24, 206), Position = UDim2.fromOffset(12, 70), BackgroundTransparency = 1, ZIndex = 3, Parent = c })
	UIKit.glow(fx, { color = color:Lerp(WHITE, 0.3), size = 230, transparency = 0.5, z = 3 })
	local view = new("ViewportFrame", {
		Name = "View",
		Size = UDim2.fromOffset(CARD_W - 24, 206),
		Position = UDim2.fromOffset(12, 70),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 170, 185),
		LightColor = WHITE,
		LightDirection = Vector3.new(-1, -1.5, -1),
		ZIndex = 4,
		Parent = c,
	})
	if o.art then
		UIKit.icon(o.art, { Size = UDim2.fromOffset(180, 180), Position = UDim2.new(0.5, -90, 0, 84), ZIndex = 4, Parent = c })
	end
	-- ce que l'objet apporte : une barre sombre, une valeur et (au besoin) une ligne plus petite dessous
	local bar = new("Frame", { Name = "Stat", Size = UDim2.fromOffset(BUTTON_W, 64), Position = UDim2.fromOffset(12, 284), BackgroundColor3 = Color3.fromRGB(34, 40, 58), BackgroundTransparency = 0.1, ZIndex = 4, Parent = c }, { UIKit.corner(14), UIKit.stroke(3) })
	local stat = label(bar, "", 8, 6, BUTTON_W - 16, 30, 24, WHITE)
	local gain = label(bar, "", 8, 36, BUTTON_W - 16, 22, 18, UIKit.Money)
	local b, t, g = UIKit.priceButton({ parent = c, text = "", size = UDim2.fromOffset(BUTTON_W, 66), position = UDim2.fromOffset(12, 358) })
	b.Name = "Action"
	local glow = UIKit.buttonGlow(b)
	glow.Visible = false
	return { frame = c, stroke = stroke, sub = sub, view = view, stat = stat, gain = gain, button = b, text = t, grad = g, glow = glow, mode = "none" }
end

-- Une ligne (valeur seule, centrée dans la barre) ou deux (valeur et précision)
local function setStat(card: Card, value: string, detail: string?)
	UIKit.setIconText(card.stat, value)
	UIKit.setIconText(card.gain, detail or "")
	local one = detail == nil or detail == ""
	card.stat.Position = UDim2.fromOffset(8, if one then 8 else 6)
	card.stat.Size = UDim2.fromOffset(BUTTON_W - 16, if one then 48 else 30)
	card.stat.TextWrapped = one
end

-- État du bouton : "worn" (porté), "owned", "buy" (prix en $), "locked", "max"
local function setButton(card: Card, mode: string, text: string?, affordable: boolean?)
	card.mode = mode
	local color = "Grey"
	if mode == "worn" then
		color = "Blue"
		card.text.Text = text or "EQUIPPED"
	elseif mode == "owned" then
		card.text.Text = text or "OWNED"
	elseif mode == "buy" then
		color = if affordable then "Green" else "Red"
		card.text.Text = text or ""
	elseif mode == "locked" then
		-- pas encore achetable : son prix, grisé (3 déc. : plus de « LOCKED », on voit les prix à l'avance)
		color = "Dark"
		card.text.Text = text or ""
	elseif mode == "max" then
		color = "Gold"
		card.text.Text = "MAX"
	end
	card.text.TextTransparency = if mode == "locked" then 0.45 else 0
	UIKit.recolor(card.grad, if UIKit.Colors[color] then color else "Grey")
	card.glow.Visible = mode == "buy" and affordable == true
	-- la carte de l'objet porté : contour blanc, comme sur la référence
	card.stroke.Color = if mode == "worn" then WHITE else UIKit.Outline
	card.stroke.Thickness = if mode == "worn" then 6 else 4
end

-- Amène la carte « index » vers le milieu de la rangée (à l'ouverture d'un onglet : l'objet suivant à acheter)
local function scrollTo(tab: string, index: number)
	local row = rows[tab]
	-- largeur de la rangée comptée ici : à l'ouverture, la mise en page n'a pas encore mesuré la zone qui défile
	local count = 0
	for _, child in ipairs(row:GetChildren()) do
		if child:IsA("Frame") then
			count += 1
		end
	end
	local max = math.max(0, count * (CARD_W + CARD_GAP) - CARD_GAP + 20 - PAGE_W)
	local x = math.clamp((index - 1) * (CARD_W + CARD_GAP) - (PAGE_W - CARD_W) / 2 + 10, 0, max)
	row.CanvasPosition = Vector2.new(x, 0)
	task.defer(function()
		row.CanvasPosition = Vector2.new(x, 0)
	end)
end

local refreshAll: () -> ()

-- Objets à paliers (foreuses, combinaisons, battes) : on porte le plus haut qu'on a, on achète le suivant
local function tierState(card: Card, tier: number, owned: number, cost: number)
	if tier == owned then
		setButton(card, "worn")
	elseif tier < owned then
		setButton(card, "owned")
	elseif tier == owned + 1 then
		setButton(card, "buy", money(cost), credits() >= cost)
	else
		setButton(card, "locked", money(cost))
	end
end

-- PAGE DRILLS ------------------------------------------------------------------------------------
local drillCards: { Card } = {}
for tier, drill in ipairs(Config.Drills) do
	local card = makeCard("Drills", tier, drill.Name, drill.Color, { premium = drill.Skin ~= nil })
	card.sub.Text = ("DRILL %d"):format(tier)
	drillCards[tier] = card
	card.button.MouseButton1Click:Connect(function()
		if card.mode == "buy" then
			if credits() >= drill.Cost then
				Remotes.BuyDrill:FireServer()
			else
				UIKit.shake(card.button)
				UIKit.toast("Not enough $!", "bad")
			end
		elseif card.mode == "locked" then
			UIKit.shake(card.button)
		end
	end)
	showDrill(card.view, tier)
end

-- Dégâts d'un coup de foreuse (un coup tous les Config.DrillTick) : ce que le joueur voit s'envoler de la roche
local function hitText(power: number): string
	local hit = power * Config.DrillTick
	if hit < 100 and hit ~= math.floor(hit) then
		return (("%.1f"):format(hit):gsub("%.0$", ""))
	end
	return Format.Short(hit)
end

local function refreshDrills()
	local owned = (player:GetAttribute("Drill") or 1) :: number
	local current = Config.Drills[owned]
	for tier, card in ipairs(drillCards) do
		local drill = Config.Drills[tier]
		-- le gain n'est montré que pour la prochaine foreuse (plus loin, le pourcentage n'a plus de sens)
		local gain = if tier == owned + 1 then ("+%d%% damage"):format(math.floor((drill.Power / current.Power - 1) * 100 + 0.5)) else nil
		setStat(card, ("%s damage / hit"):format(hitText(drill.Power)), gain)
		-- taille fixe : mis à l'échelle sur deux lignes, ce texte devenait minuscule
		card.stat.TextScaled = false
		card.stat.TextSize = if gain then 21 else 23
		tierState(card, tier, owned, drill.Cost)
	end
end

-- PAGE SUITS -------------------------------------------------------------------------------------
local suitCards: { Card } = {}
for tier, s in ipairs(Config.Suits) do
	local card = makeCard("Suits", tier, s.Name, s.Color)
	card.sub.Text = ("SUIT %d"):format(tier)
	suitCards[tier] = card
	-- le vrai casque et le vrai plastron, sur un buste tourné de trois quarts vers nous
	local model = SuitModel.Preview(tier)
	model:PivotTo(CFrame.Angles(0, math.pi - 0.5, 0))
	frameModel(card.view, model, 0.9, "Suits")
	card.button.MouseButton1Click:Connect(function()
		if card.mode == "buy" then
			if credits() >= s.Cost then
				Remotes.BuySuit:FireServer()
			else
				UIKit.shake(card.button)
				UIKit.toast("Not enough $!", "bad")
			end
		elseif card.mode == "locked" then
			UIKit.shake(card.button)
		end
	end)
end

local function refreshSuits()
	local owned = (player:GetAttribute("Suit") or 1) :: number
	for tier, card in ipairs(suitCards) do
		local s = Config.Suits[tier]
		setStat(card, ("{Freezing} %ds"):format(s.Grace + s.FreezeTime), ("{Oxygen} +%d%%"):format(math.floor(s.Oxygen * 100 + 0.5)))
		tierState(card, tier, owned, s.Cost)
	end
end

-- PAGE UPGRADES ----------------------------------------------------------------------------------
local scanCard = makeCard("Upgrades", 1, "SCANNER", UIKit.Colors.Teal[1], { art = "UpScanner" })
scanCard.button.MouseButton1Click:Connect(function()
	if scanCard.mode == "buy" and credits() >= Config.UpgradeCost("Scanner", (player:GetAttribute("Lvl_Scanner") or 0) :: number) then
		Remotes.BuyUpgrade:FireServer("Scanner")
	elseif scanCard.mode == "buy" then
		UIKit.shake(scanCard.button)
		UIKit.toast("Not enough $!", "bad")
	end
end)

local function refreshUpgrades()
	local l = (player:GetAttribute("Lvl_Scanner") or 0) :: number
	scanCard.sub.Text = ("LEVEL %d"):format(l)
	if l >= Config.Upgrades.Scanner.Max then
		setStat(scanCard, ("{Sparkles} Luck x%.2f"):format(Config.Luck(l)))
		setButton(scanCard, "max")
	else
		local cost = Config.UpgradeCost("Scanner", l)
		setStat(scanCard, ("{Sparkles} Luck x%.2f"):format(Config.Luck(l)), ("next x%.2f"):format(Config.Luck(l + 1)))
		setButton(scanCard, "buy", money(cost), credits() >= cost)
	end
end

-- MISE À JOUR ------------------------------------------------------------------------------------
function refreshAll()
	if currentTab == "Drills" then
		refreshDrills()
	elseif currentTab == "Suits" then
		refreshSuits()
	else
		refreshUpgrades()
	end
end

local function showTab(key: string)
	currentTab = key
	for k, p in pairs(pages) do
		p.Visible = k == key
	end
	for k, t in pairs(tabButtons) do
		local on = k == key
		t.stroke.Thickness = if on then 5 else 3.5
		t.stroke.Color = if on then Color3.fromRGB(255, 240, 150) else UIKit.Outline
		t.button.Size = UDim2.fromOffset(TAB_W, if on then 54 else 48)
	end
	refreshAll()
	-- la rangée s'ouvre sur l'objet suivant à acheter
	if key == "Drills" then
		scrollTo(key, math.min(((player:GetAttribute("Drill") or 1) :: number) + 1, #Config.Drills))
	elseif key == "Suits" then
		scrollTo(key, math.min(((player:GetAttribute("Suit") or 1) :: number) + 1, #Config.Suits))
	else
		scrollTo(key, 1)
	end
end
for key, t in pairs(tabButtons) do
	t.button.MouseButton1Click:Connect(function()
		showTab(key)
	end)
end

-- Les objets de l'onglet affiché tournent lentement sur eux-mêmes
RunService.RenderStepped:Connect(function()
	if not win.isOpen() then
		return
	end
	local t = os.clock()
	local left, right = win.frame.AbsolutePosition.X, win.frame.AbsolutePosition.X + win.frame.AbsoluteSize.X
	for _, s in ipairs(spinners) do
		-- seulement les cartes à l'écran
		local x = s.view.AbsolutePosition.X
		if s.tab == currentTab and x + s.view.AbsoluteSize.X > left and x < right then
			local a = -(t * 0.9 + s.phase)
			s.cam.CFrame = CFrame.lookAt(s.center + Vector3.new(math.sin(a) * 0.975, 0.22, math.cos(a) * 0.975).Unit * s.dist, s.center)
		end
	end
end)

local lastDrill = (player:GetAttribute("Drill") or 1) :: number
local lastSuit = (player:GetAttribute("Suit") or 1) :: number
player.AttributeChanged:Connect(function(name)
	if not win.isOpen() then
		return
	end
	if name == "Suit" then
		local now = (player:GetAttribute("Suit") or 1) :: number
		local card = suitCards[now]
		if now > lastSuit and card then
			UIKit.burst(card.frame, UDim2.fromScale(0.5, 0.4), Config.Suits[now].Accent)
			UIKit.flyText(card.frame, "NEW SUIT!", UDim2.fromOffset(60, 80), Config.Suits[now].Accent)
			UIKit.bump(card.frame, 0.1)
		end
		lastSuit = now
		refreshAll()
	elseif name == "Drill" then
		local now = (player:GetAttribute("Drill") or 1) :: number
		local card = drillCards[now]
		if now > lastDrill and card then
			UIKit.burst(card.frame, UDim2.fromScale(0.5, 0.4), Config.Drills[now].Color)
			UIKit.flyText(card.frame, "NEW DRILL!", UDim2.fromOffset(60, 80), Config.Drills[now].Color)
			UIKit.bump(card.frame, 0.1)
		end
		lastDrill = now
		refreshAll()
	elseif name == "Credits" or name == "Lvl_Scanner" then
		refreshAll()
	end
end)

local function open(tab: string?)
	lastDrill = (player:GetAttribute("Drill") or 1) :: number
	lastSuit = (player:GetAttribute("Suit") or 1) :: number
	win.open(function()
		showTab(tab or "Drills")
	end)
end

Remotes.OpenShop.OnClientEvent:Connect(function(which: string?)
	-- stand STORE du vaisseau : c'est la boutique Robux (Store.client) qui s'ouvre
	if which == "Store" or which == "MachineUp" then
		UIKit.Open:Fire(which)
		return
	end
	-- stand SELL : la fenêtre des créatures en mode vente (CreaturesUI.client)
	if which == "Sell" then
		UIKit.Open:Fire("Creatures", "sell")
		return
	end
	if not win.isOpen() then
		open()
	end
end)
UIKit.Open.Event:Connect(function(what: string, tab: string?)
	if what == "DrillShop" then
		if win.isOpen() then
			win.close()
		else
			open(tab)
		end
	elseif what == "Close" then
		win.close()
	end
end)
