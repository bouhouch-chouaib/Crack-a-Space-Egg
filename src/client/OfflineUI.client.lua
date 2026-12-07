-- Fenêtre « Welcome Back! » (7 déc., demande de Chouaib, avant : petit panneau de Offers.client) : à l'arrivée,
-- l'argent que les créatures ont gagné hors ligne (HatchService, Config.Offline), en grand dans un bandeau, le
-- temps d'absence, et deux boutons : CLAIM (l'argent est déjà sur le compte, le bouton ferme la fenêtre) et
-- 2X (produit Robux Config.Offline.Double : la même somme une 2e fois, HatchService.DoubleOffline).
-- Le serveur publie OfflineEarned, OfflineSeconds et OfflineFull, puis OfflineDoubled après l'achat.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Format = require(ReplicatedStorage.Shared:WaitForChild("Format"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Prices = require(script.Parent:WaitForChild("Prices"))

local player = Players.LocalPlayer
local new = UIKit.new
local D = Config.Offline.Double

local W_SIZE = Vector2.new(720, 470)
local GAP = 26
local win = UIKit.window({ name = "WelcomeBack", title = "Welcome Back!", color = "Purple", size = W_SIZE })
win.body.Visible = false

local function label(text: string, y: number, h: number, size: number, color: Color3?, parent: Instance?): TextLabel
	local t = UIKit.text({
		Size = UDim2.new(1, -GAP * 2, 0, h),
		Position = UDim2.fromOffset(GAP, y),
		Text = text,
		TextColor3 = color or Color3.new(1, 1, 1),
		ZIndex = 5,
		Stroke = 3,
		Parent = parent or win.frame,
	})
	new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 10, Parent = t })
	return t
end

label("While you were away your creatures earned", 104, 38, 30)

-- le gain, en grand, dans un bandeau sombre
local band = new("Frame", {
	Name = "Band",
	Size = UDim2.new(1, 0, 0, 120),
	Position = UDim2.fromOffset(0, 152),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.55,
	BorderSizePixel = 0,
	ZIndex = 4,
	Parent = win.frame,
})
local row = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 5, Parent = band }, {
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 16),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
local cash = UIKit.icon("Cash", { Size = UDim2.fromOffset(100, 100), ZIndex = 6, LayoutOrder = 1, Parent = row })
local amount = UIKit.text({
	Size = UDim2.fromOffset(0, 90),
	AutomaticSize = Enum.AutomaticSize.X,
	TextScaled = false,
	TextSize = 84,
	Text = "$0",
	TextColor3 = UIKit.Money,
	ZIndex = 6,
	LayoutOrder = 2,
	Stroke = 5,
	Parent = row,
})

local away = label("", 284, 40, 32)

local BUTTON_W = math.floor((W_SIZE.X - GAP * 2 - 20) / 2)
local claim, claimText = UIKit.priceButton({
	parent = win.frame,
	text = "CLAIM",
	color = "Green",
	size = UDim2.fromOffset(BUTTON_W, 92),
	position = UDim2.fromOffset(GAP, 348),
})
claim.Name = "Claim"
claimText.TextSize = 52
local double, priceText = UIKit.priceButton({
	parent = win.frame,
	text = "…",
	robux = true,
	color = "Orange",
	size = UDim2.fromOffset(BUTTON_W, 92),
	position = UDim2.fromOffset(GAP + BUTTON_W + 20, 348),
})
double.Name = "Double"
priceText.TextSize = 52
local robuxIcon = double:FindFirstChild("Robux", true) :: ImageLabel?
if robuxIcon then
	robuxIcon.Size = UDim2.fromOffset(48, 48)
end
UIKit.text({
	Size = UDim2.fromOffset(0, 60),
	AutomaticSize = Enum.AutomaticSize.X,
	TextScaled = false,
	TextSize = 52,
	Text = "2X",
	ZIndex = 5,
	LayoutOrder = 0,
	Stroke = 3,
	Parent = priceText.Parent,
})
Prices.Show(priceText, D.Id, false, D.Price)
UIKit.buttonGlow(double, Color3.fromRGB(255, 200, 80))

local function awayText(seconds: number): string
	local h, m = seconds // 3600, (seconds % 3600) // 60
	return if h > 0 then (if m > 0 then ("%dh %02dm"):format(h, m) else ("%dh"):format(h)) else ("%d min"):format(math.max(1, m))
end

local function show()
	local got = player:GetAttribute("OfflineEarned")
	if type(got) ~= "number" or got <= 0 then
		return
	end
	local seconds = (player:GetAttribute("OfflineSeconds") or 0) :: number
	amount.Text = "$" .. Format.Short(got)
	-- réserve pleine : on le dit, pour donner envie de revenir avant
	away.Text = if player:GetAttribute("OfflineFull")
		then ("Away for %s (max %dh)"):format(awayText(seconds), Config.Offline.MaxHours)
		else "Away for " .. awayText(seconds)
	double.Visible = D.Id ~= 0
	claim.Position = if double.Visible then UDim2.fromOffset(GAP, 348) else UDim2.new(0.5, -BUTTON_W / 2, 0, 348)
	win.open()
	Sfx.Play("Reward")
	UIKit.bump(cash, 0.3)
end

claim.MouseButton1Click:Connect(function()
	UIKit.burst(win.frame, UDim2.fromScale(0.5, 0.45), UIKit.Money)
	win.close()
end)
double.MouseButton1Click:Connect(function()
	if D.Id ~= 0 then
		MarketplaceService:PromptProductPurchase(player, D.Id)
	end
end)

-- achat accordé : la somme double à l'écran, puis la fenêtre se ferme
player:GetAttributeChangedSignal("OfflineDoubled"):Connect(function()
	local extra = player:GetAttribute("OfflineDoubled")
	if type(extra) ~= "number" or extra <= 0 then
		return
	end
	Sfx.Play("Reward")
	UIKit.toast(("{Cash} +$%s, doubled!"):format(Format.Short(extra)), "good")
	if win.isOpen() then
		local got = (player:GetAttribute("OfflineEarned") or 0) :: number
		amount.Text = "$" .. Format.Short(got + extra)
		UIKit.burst(win.frame, UDim2.fromScale(0.5, 0.45), UIKit.Money)
		double.Visible = false
		claim.Position = UDim2.new(0.5, -BUTTON_W / 2, 0, 348)
	end
end)

player:GetAttributeChangedSignal("OfflineEarned"):Connect(show)
show()
