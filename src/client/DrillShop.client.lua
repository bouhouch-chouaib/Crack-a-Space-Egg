-- ATELIER (WORKSHOP) : ce qui s'achète en $ (docs/Boutique.md). Ouvert au stand ITEMS de la cour
-- (Remotes.OpenShop). Refait le 2 déc. sur une référence de Chouaib : dans chaque onglet, une rangée de grandes
-- cartes qu'on fait défiler de gauche à droite. Une carte = un objet : son nom, son palier, l'aperçu 3D fixe du
-- vrai objet (plus rien ne tourne), ce qu'il apporte, et un seul bouton qui change d'état (EQUIPPED en bleu,
-- OWNED en gris, le prix en vert ou en rouge, LOCKED). La carte de l'objet porté a un contour blanc.
-- Un onglet par famille d'outils :
--   DRILLS   : les 11 foreuses (la vraie foreuse, avec le skin porté)
--   SUITS    : les combinaisons (casque et plastron sur un buste, shared/SuitModel)
--   GEAR     : les objets (Config.Gear) : battes en $, tapis, bottes, grappin et bouclier en Robux
--   SKINS    : apparences de foreuse (Config.DrillSkins), en $ ou en Robux pour les premium ; la première carte
--              ouvre les skins de base (fenêtre BaseSkinUI.client)
--   UPGRADES : le scanner (chance des œufs rares)
-- Le serveur décide de tout : BuyDrill, BuySuit, BuyUpgrade, Remotes.Gear, Remotes.DrillShop (skins).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Format = require(ReplicatedStorage.Shared:WaitForChild("Format"))
local DrillSkin = require(ReplicatedStorage.Shared:WaitForChild("DrillSkin"))
local GearModel = require(ReplicatedStorage.Shared:WaitForChild("GearModel"))
local SuitModel = require(ReplicatedStorage.Shared:WaitForChild("SuitModel"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))
local Prices = require(script.Parent:WaitForChild("Prices"))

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

-- Cadre l'objet posé dans la vue : caméra de trois quarts, un peu au-dessus, l'objet entier dans l'image
local function frameModel(view: ViewportFrame, model: Model, zoom: number?)
	model.Parent = view
	local cf, size = model:GetBoundingBox()
	local cam = new("Camera", { FieldOfView = 30, Parent = view })
	local dist = size.Magnitude / 2 / math.tan(math.rad(15)) * (zoom or 1.02)
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0.22, 1).Unit * dist, cf.Position)
	view.CurrentCamera = cam
end

-- La vraie foreuse d'un palier avec un skin, penchée, pointe vers le bas
local function showDrill(view: ViewportFrame, tier: number, skin: string?)
	view:ClearAllChildren()
	local template = drillAssets:FindFirstChild("Drill" .. tier) :: Model?
	if not template then
		return
	end
	local m = template:Clone()
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("ParticleEmitter") then
			d:Destroy()
		end
	end
	DrillSkin.Apply(m, skin, false)
	m:PivotTo(CFrame.Angles(0, 0.55, math.rad(-28)))
	frameModel(view, m, 0.92)
end

-- ONGLETS ----------------------------------------------------------------------------------------
local TABS = {
	{ key = "Drills", text = "DRILLS", art = "UpDrill", color = "Orange" },
	{ key = "Suits", text = "SUITS", art = "Suit", color = "Blue" },
	{ key = "Gear", text = "GEAR", art = "Gear", color = "Red" },
	{ key = "Skins", text = "SKINS", art = "Sparkles", color = "Pink" },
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
	robux: TextButton?,
	robuxText: TextLabel?,
	mode: string,
}

local BUTTON_W = CARD_W - 24
local ROBUX_W = 88

-- opts : robux = le bouton principal affiche un prix en Robux ; alt = petit bouton Robux à côté du bouton en $
-- (foreuse ou combinaison suivante) ; premium = contour doré qui brille ; art = image à la place de l'aperçu 3D
local function makeCard(tab: string, order: number, name: string, color: Color3, opts: { robux: boolean?, alt: boolean?, premium: boolean?, art: string? }?): Card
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
	local b, t, g = UIKit.priceButton({ parent = c, text = "", robux = o.robux, size = UDim2.fromOffset(BUTTON_W, 66), position = UDim2.fromOffset(12, 358) })
	b.Name = "Action"
	local glow = UIKit.buttonGlow(b)
	glow.Visible = false
	local robux: TextButton?, robuxText: TextLabel? = nil, nil
	if o.alt then
		local rb, rt = UIKit.priceButton({ parent = c, text = "…", robux = true, size = UDim2.fromOffset(ROBUX_W, 66), position = UDim2.fromOffset(12 + BUTTON_W - ROBUX_W, 358) })
		rb.Name = "Robux"
		rb.Visible = false
		rt.TextSize = 22
		robux, robuxText = rb, rt
	end
	return { frame = c, stroke = stroke, sub = sub, view = view, stat = stat, gain = gain, button = b, text = t, grad = g, glow = glow, robux = robux, robuxText = robuxText, mode = "none" }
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

-- État du bouton : "worn" (porté), "owned", "equip", "buy" (prix en $), "locked", "robux", "max"
local function setButton(card: Card, mode: string, text: string?, affordable: boolean?)
	card.mode = mode
	local color = "Grey"
	if mode == "worn" then
		color = "Blue"
		card.text.Text = text or "EQUIPPED"
	elseif mode == "owned" then
		card.text.Text = text or "OWNED"
	elseif mode == "equip" then
		color = "White"
		card.text.Text = "EQUIP"
	elseif mode == "buy" then
		color = if affordable then "Green" else "Red"
		card.text.Text = text or ""
	elseif mode == "locked" then
		color = "Dark"
		UIKit.setIconText(card.text, "{Lock} LOCKED")
	elseif mode == "robux" then
		color = "Green"
	elseif mode == "max" then
		color = "Gold"
		card.text.Text = "MAX"
	end
	UIKit.recolor(card.grad, if UIKit.Colors[color] then color else "Grey")
	card.glow.Visible = mode == "buy" and affordable == true
	-- la carte de l'objet porté : contour blanc, comme sur la référence
	card.stroke.Color = if mode == "worn" then WHITE else UIKit.Outline
	card.stroke.Thickness = if mode == "worn" then 6 else 4
end

-- Petit bouton Robux à côté du prix en $ (objet suivant seulement) : le bouton principal se resserre
local function setAlt(card: Card, productId: number?, fallback: number?)
	local rb, rt = card.robux, card.robuxText
	if not rb or not rt then
		return
	end
	local show = productId ~= nil and productId ~= 0
	rb.Visible = show
	card.button.Size = UDim2.fromOffset(if show then BUTTON_W - ROBUX_W - 6 else BUTTON_W, 66)
	card.text.TextSize = if show then 25 else 30
	if show then
		Prices.Show(rt, productId :: number, false, fallback)
	end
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

-- Skin équipé et skins possédés (réponse du serveur)
local skinState = { owned = { Classic = true } :: { [string]: boolean }, skin = "Classic" }
local function fetchSkins()
	local ok, res = pcall(function()
		return Remotes:WaitForChild("DrillShop"):InvokeServer("state")
	end)
	if ok and type(res) == "table" and res.ok then
		skinState.owned, skinState.skin = res.owned, res.skin
	end
end

-- Objets à paliers (foreuses, combinaisons, battes) : on porte le plus haut qu'on a, on achète le suivant
local function tierState(card: Card, tier: number, owned: number, cost: number)
	if tier == owned then
		setButton(card, "worn")
	elseif tier < owned then
		setButton(card, "owned")
	elseif tier == owned + 1 then
		setButton(card, "buy", money(cost), credits() >= cost)
	else
		setButton(card, "locked")
	end
end

-- PAGE DRILLS ------------------------------------------------------------------------------------
local drillCards: { Card } = {}
for tier, drill in ipairs(Config.Drills) do
	local card = makeCard("Drills", tier, drill.Name, drill.Color, { alt = true })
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
	if card.robux then
		card.robux.MouseButton1Click:Connect(function()
			if drill.ProductId and tier == ((player:GetAttribute("Drill") or 1) :: number) + 1 then
				MarketplaceService:PromptProductPurchase(player, drill.ProductId)
			end
		end)
	end
end

local function refreshDrills()
	local owned = (player:GetAttribute("Drill") or 1) :: number
	local current = Config.Drills[owned]
	for tier, card in ipairs(drillCards) do
		local drill = Config.Drills[tier]
		if card.view:GetAttribute("Skin") ~= skinState.skin then
			showDrill(card.view, tier, skinState.skin)
			card.view:SetAttribute("Skin", skinState.skin)
		end
		local gain = if tier > owned then ("+%d%% faster"):format(math.floor((drill.Power / current.Power - 1) * 100 + 0.5)) else nil
		setStat(card, "{Lightning} " .. Format.Short(drill.Power), gain)
		tierState(card, tier, owned, drill.Cost)
		setAlt(card, if tier == owned + 1 then drill.ProductId else nil, drill.Robux)
	end
end

-- PAGE SUITS -------------------------------------------------------------------------------------
local suitCards: { Card } = {}
for tier, s in ipairs(Config.Suits) do
	local card = makeCard("Suits", tier, s.Name, s.Color, { alt = true })
	card.sub.Text = ("SUIT %d"):format(tier)
	suitCards[tier] = card
	-- le vrai casque et le vrai plastron, sur un buste tourné de trois quarts vers nous
	local model = SuitModel.Preview(tier)
	model:PivotTo(CFrame.Angles(0, math.pi - 0.5, 0))
	frameModel(card.view, model, 0.9)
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
	if card.robux then
		card.robux.MouseButton1Click:Connect(function()
			if s.ProductId ~= 0 and tier == ((player:GetAttribute("Suit") or 1) :: number) + 1 then
				MarketplaceService:PromptProductPurchase(player, s.ProductId)
			end
		end)
	end
end

local function refreshSuits()
	local owned = (player:GetAttribute("Suit") or 1) :: number
	for tier, card in ipairs(suitCards) do
		local s = Config.Suits[tier]
		setStat(card, ("{Freezing} %ds"):format(s.Grace + s.FreezeTime), ("{Oxygen} +%d%%"):format(math.floor(s.Oxygen * 100 + 0.5)))
		tierState(card, tier, owned, s.Cost)
		setAlt(card, if tier == owned + 1 then s.ProductId else nil, s.Robux)
	end
end

-- PAGE GEAR --------------------------------------------------------------------------------------
local gearRefresh: { () -> () } = {}

local function gearCard(order: number, name: string, art: string, color: Color3, robux: boolean): Card
	local card = makeCard("Gear", order, string.upper(name), color, { robux = robux, premium = robux })
	local model = GearModel.Detailed(art)
	model:PivotTo(CFrame.Angles(0, 0.6, 0))
	frameModel(card.view, model)
	return card
end

local function showRobuxIcon(card: Card, visible: boolean)
	local icon = card.button:FindFirstChild("Robux", true)
	if icon and icon:IsA("GuiObject") then
		icon.Visible = visible
	end
end

for tier, b in ipairs(Config.Bats) do
	local card = gearCard(tier, b.Name, b.Art, b.Color, false)
	card.sub.Text = ("BAT %d"):format(tier)
	setStat(card, ("{Lightning} Stun %ds"):format(b.Stun))
	card.button.MouseButton1Click:Connect(function()
		if card.mode == "buy" then
			if credits() >= b.Cost then
				Remotes.Gear:FireServer("buyBat")
			else
				UIKit.shake(card.button)
				UIKit.toast("Not enough $!", "bad")
			end
		elseif card.mode == "locked" then
			UIKit.shake(card.button)
		end
	end)
	table.insert(gearRefresh, function()
		tierState(card, tier, (player:GetAttribute("Bat") or 0) :: number, b.Cost)
	end)
end

for i, key in ipairs(Config.Gear.PassOrder) do
	local pass
	for _, p in ipairs(Config.Shop.Passes) do
		if p.Key == key then
			pass = p
		end
	end
	local card = gearCard(#Config.Bats + i, pass.Name, pass.Art, Color3.fromRGB(170, 110, 255), true)
	card.sub.Text = "PREMIUM"
	setStat(card, pass.Text)
	card.button.MouseButton1Click:Connect(function()
		if player:GetAttribute("Pass_" .. key) then
			return
		end
		if pass.Id ~= 0 then
			MarketplaceService:PromptGamePassPurchase(player, pass.Id)
		else
			UIKit.toast("Coming soon!", "info")
		end
	end)
	table.insert(gearRefresh, function()
		local owned = player:GetAttribute("Pass_" .. key) == true
		showRobuxIcon(card, not owned)
		if owned then
			setButton(card, "worn", "OWNED")
		else
			setButton(card, "robux")
			Prices.Show(card.text, pass.Id, true, pass.Price)
		end
	end)
end

do
	local shield = Config.Gear.Shield
	local card = gearCard(#Config.Bats + #Config.Gear.PassOrder + 1, shield.Name, shield.Art, Color3.fromRGB(110, 220, 255), true)
	card.button.MouseButton1Click:Connect(function()
		if shield.ProductId ~= 0 then
			MarketplaceService:PromptProductPurchase(player, shield.ProductId)
		else
			UIKit.toast("Coming soon!", "info")
		end
	end)
	table.insert(gearRefresh, function()
		card.sub.Text = ("YOU HAVE %d"):format((player:GetAttribute("Shields") or 0) :: number)
		setStat(card, "Saves you once")
		setButton(card, "robux")
		Prices.Show(card.text, shield.ProductId, false, shield.Robux)
	end)
end

local function refreshGear()
	for _, f in ipairs(gearRefresh) do
		f()
	end
end

-- PAGE SKINS -------------------------------------------------------------------------------------
-- première carte : les skins de base (toute la base change de décor)
do
	local card = makeCard("Skins", 0, "BASE SKINS", UIKit.Colors.Purple[1], { art = "BaseSkin" })
	card.sub.Text = "YOUR BASE"
	setStat(card, "New base look!")
	setButton(card, "equip")
	card.text.Text = "VIEW"
	card.button.Name = "Open"
	card.button.MouseButton1Click:Connect(function()
		win.close()
		UIKit.Open:Fire("BaseSkins")
	end)
end

local skinCards: { [string]: Card } = {}
for i, s in ipairs(Config.DrillSkins) do
	local rarity = Config.Rarities[s.Rarity] or Config.Rarities[1]
	local card = makeCard("Skins", i, string.upper(s.Name), rarity.Color, { robux = s.Robux ~= nil, premium = s.Robux ~= nil })
	card.sub.Text = rarity.Name
	card.sub.TextColor3 = rarity.Color:Lerp(WHITE, 0.45)
	setStat(card, if s.Effect then "{Sparkles} " .. s.Effect else "Drill skin")
	skinCards[s.Key] = card
	card.button.MouseButton1Click:Connect(function()
		if card.mode == "equip" or card.mode == "buy" then
			if card.mode == "buy" and credits() < s.Price then
				UIKit.shake(card.button)
				UIKit.toast("Not enough $!", "bad")
				return
			end
			local ok, res = pcall(function()
				return Remotes:WaitForChild("DrillShop"):InvokeServer(card.mode, s.Key)
			end)
			if ok and type(res) == "table" and res.ok then
				skinState.owned, skinState.skin = res.owned, res.skin
				UIKit.burst(card.frame, UDim2.fromScale(0.5, 0.4), rarity.Color)
				UIKit.bump(card.frame, 0.1)
				refreshAll()
			elseif ok and type(res) == "table" then
				UIKit.toast(res.error or "Try again", "bad")
			end
		elseif card.mode == "robux" then
			if s.PassId and s.PassId ~= 0 then
				MarketplaceService:PromptGamePassPurchase(player, s.PassId)
			else
				UIKit.toast("Coming soon!", "info")
			end
		end
	end)
end

local shownTierForSkins = 0
local function refreshSkins()
	local tier = (player:GetAttribute("Drill") or 1) :: number
	for _, s in ipairs(Config.DrillSkins) do
		local card = skinCards[s.Key]
		if shownTierForSkins ~= tier then
			showDrill(card.view, tier, s.Key)
		end
		if skinState.skin == s.Key then
			showRobuxIcon(card, false)
			setButton(card, "worn")
		elseif skinState.owned[s.Key] then
			showRobuxIcon(card, false)
			setButton(card, "equip")
		elseif s.Robux then
			showRobuxIcon(card, true)
			setButton(card, "robux")
			Prices.Show(card.text, s.PassId or 0, true, s.Robux)
		else
			setButton(card, "buy", money(s.Price), credits() >= s.Price)
		end
	end
	shownTierForSkins = tier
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
	elseif currentTab == "Gear" then
		refreshGear()
	elseif currentTab == "Skins" then
		refreshSkins()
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
	elseif name == "Credits" or name == "Lvl_Scanner" or name == "DrillSkin" or name == "Bat" or name == "Shields" or name:sub(1, 5) == "Pass_" then
		refreshAll()
	end
end)

local function open(tab: string?)
	lastDrill = (player:GetAttribute("Drill") or 1) :: number
	lastSuit = (player:GetAttribute("Suit") or 1) :: number
	fetchSkins()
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
