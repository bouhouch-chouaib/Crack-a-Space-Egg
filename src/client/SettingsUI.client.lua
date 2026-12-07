-- Fenêtre des réglages (7 déc., demande de Chouaib) : un engrenage en haut à gauche, dans la barre de Roblox, juste
-- après ses boutons (GuiService.TopbarInset) et dans leur style (rond noir transparent, icône blanche de Roblox),
-- ouvre la fenêtre (aussi UIKit.Open "Settings").
--   Music, Sound effects : curseurs de 0 à 100 % (glisser sur la barre, ou les boutons - et + à la manette)
--   Hide other players' creatures, All creatures same size : ON / OFF
-- Les valeurs et leur sauvegarde sont dans client/Settings (SettingsService côté serveur).
-- Manette : la touche Select (Device.Pad.Settings : View sur Xbox, pavé tactile sur PlayStation) ouvre et ferme
-- la fenêtre ; son nom est écrit sous l'engrenage tant qu'on joue à la manette.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local UIKit = require(script.Parent:WaitForChild("UIKit"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Settings = require(script.Parent:WaitForChild("Settings"))
local Device = require(script.Parent:WaitForChild("Device"))

local player = Players.LocalPlayer
local new = UIKit.new

local W_SIZE = Vector2.new(700, 470)
local GAP = 26
local ROW_W = W_SIZE.X - GAP * 2
local ROW_H = 74
local ROW_STEP = 86
local TOP = 104
local ACCENT = Color3.fromRGB(110, 205, 255)

local win = UIKit.window({ name = "Settings", title = "SETTINGS", color = "Blue", size = W_SIZE })
win.body.Visible = false

local function row(order: number, text: string): Frame
	local r = new("Frame", {
		Name = "Row" .. order,
		Size = UDim2.fromOffset(ROW_W, ROW_H),
		Position = UDim2.fromOffset(GAP, TOP + (order - 1) * ROW_STEP),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.55,
		ZIndex = 4,
		Parent = win.frame,
	}, { UIKit.corner(12) })
	local t = UIKit.text({
		Size = UDim2.new(0, 240, 1, -16),
		Position = UDim2.fromOffset(16, 8),
		Text = text,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 5,
		Stroke = 3,
		Parent = r,
	})
	new("UITextSizeConstraint", { MaxTextSize = 28, MinTextSize = 10, Parent = t })
	return r
end

-- Curseur de volume ----------------------------------------------------------------------------

local function smallButton(parent: Instance, text: string, x: number): TextButton
	local b = new("TextButton", {
		Size = UDim2.fromOffset(44, 44),
		Position = UDim2.new(0, x, 0.5, -22),
		BackgroundColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Text = "",
		ZIndex = 5,
		Parent = parent,
	}, { UIKit.corner(10), UIKit.stroke(3), UIKit.gradient(UIKit.Colors.Dark[1], UIKit.Colors.Dark[2]) })
	UIKit.text({ Size = UDim2.fromScale(1, 1), Text = text, ZIndex = 6, Stroke = 3, Parent = b })
	UIKit.juice(b)
	return b
end

local dragging: { bar: GuiObject, key: string }? = nil

local function slider(order: number, text: string, key: string, sound: string?)
	local r = row(order, text)
	local BAR_X, BAR_W = 316, 160
	local minus = smallButton(r, "-", BAR_X - 66)
	local plus = smallButton(r, "+", BAR_X + BAR_W + 22)
	local bar = new("Frame", {
		Name = "Bar",
		Size = UDim2.fromOffset(BAR_W, 18),
		Position = UDim2.new(0, BAR_X, 0.5, -9),
		BackgroundColor3 = Color3.fromRGB(70, 76, 100), -- partie vide : plus claire que le fond de la ligne
		ZIndex = 5,
		Parent = r,
	}, { new("UICorner", { CornerRadius = UDim.new(0.5, 0) }), UIKit.stroke(3) })
	-- zone à attraper, invisible et bien plus grande que la barre (toute la hauteur de la ligne, et le rond qui
	-- dépasse aux deux bouts) : on la prend facilement à la souris comme au doigt, puis on glisse
	local hit = new("TextButton", {
		Name = "Hit",
		Size = UDim2.new(0, BAR_W + 36, 1, 0),
		Position = UDim2.fromOffset(BAR_X - 18, 0),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Selectable = false,
		ZIndex = 8,
		Parent = r,
	})
	local fill = new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = ACCENT,
		ZIndex = 6,
		Parent = bar,
	}, { new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	local knob = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(32, 32),
		Position = UDim2.fromScale(0, 0.5),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 7,
		Parent = bar,
	}, { new("UICorner", { CornerRadius = UDim.new(0.5, 0) }), UIKit.stroke(3) })
	local pct = UIKit.text({
		Size = UDim2.new(0, 80, 1, -20),
		Position = UDim2.fromOffset(BAR_X + BAR_W + 72, 10),
		Text = "100%",
		ZIndex = 5,
		Stroke = 3,
		Parent = r,
	})
	new("UITextSizeConstraint", { MaxTextSize = 28, MinTextSize = 10, Parent = pct })

	local function show(v: number)
		fill.Size = UDim2.fromScale(v, 1)
		knob.Position = UDim2.fromScale(v, 0.5)
		pct.Text = ("%d%%"):format(math.floor(v * 100 + 0.5))
	end
	local lastSound = 0
	local function set(v: number)
		v = math.clamp(math.floor(v * 20 + 0.5) / 20, 0, 1) -- pas de 5 %
		if v == Settings.Get(key) then
			return
		end
		Settings.Set(key, v)
		if sound and os.clock() - lastSound > 0.15 then
			lastSound = os.clock()
			Sfx.Play(sound)
		end
	end
	minus.MouseButton1Click:Connect(function()
		set(Settings.Get(key) - 0.1)
	end)
	plus.MouseButton1Click:Connect(function()
		set(Settings.Get(key) + 0.1)
	end)
	local function fromX(x: number)
		set((x - bar.AbsolutePosition.X) / math.max(1, bar.AbsoluteSize.X))
	end
	hit.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			dragging = { bar = bar, key = key }
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		local t = input.UserInputType
		if dragging and dragging.bar == bar and (t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch) then
			fromX(input.Position.X)
		end
	end)
	Settings.Changed:Connect(function(k: string, v: any)
		if k == key then
			show(v)
		end
	end)
	show(Settings.Get(key))
end

UserInputService.InputEnded:Connect(function(input: InputObject)
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
		dragging = nil
	end
end)

-- Interrupteur ON / OFF ------------------------------------------------------------------------

local function toggle(order: number, text: string, key: string)
	local r = row(order, text)
	local b, label, grad = UIKit.priceButton({
		parent = r,
		text = "OFF",
		color = "Grey",
		size = UDim2.fromOffset(150, 54),
		position = UDim2.new(1, -164, 0.5, -27),
	})
	b.Name = "Toggle"
	b.ZIndex = 5
	local function show(on: boolean)
		label.Text = if on then "ON" else "OFF"
		UIKit.recolor(grad, if on then "Green" else "Grey")
	end
	b.MouseButton1Click:Connect(function()
		Settings.Set(key, not Settings.Get(key))
		Sfx.Play("Click")
	end)
	Settings.Changed:Connect(function(k: string, v: any)
		if k == key then
			show(v)
		end
	end)
	show(Settings.Get(key))
end

slider(1, "Music", "Music")
slider(2, "Sound effects", "Sfx", "Pop")
toggle(3, "Hide other players' creatures", "HideOthers")
toggle(4, "All creatures same size", "NormalSize")

-- Engrenage en haut à gauche, dans le style des boutons de la barre de Roblox ---------------------------

local GEAR_ICON = "rbxasset://textures/ui/Settings/MenuBarIcons/GameSettingsTab@2x.png" -- engrenage blanc de Roblox
local GEAR_BG = 0.3 -- transparence du rond, comme les boutons de Roblox (un peu moins au survol)

local gearGui = new("ScreenGui", {
	Name = "SettingsButton",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 5,
	Parent = player:WaitForChild("PlayerGui"),
})
local gear = new("ImageButton", {
	Name = "Gear",
	Size = UDim2.fromOffset(44, 44),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = GEAR_BG,
	AutoButtonColor = false,
	Image = "",
	Parent = gearGui,
}, { new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
local gearIcon = new("ImageLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.6, 0.6),
	BackgroundTransparency = 1,
	Image = GEAR_ICON,
	Parent = gear,
})
gear.MouseEnter:Connect(function()
	gear.BackgroundTransparency = GEAR_BG - 0.15
end)
gear.MouseLeave:Connect(function()
	gear.BackgroundTransparency = GEAR_BG
end)
gear.MouseButton1Down:Connect(function()
	gearIcon.Size = UDim2.fromScale(0.52, 0.52)
end)
gear.MouseButton1Up:Connect(function()
	gearIcon.Size = UDim2.fromScale(0.6, 0.6)
end)

-- juste à droite des boutons de Roblox (en haut à gauche), aligné sur eux ; il suit la barre quand elle
-- change de largeur (chat ouvert, etc.). Sans barre : coin en haut à gauche.
-- Mesuré dans CoreGui (TopBarApp) : les boutons de Roblox font 44 px, posés 2 px au-dessus du bas de la barre
-- (12 px sous le haut de l'écran pour une barre de 58), avec 8 px entre eux.
local ROBLOX_GAP = 8
local ROBLOX_BOTTOM = 2
local function place()
	local inset = GuiService.TopbarInset
	local h = inset.Height
	if inset.Width > 0 and h > 0 then
		local s = math.min(44, math.floor(h - ROBLOX_BOTTOM))
		gear.Size = UDim2.fromOffset(s, s)
		gear.Position = UDim2.fromOffset(inset.Min.X + ROBLOX_GAP, inset.Min.Y + h - s - ROBLOX_BOTTOM)
	else
		gear.Size = UDim2.fromOffset(44, 44)
		gear.Position = UDim2.fromOffset(12, 8)
	end
end
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
place()

-- nom de la touche de la manette, sous l'engrenage
local padTag = UIKit.text({
	Name = "PadTag",
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.fromOffset(70, 22),
	Position = UDim2.new(0.5, 0, 1, 4),
	Text = Device.PadName(Device.Pad.Settings),
	ZIndex = 3,
	Stroke = 2.5,
	Visible = false,
	Parent = gear,
})
local function showPad()
	padTag.Text = Device.PadName(Device.Pad.Settings)
	padTag.Visible = Device.IsGamepad()
end
Device.Changed:Connect(showPad)
showPad()

local function toggleWindow()
	if win.isOpen() then
		win.close()
	else
		win.open()
	end
end
gear.MouseButton1Click:Connect(toggleWindow)
ContextActionService:BindActionAtPriority("PadSettings", function(_, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		toggleWindow()
	end
	return Enum.ContextActionResult.Sink
end, false, 3000, Device.Pad.Settings)

UIKit.Open.Event:Connect(function(what: string)
	if what == "Settings" then
		win.open()
	elseif what == "Close" and win.isOpen() then
		win.close()
	end
end)
