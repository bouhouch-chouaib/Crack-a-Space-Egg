-- Kit d'interface commun à tous les écrans (docs/Interfaces.md, style des jeux d'œufs) :
-- thème, illustrations, composants « gros boutons » et animations.
-- Règles : texte Montserrat très gras blanc à épais contour sombre, contours noirs épais,
-- dégradés vifs, coins arrondis, et tout ce qui se touche réagit (survol, appui).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Theme = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Theme"))
local Icons = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Icons"))
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Device = require(script.Parent:WaitForChild("Device"))
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")

local UIKit = {}

-- MANETTE DANS LES FENÊTRES ------------------------------------------------------------
-- Fenêtres ouvertes, de la plus ancienne à la plus récente : B ferme la dernière ; à l'ouverture avec
-- une manette, son premier bouton est sélectionné et la sélection reste dans la fenêtre.
type PadWindow = { frame: GuiObject, close: () -> () }
local padStack: { PadWindow } = {}

-- Premier bouton visible d'une fenêtre (en haut à gauche d'abord), hors bouton de fermeture
local function firstButton(root: GuiObject): GuiObject?
	local marked: GuiObject? = nil
	local best, bestScore = nil, math.huge
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("GuiButton") and d.Selectable and d.Visible and d.AbsoluteSize.X > 4 and d.Name ~= "Close" then
			local shown = true
			local a = d.Parent
			while a and a ~= root do
				if a:IsA("GuiObject") and not a.Visible then
					shown = false
					break
				end
				a = a.Parent
			end
			if shown then
				if d:GetAttribute("PadFirst") then
					marked = d
				end
				local score = d.AbsolutePosition.Y * 4 + d.AbsolutePosition.X
				if score < bestScore then
					best, bestScore = d, score
				end
			end
		end
	end
	return marked or best
end

local function selectIn(w: PadWindow)
	if Device.IsGamepad() then
		task.defer(function()
			local b = firstButton(w.frame)
			if b then
				GuiService.SelectedObject = b
			end
		end)
	end
end

local function padClose(_, state: Enum.UserInputState)
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local top = padStack[#padStack]
	if top then
		top.close()
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

local function padOpened(w: PadWindow)
	table.insert(padStack, w)
	if #padStack == 1 then
		ContextActionService:BindActionAtPriority("UIKitClose", padClose, false, 3000, Device.Pad.Cancel)
		-- Téléphone : joystick et bouton de saut de Roblox cachés tant qu'une fenêtre est ouverte (5 déc. : le saut
		-- passait par-dessus les onglets de droite du STORE)
		GuiService.TouchControlsEnabled = false
	end
	selectIn(w)
end

local function padClosed(w: PadWindow)
	local i = table.find(padStack, w)
	if i then
		table.remove(padStack, i)
	end
	local sel = GuiService.SelectedObject
	if sel and sel:IsDescendantOf(w.frame) then
		GuiService.SelectedObject = nil
	end
	if #padStack == 0 then
		ContextActionService:UnbindAction("UIKitClose")
		GuiService.TouchControlsEnabled = true
	else
		selectIn(padStack[#padStack])
	end
end

-- On prend la manette alors qu'une fenêtre est ouverte : on sélectionne dedans
Device.Changed:Connect(function(kind)
	local top = padStack[#padStack]
	if kind == "Gamepad" and top then
		selectIn(top)
	elseif kind ~= "Gamepad" then
		GuiService.SelectedObject = nil
	end
end)
UIKit.FirstButton = firstButton

-- ILLUSTRATIONS (générées dans le style des captures de référence) ---------------
UIKit.Art = {
	Cash = "rbxassetid://119781577077916",
	-- étoile du propriétaire au-dessus de chaque base (BaseStar.client, tools/ui-icons/star_*.png)
	StarFill = "rbxassetid://116585601702201",
	StarFrame = "rbxassetid://75977868227706",
	Egg = "rbxassetid://126959641190337",
	Shop = "rbxassetid://102404040034757",
	Upgrades = "rbxassetid://116675420851961",
	Index = "rbxassetid://86262254117516",
	Creatures = "rbxassetid://99114407963651",
	Rewards = "rbxassetid://109708226182903",
	Oxygen = "rbxassetid://117165302090830",
	Settings = "rbxassetid://131831924082787",
	Jetpack = "rbxassetid://101405938770705",
	Comet = "rbxassetid://97641885073649",
	Noise = "rbxassetid://98491956885523",
	Supernova = "rbxassetid://83408422703072",
	-- Les trois motifs de surface de Roblox (tirés de studs.dds de Studio), en calques transparents
	Studs = "rbxassetid://99589690361139", -- picots en relief : cartes et boutons
	Inlets = "rbxassetid://111117400172519", -- picots en creux : fonds de fenêtres et panneaux sombres
	Weld = "rbxassetid://73960786080130", -- croisillons : bandeaux de titre, onglets, rubans
	Robux = "rbxasset://textures/ui/common/robux.png", -- icône Robux intégrée à Roblox
	-- Boutique
	UpDrill = "rbxassetid://86154871998620",
	UpCargo = "rbxassetid://90917292816313",
	UpScanner = "rbxassetid://124687389931596",
	UpSuit = "rbxassetid://75604068902739",
	PassCargoXL = "rbxassetid://77531807677614",
	PassTurboJetpack = "rbxassetid://74692079286837",
	PassAutoCrack = "rbxassetid://78868782472712",
	PassMoney2x = "rbxassetid://130933275552247",
	PassTraining2x = "rbxassetid://95560756730337",
	PassPetSlot = "rbxassetid://108524790080914",
	PassVIP = "rbxassetid://91710080668004",
	FreeBoost = "rbxassetid://76252909226674",
	PotionLuck = "rbxassetid://137531128029569",
	PotionMoney = "rbxassetid://102224284561997",
	PotionSuit = "rbxassetid://92378546874482",
	PotionMeteor = "rbxassetid://86978114973777",
	Money1 = "rbxassetid://133083710430055",
	Money2 = "rbxassetid://78320872986897",
	Money3 = "rbxassetid://124340597600892",
	Money4 = "rbxassetid://131346362295272",
	Money5 = "rbxassetid://95885845881469",
	-- Lumières (blanches, teintées par ImageColor3), dessinées par tools/fx
	FxRays = "rbxassetid://100803246971606", -- anciens rayons flous (encore la texture d'une particule de HatchFx)
	-- Rayons de lumière en 4 calques (planche « Burst », tools/fx/layered_fx.py, 16 étapes en boucle) : UIKit.rays
	-- (redessinés le même jour en faisceaux de lumière : dégradés doux, plus de pointes nettes en deux tons)
	FxBurstGlow = "rbxassetid://83122184778831",
	FxBurstRim = "rbxassetid://127434322632767",
	FxBurstMid = "rbxassetid://72507407972998",
	FxBurstCore = "rbxassetid://91228423601129",
	FxGlow = "rbxassetid://103844906730878",
	FxSparkle = "rbxassetid://138922153683020",
	-- Particules des biomes (tools/fx/make_particles.py)
	FxSnow = "rbxassetid://123520400213749",
	FxShard = "rbxassetid://121742631956253",
	FxShell = "rbxassetid://73009463028666",
}

-- Icônes dessinées partagées (src/shared/Icons.lua), utilisables aussi par UIKit.icon
for name, id in pairs(Icons.Ids) do
	if UIKit.Art[name] == nil then
		UIKit.Art[name] = id
	end
end
UIKit.setIconText = Icons.Apply

-- Image de la traînée de chaque monde (Config.Trails, même ordre), générée le 5 déc. (Index)
UIKit.TrailArt = {
	"rbxassetid://134247462953542", -- Dust
	"rbxassetid://130926418820980", -- Ice
	"rbxassetid://139150400092906", -- Magma
	"rbxassetid://101394983116873", -- Nebula
	"rbxassetid://88281145250110", -- Devourer
	"rbxassetid://92756074299846", -- Rift
	"rbxassetid://102871285232004", -- Nest
	"rbxassetid://107963976470948", -- Reef
	"rbxassetid://89550071976563", -- Storm
	"rbxassetid://120560555200534", -- Clockwork
	"rbxassetid://104487802424600", -- Candy
	"rbxassetid://109232054585637", -- Mushroom
	"rbxassetid://113831823520314", -- Jade
	"rbxassetid://132872916046698", -- Phantom
	"rbxassetid://73716498386692", -- Galaxy : traînée finale (Config.FinalTrail, numéro 15), toutes les créatures trouvées
}

-- THÈME ------------------------------------------------------------------
UIKit.Font = Theme.Font
UIKit.Ink = Color3.fromRGB(255, 255, 255)
UIKit.Outline = Color3.fromRGB(22, 22, 32)
UIKit.Panel = Color3.fromRGB(44, 46, 58)
-- Paires (haut, bas) des dégradés de boutons
UIKit.Colors = {
	Green = { Color3.fromRGB(176, 245, 70), Color3.fromRGB(70, 196, 40) },
	Blue = { Color3.fromRGB(110, 205, 255), Color3.fromRGB(30, 120, 235) },
	Purple = { Color3.fromRGB(225, 150, 255), Color3.fromRGB(150, 70, 230) },
	Pink = { Color3.fromRGB(255, 160, 210), Color3.fromRGB(235, 70, 150) },
	Orange = { Color3.fromRGB(255, 205, 100), Color3.fromRGB(245, 130, 30) },
	Red = { Color3.fromRGB(255, 110, 100), Color3.fromRGB(210, 30, 40) },
	Gold = { Color3.fromRGB(255, 232, 110), Color3.fromRGB(240, 170, 20) },
	Teal = { Color3.fromRGB(120, 245, 240), Color3.fromRGB(30, 180, 200) },
	Dark = { Color3.fromRGB(70, 74, 92), Color3.fromRGB(40, 42, 54) },
	Grey = { Color3.fromRGB(165, 170, 186), Color3.fromRGB(104, 108, 126) },
	White = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(212, 218, 236) }, -- bouton EQUIP de l'atelier (2 déc.)
}
UIKit.Money = Color3.fromRGB(120, 245, 80)

-- OUTILS ------------------------------------------------------------------

function UIKit.new(class: string, props: { [string]: any }?, children: { Instance }?): any
	local o = Instance.new(class)
	local parent = nil
	for k, v in pairs(props or {}) do
		if k == "Parent" then
			parent = v
		else
			(o :: any)[k] = v
		end
	end
	for _, c in ipairs(children or {}) do
		c.Parent = o
	end
	if parent then
		o.Parent = parent
	end
	return o
end
local new = UIKit.new

-- Style des jeux d'œufs : angles droits partout (pas de coins arrondis). On garde la fonction
-- (et son paramètre, ignoré) pour que tous les écrans passent au même style d'un coup.
function UIKit.corner(_radius: number?): UICorner
	return new("UICorner", { CornerRadius = UDim.new(0, 0) })
end

-- Bordure épaisse et nette (angles vifs), un peu plus grasse que la valeur demandée
UIKit.BorderBoost = 1.5
function UIKit.stroke(thickness: number?, color: Color3?): UIStroke
	return new("UIStroke", {
		Thickness = (thickness or 3) + UIKit.BorderBoost,
		Color = color or UIKit.Outline,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Miter,
	})
end

function UIKit.gradient(top: Color3, bottom: Color3): UIGradient
	return new("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = 90 })
end

-- Texte du style « jeu d'œufs » : blanc, gras, épais contour sombre
function UIKit.text(props: { [string]: any }): TextLabel
	local strokeSize = (props.Stroke or 2.5) + 0.5
	props.Stroke = nil
	local t = new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = UIKit.Font,
		TextColor3 = UIKit.Ink,
		TextScaled = true,
	})
	for k, v in pairs(props) do
		if k ~= "Parent" then
			(t :: any)[k] = v
		end
	end
	new("UIStroke", { Thickness = strokeSize, Color = UIKit.Outline, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, LineJoinMode = Enum.LineJoinMode.Round, Parent = t })
	t.Parent = props.Parent
	-- « {Egg} texte » : icône dessinée devant le texte
	if type(props.Text) == "string" and string.find(props.Text, "^{%w+}") then
		Icons.Apply(t, props.Text)
	end
	return t
end

function UIKit.icon(art: string, props: { [string]: any }?): ImageLabel
	local i = new("ImageLabel", { BackgroundTransparency = 1, Image = UIKit.Art[art] or art, ScaleType = Enum.ScaleType.Fit })
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			(i :: any)[k] = v
		end
	end
	i.Parent = (props or {}).Parent
	return i
end

-- Échelle de l'interface selon la taille de l'écran (téléphone → grand écran)
-- factor (facultatif) : taille en plus, multipliée (ex. 0,8 pour un coin d'écran plus discret)
function UIKit.autoScale(root: GuiObject | ScreenGui, factor: number?)
	local scale = new("UIScale", { Parent = root })
	local function update()
		local v = Workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(math.min(v.X / 1280, v.Y / 760), 0.55, 1.25) * (factor or 1)
	end
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	update()
	return scale
end

-- ANIMATIONS ---------------------------------------------------------------

local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end
UIKit.tween = tween

local function scaleOf(g: GuiObject): UIScale
	local s = g:FindFirstChild("AnimScale") :: UIScale?
	if not s then
		s = new("UIScale", { Name = "AnimScale", Parent = g })
	end
	return s :: UIScale
end

-- Apparition en « pop » avec un petit rebond
function UIKit.popIn(g: GuiObject, delay: number?)
	local s = scaleOf(g)
	s.Scale = 0.4
	task.delay(delay or 0, function()
		tween(s, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
end

-- Petit rebond ponctuel (quand une valeur change)
function UIKit.bump(g: GuiObject, amount: number?)
	local s = scaleOf(g)
	s.Scale = 1 + (amount or 0.12)
	tween(s, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- Tremblement (soute pleine, erreur). 7 déc. : l'angle de départ est gardé tant que ça tremble ; avant, un
-- 2e tremblement pendant le 1er partait d'un angle penché, et à force de cliquer le texte restait de travers.
local shaking: { [GuiObject]: { base: number, run: number } } = {}
function UIKit.shake(g: GuiObject)
	local s = shaking[g]
	if not s then
		s = { base = g.Rotation, run = 0 }
		shaking[g] = s
	end
	s.run += 1
	local run = s.run
	task.spawn(function()
		for _, r in ipairs({ -6, 6, -4, 4, -2, 0 }) do
			if s.run ~= run then
				return -- un tremblement plus récent a pris la main
			end
			g.Rotation = s.base + r
			task.wait(0.04)
		end
		if s.run == run then
			g.Rotation = s.base
			shaking[g] = nil
		end
	end)
end

-- Reflet qui balaie un bouton de gauche à droite, de temps en temps
function UIKit.shine(g: GuiObject, every: number?)
	local band = new("Frame", {
		Name = "Shine",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0,
		ZIndex = g.ZIndex + 1,
		Parent = g,
	}, { UIKit.corner(), })
	local grad = new("UIGradient", {
		Rotation = 20,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.42, 1),
			NumberSequenceKeypoint.new(0.5, 0.55),
			NumberSequenceKeypoint.new(0.58, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Offset = Vector2.new(-1, 0),
		Parent = band,
	})
	task.spawn(function()
		while band.Parent do
			grad.Offset = Vector2.new(-1, 0)
			tween(grad, 0.7, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine)
			task.wait((every or 4) + math.random() * 2)
		end
	end)
	return band
end

-- Compteur qui défile jusqu'à sa nouvelle valeur (un seul défilement à la fois par texte)
local countTokens: { [TextLabel]: {} } = setmetatable({}, { __mode = "k" }) :: any
function UIKit.countTo(label: TextLabel, from: number, to: number, format: (number) -> string, duration: number?)
	local token = {}
	countTokens[label] = token
	task.spawn(function()
		local d = duration or 0.5
		local t0 = os.clock()
		while os.clock() - t0 < d do
			if countTokens[label] ~= token then
				return
			end
			local a = (os.clock() - t0) / d
			a = 1 - (1 - a) ^ 3
			label.Text = format(from + (to - from) * a)
			task.wait()
		end
		if countTokens[label] == token then
			label.Text = format(to)
		end
	end)
end

-- COMPOSANTS ---------------------------------------------------------------

-- Pastille rouge « ! » qui pulse, en haut à droite d'un bouton
function UIKit.badge(parent: GuiObject, text: string?): Frame
	local b = new("Frame", {
		Name = "Badge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(30, 30),
		Position = UDim2.new(1, -4, 0, 4),
		BackgroundColor3 = Color3.fromRGB(235, 40, 50),
		ZIndex = parent.ZIndex + 5,
		Visible = false,
		Parent = parent,
	}, { UIKit.corner(15), UIKit.stroke(2.5, Color3.new(1, 1, 1)) })
	UIKit.text({ Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), Text = text or "!", ZIndex = b.ZIndex + 1, Stroke = 1.5, Parent = b })
	task.spawn(function()
		local s = scaleOf(b)
		while b.Parent do
			if b.Visible then
				tween(s, 0.45, { Scale = 1.18 }, Enum.EasingStyle.Sine)
				task.wait(0.45)
				tween(s, 0.45, { Scale = 1 }, Enum.EasingStyle.Sine)
			end
			task.wait(0.5)
		end
	end)
	return b
end

-- Rend un bouton vivant : se soulève au survol, s'écrase à l'appui
function UIKit.juice(button: GuiButton)
	local s = scaleOf(button)
	button.MouseEnter:Connect(function()
		tween(s, 0.15, { Scale = 1.06 })
	end)
	button.MouseLeave:Connect(function()
		tween(s, 0.15, { Scale = 1 })
	end)
	button.MouseButton1Down:Connect(function()
		tween(s, 0.08, { Scale = 0.9 })
	end)
	button.MouseButton1Up:Connect(function()
		tween(s, 0.3, { Scale = 1.06 }, Enum.EasingStyle.Back)
	end)
end

-- Gros bouton « pilule » : dégradé, contour noir, ombre, icône qui déborde à gauche
function UIKit.menuButton(props: { name: string, text: string, art: string, color: string, size: UDim2?, parent: Instance? }): (TextButton, Frame)
	local colors = UIKit.Colors[props.color] or UIKit.Colors.Green
	local holder = new("Frame", { Name = props.name, Size = props.size or UDim2.fromOffset(210, 64), BackgroundTransparency = 1, Parent = props.parent })
	-- Ombre portée
	new("Frame", {
		Name = "Shadow",
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 5),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.55,
		Parent = holder,
	}, { UIKit.corner(16) })
	local b = new("TextButton", {
		Name = "Button",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Text = "",
		Parent = holder,
	}, { UIKit.corner(16), UIKit.stroke(3.5), UIKit.gradient(colors[1], colors[2]) })
	UIKit.studs(b, 0.37, "Studs", 20, "button")
	-- Reflet clair sur le haut
	new("Frame", {
		Name = "Gloss",
		Size = UDim2.new(1, -16, 0.38, 0),
		Position = UDim2.fromOffset(8, 5),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.7,
		Parent = b,
	}, { UIKit.corner(10) })
	UIKit.icon(props.art, { Size = UDim2.fromOffset(78, 78), Position = UDim2.new(0, -18, 0.5, -42), ZIndex = 3, Parent = b })
	UIKit.text({ Size = UDim2.new(1, -78, 0.62, 0), Position = UDim2.new(0, 68, 0.19, 0), Text = props.text, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3, Stroke = 3, Parent = b })
	UIKit.shine(b, 5)
	UIKit.juice(b)
	return b, UIKit.badge(b)
end

-- Petit bouton rond avec une icône (réglages, raccourcis)
function UIKit.roundButton(props: { name: string, art: string, color: string?, size: number?, parent: Instance? }): TextButton
	local colors = UIKit.Colors[props.color or "Dark"]
	local size = props.size or 58
	local b = new("TextButton", {
		Name = props.name,
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Text = "",
		Parent = props.parent,
	}, { UIKit.corner(size / 2), UIKit.stroke(3), UIKit.gradient(colors[1], colors[2]) })
	UIKit.studs(b, 0.45, "Studs", 16, "button").UICorner.CornerRadius = UDim.new(0.5, 0)
	UIKit.icon(props.art, { Size = UDim2.fromScale(0.82, 0.82), Position = UDim2.fromScale(0.09, 0.07), ZIndex = 2, Parent = b })
	UIKit.juice(b)
	return b
end

-- Pilule d'information (soute, minuteur) : fond sombre, contour noir, icône à gauche
function UIKit.pill(props: { name: string, art: string, size: UDim2?, parent: Instance? }): (Frame, TextLabel)
	local f = new("Frame", {
		Name = props.name,
		Size = props.size or UDim2.fromOffset(190, 52),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = props.parent,
	}, { UIKit.corner(26), UIKit.stroke(3), UIKit.gradient(UIKit.Colors.Dark[1], UIKit.Colors.Dark[2]) })
	UIKit.icon(props.art, { Size = UDim2.fromOffset(64, 64), Position = UDim2.new(0, -14, 0.5, -34), ZIndex = 2, Parent = f })
	local t = UIKit.text({ Size = UDim2.new(1, -66, 0.7, 0), Position = UDim2.new(0, 54, 0.15, 0), Text = "", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 2, Parent = f })
	return f, t
end

-- Jauge verticale (jetpack, oxygène, bruit)
function UIKit.gauge(props: { name: string, art: string, color: string, height: number?, parent: Instance? }): (Frame, Frame)
	local colors = UIKit.Colors[props.color]
	local h = props.height or 150
	local holder = new("Frame", { Name = props.name, Size = UDim2.fromOffset(46, h + 40), BackgroundTransparency = 1, Parent = props.parent })
	local back = new("Frame", {
		Name = "Back",
		Size = UDim2.fromOffset(26, h),
		Position = UDim2.fromOffset(10, 0),
		BackgroundColor3 = UIKit.Colors.Dark[2],
		Parent = holder,
	}, { UIKit.corner(13), UIKit.stroke(3) })
	local fill = new("Frame", {
		Name = "Fill",
		AnchorPoint = Vector2.new(0, 1),
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = back,
	}, { UIKit.corner(13), UIKit.gradient(colors[1], colors[2]) })
	UIKit.icon(props.art, { Size = UDim2.fromOffset(46, 46), Position = UDim2.fromOffset(0, h - 6), ZIndex = 3, Parent = holder })
	return holder, fill
end

-- EFFETS ET LUMIÈRES -----------------------------------------------------------
-- Une seule boucle anime tout ; un effet ne tourne que si son écran est affiché.

type Animator = { obj: Instance, gui: ScreenGui?, fn: (number, number) -> () }
local animators: { Animator } = {}

function UIKit.every(obj: Instance, fn: (number, number) -> ())
	table.insert(animators, { obj = obj, gui = obj:FindFirstAncestorOfClass("ScreenGui"), fn = fn })
end

RunService.RenderStepped:Connect(function(dt)
	local t = os.clock()
	local i = 1
	while i <= #animators do
		local a = animators[i]
		if not a.obj.Parent then
			-- L'objet a été détruit : on retire son animation
			animators[i] = animators[#animators]
			animators[#animators] = nil
		else
			if not a.gui then
				a.gui = a.obj:FindFirstAncestorOfClass("ScreenGui")
			end
			if a.gui and a.gui.Enabled then
				a.fn(t, dt)
			end
			i += 1
		end
	end
end)

local function centerOf(g: GuiObject): UDim2
	return g.Position
		+ UDim2.new(g.Size.X.Scale * (0.5 - g.AnchorPoint.X), g.Size.X.Offset * (0.5 - g.AnchorPoint.X), g.Size.Y.Scale * (0.5 - g.AnchorPoint.Y), g.Size.Y.Offset * (0.5 - g.AnchorPoint.Y))
end
UIKit.centerOf = centerOf

-- Rayons de lumière derrière une illustration.
-- 30 nov. : refaits. Avant, une seule image floue de 12 rayons tous pareils, qu'on faisait pivoter : elle
-- faisait tache à côté du reste (effets dessinés en 4 calques, interface à bords nets), et une image qui pivote
-- n'est pas rognée par son panneau. Maintenant ce sont les 4 calques de la planche « Burst » empilés (halo,
-- silhouette, milieu plus clair, cœur presque blanc) : des rayons larges et fins dessinés à la main, en deux
-- tons, qui s'allongent et se rétractent en vague autour du centre, avec de petites étoiles qui scintillent.
-- Rien ne pivote : on passe les 16 étapes de la planche en boucle (speed règle la cadence, comme avant).
-- Retouche du même jour : les pointes nettes en deux tons faisaient « dessin », pas « lumière ». Les calques sont
-- maintenant des faisceaux en dégradé (clairs sur leur axe, éteints sur les côtés et vers le bout) qui respirent
-- chacun à son rythme, autour d'un halo : la couleur au large, puis plus clair, puis blanc au cœur.
-- L'objet renvoyé est le calque de halo : changer sa couleur (ImageColor3) ou le cacher agit sur les 4 calques.
local BURST_FRAME = Vector2.new(256, 256)
function UIKit.rays(parent: GuiObject, props: { color: Color3?, size: number?, speed: number?, transparency: number?, position: UDim2?, z: number? }): ImageLabel
	local size = (props.size or 200) * 1.35 -- les faisceaux s'éteignent avant le bord de l'image
	local z = props.z or parent.ZIndex
	local base = math.max(0, (props.transparency or 0.3) - 0.15) -- des dégradés : moins de matière qu'un aplat
	local r = new("ImageLabel", {
		Name = "Rays",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = props.position or UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Image = UIKit.Art.FxBurstGlow,
		ImageRectSize = BURST_FRAME,
		ImageColor3 = props.color or Color3.fromRGB(255, 240, 170),
		ImageTransparency = 1 - (1 - base) * 0.5,
		ZIndex = z,
		Parent = parent,
	})
	local layers: { ImageLabel } = {}
	for i, name in ipairs({ "Rim", "Mid", "Core" }) do
		layers[i] = new("ImageLabel", {
			Name = name,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = UIKit.Art["FxBurst" .. name],
			ImageRectSize = BURST_FRAME,
			ImageTransparency = base,
			ZIndex = z,
			Parent = r,
		})
	end
	local loop = math.clamp(30 / math.max(1, math.abs(props.speed or 18)), 0.8, 2.6) -- secondes pour les 16 étapes
	local phase = math.random()
	local frame = -1
	local white = Color3.new(1, 1, 1)
	UIKit.every(r, function(t)
		local f = math.floor((t / loop + phase) % 1 * 16)
		if f ~= frame then
			frame = f
			local off = Vector2.new((f % 4) * BURST_FRAME.X, (f // 4) * BURST_FRAME.Y)
			r.ImageRectOffset = off
			for _, l in ipairs(layers) do
				l.ImageRectOffset = off
			end
		end
		-- la couleur vient du calque de halo (certains écrans la changent en route) ; l'ensemble respire un peu
		local c = r.ImageColor3
		local a = math.clamp(base + 0.08 * math.sin(t * 2 + phase * 10), 0, 1)
		r.ImageTransparency = 1 - (1 - a) * 0.5
		layers[1].ImageColor3 = c
		layers[1].ImageTransparency = a
		layers[2].ImageColor3 = c:Lerp(white, 0.55)
		layers[2].ImageTransparency = a
		layers[3].ImageColor3 = c:Lerp(white, 0.92)
		layers[3].ImageTransparency = a
	end)
	return r
end

-- Halo de lumière doux qui respire
function UIKit.glow(parent: GuiObject, props: { color: Color3?, size: number?, transparency: number?, position: UDim2?, z: number?, pulse: number? }): ImageLabel
	local size = props.size or 160
	local g = new("ImageLabel", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = props.position or UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Image = UIKit.Art.FxGlow,
		ImageColor3 = props.color or Color3.new(1, 1, 1),
		ImageTransparency = props.transparency or 0.35,
		ZIndex = props.z or parent.ZIndex,
		Parent = parent,
	})
	local pulse = props.pulse or 0.08
	local phase = math.random() * 10
	UIKit.every(g, function(t)
		local k = 1 + pulse * math.sin(t * 2.4 + phase)
		g.Size = UDim2.fromOffset(size * k, size * k)
	end)
	return g
end

-- Étincelles qui scintillent à des endroits au hasard sur un élément
function UIKit.sparkles(parent: GuiObject, props: { count: number?, color: Color3?, size: number?, z: number? })
	local base = props.size or 22
	for _ = 1, props.count or 3 do
		local s = new("ImageLabel", {
			Name = "Sparkle",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(0, 0),
			BackgroundTransparency = 1,
			Image = UIKit.Art.FxSparkle,
			ImageColor3 = props.color or Color3.new(1, 1, 1),
			ZIndex = props.z or parent.ZIndex + 5,
			Parent = parent,
		})
		local start, len, size = os.clock() + math.random() * 2, 1, base
		local function reset(t: number)
			start = t + math.random() * 1.6
			len = 0.9 + math.random() * 0.9
			size = base * (0.6 + math.random() * 0.7)
			s.Position = UDim2.fromScale(0.08 + math.random() * 0.84, 0.06 + math.random() * 0.7)
		end
		reset(os.clock())
		UIKit.every(s, function(t)
			local k = (t - start) / len
			if k >= 1 then
				reset(t)
				k = 0
			end
			if k <= 0 then
				s.Size = UDim2.fromOffset(0, 0)
				return
			end
			local v = math.sin(k * math.pi)
			s.Size = UDim2.fromOffset(size * v, size * v)
			s.Rotation = k * 120
		end)
	end
end

-- Flottement : monte et descend doucement en se balançant
function UIKit.float(g: GuiObject, amp: number?, rot: number?, speed: number?, phase: number?)
	local base = g.Position
	local baseRot = g.Rotation
	local a, r, sp = amp or 5, rot or 3, speed or 2
	local ph = phase or math.random() * 10
	UIKit.every(g, function(t)
		g.Position = base + UDim2.fromOffset(0, math.sin(t * sp + ph) * a)
		g.Rotation = baseRot + math.sin(t * sp * 0.5 + ph) * r
	end)
end

-- Balancement (pastilles, titres)
function UIKit.wiggle(g: GuiObject, amp: number?, speed: number?)
	local baseRot = g.Rotation
	local ph = math.random() * 10
	UIKit.every(g, function(t)
		g.Rotation = baseRot + math.sin(t * (speed or 3) + ph) * (amp or 4)
	end)
end

-- Contour brillant : un reflet fait le tour du contour noir (doré, arc-en-ciel...)
UIKit.GoldShine = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 190, 40)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 240, 150)),
	ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(255, 240, 150)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 190, 40)),
})
UIKit.Rainbow = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)),
	ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 200, 60)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(120, 240, 90)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(80, 200, 255)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(190, 110, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 90, 90)),
})
function UIKit.shinyStroke(g: GuiObject, colors: ColorSequence?, thickness: number?, speed: number?)
	local stroke = g:FindFirstChildOfClass("UIStroke")
	if not stroke then
		stroke = UIKit.stroke(thickness or 4)
		stroke.Parent = g
	end
	local s = stroke :: UIStroke
	s.Color = Color3.new(1, 1, 1)
	s.Thickness = thickness or s.Thickness + 1
	local grad = new("UIGradient", { Color = colors or UIKit.GoldShine, Parent = s })
	UIKit.every(grad, function(t)
		grad.Rotation = (t * (speed or 90)) % 360
	end)
end

-- Texte qui brille : une bande claire balaie les lettres de temps en temps
function UIKit.shinyText(label: TextLabel, color: Color3)
	label.TextColor3 = Color3.new(1, 1, 1)
	local light = color:Lerp(Color3.new(1, 1, 1), 0.75)
	local grad = new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, color),
			ColorSequenceKeypoint.new(0.42, color),
			ColorSequenceKeypoint.new(0.5, light),
			ColorSequenceKeypoint.new(0.58, color),
			ColorSequenceKeypoint.new(1, color),
		}),
		Parent = label,
	})
	local ph = math.random() * 3
	UIKit.every(grad, function(t)
		-- Balayage d'une seconde toutes les 3 secondes
		local k = ((t + ph) % 3) / 1
		grad.Offset = Vector2.new(if k < 1 then -1 + 2 * k else 1, 0)
	end)
end

-- Lumière qui pulse derrière un bouton (« achète-moi ! ») ; renvoie le halo pour l'allumer ou l'éteindre
function UIKit.buttonGlow(button: GuiObject, color: Color3?): ImageLabel
	local parent = button.Parent :: GuiObject
	local g = new("ImageLabel", {
		Name = "ButtonGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = centerOf(button),
		Size = button.Size + UDim2.fromOffset(70, 60),
		BackgroundTransparency = 1,
		Image = UIKit.Art.FxGlow,
		ImageColor3 = color or Color3.fromRGB(170, 255, 90),
		ZIndex = button.ZIndex - 1,
		Parent = parent,
	})
	local ph = math.random() * 10
	UIKit.every(g, function(t)
		g.ImageTransparency = 0.25 + 0.35 * (0.5 + 0.5 * math.sin(t * 4 + ph))
	end)
	return g
end

-- Explosion de lumière et d'étincelles (achat, niveau gagné)
function UIKit.burst(parent: GuiObject, at: UDim2?, color: Color3?)
	local c = color or Color3.fromRGB(255, 230, 120)
	local pos = at or UDim2.fromScale(0.5, 0.45)
	local z = parent.ZIndex + 10
	local flash = new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = UDim2.fromOffset(40, 40),
		BackgroundTransparency = 1,
		Image = UIKit.Art.FxGlow,
		ImageColor3 = c,
		ZIndex = z,
		Parent = parent,
	})
	tween(flash, 0.5, { Size = UDim2.fromOffset(300, 300), ImageTransparency = 1 })
	local rays = new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = UDim2.fromOffset(60, 60),
		BackgroundTransparency = 1,
		Image = UIKit.Art.FxBurstRim,
		ImageRectSize = BURST_FRAME,
		ImageColor3 = c,
		ZIndex = z,
		Parent = parent,
	})
	tween(rays, 0.7, { Size = UDim2.fromOffset(260, 260), Rotation = 90, ImageTransparency = 1 })
	for i = 1, 12 do
		local a = (i / 12) * math.pi * 2 + math.random() * 0.4
		local d = 70 + math.random() * 70
		local size = 14 + math.random() * 16
		local s = new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = pos,
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			Image = UIKit.Art.FxSparkle,
			ImageColor3 = if i % 2 == 0 then Color3.new(1, 1, 1) else c,
			ZIndex = z + 1,
			Parent = parent,
		})
		tween(s, 0.55 + math.random() * 0.25, {
			Position = pos + UDim2.fromOffset(math.cos(a) * d, math.sin(a) * d),
			Rotation = 180,
			Size = UDim2.fromOffset(0, 0),
		}, Enum.EasingStyle.Quart)
		Debris:AddItem(s, 1)
	end
	Debris:AddItem(flash, 0.6)
	Debris:AddItem(rays, 0.8)
end

-- Carte qui grossit et s'éclaircit au survol de la souris (voile blanc sur le fond, sous l'image
-- et le texte, comme dans Break and Steal an Egg)
-- (pas de rotation : elle désactiverait le rognage des rayons de la carte)
function UIKit.hoverCard(card: GuiObject)
	if card:FindFirstChild("HoverLight") then
		return
	end
	local s = scaleOf(card)
	local stroke = card:FindFirstChildOfClass("UIStroke")
	local thickness = if stroke then stroke.Thickness else 0
	local light = new("Frame", {
		Name = "HoverLight",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = card.ZIndex + 1,
		Parent = card,
	}, { UIKit.corner() })
	card.MouseEnter:Connect(function()
		tween(s, 0.18, { Scale = 1.05 }, Enum.EasingStyle.Back)
		tween(light, 0.1, { BackgroundTransparency = 0.78 })
		if stroke then
			tween(stroke, 0.15, { Thickness = thickness + 2 })
		end
	end)
	card.MouseLeave:Connect(function()
		tween(s, 0.2, { Scale = 1 })
		tween(light, 0.2, { BackgroundTransparency = 1 })
		if stroke then
			tween(stroke, 0.2, { Thickness = thickness })
		end
	end)
end

-- Soleil de rayons lent derrière l'illustration d'une carte (rogné par la carte)
-- center : position du centre dans la carte
function UIKit.sunburst(card: GuiObject, center: UDim2, size: number, color: Color3?): ImageLabel
	local layer = UIKit.fxLayer(card)
	-- le calque est décalé de 4 px dans la carte
	local pos = center - UDim2.fromOffset(4, 4)
	UIKit.glow(layer, { color = color or Color3.new(1, 1, 1), size = size * 0.75, transparency = 0.35, position = pos, z = layer.ZIndex, pulse = 0.05 })
	return UIKit.rays(layer, { color = color or Color3.new(1, 1, 1), size = size, speed = 7, transparency = 0.42, position = pos, z = layer.ZIndex })
end

-- Bouton arc-en-ciel qui défile lentement (l'offre la plus grosse)
function UIKit.rainbowButton(grad: UIGradient)
	grad.Color = UIKit.Rainbow
	grad.Rotation = 0
	UIKit.every(grad, function(t)
		grad.Offset = Vector2.new(math.sin(t * 0.8) * 0.25, 0)
	end)
end

-- Calque rogné à l'intérieur d'une carte, pour que rayons et halos ne débordent pas
function UIKit.fxLayer(card: GuiObject): Frame
	local existing = card:FindFirstChild("Fx")
	if existing then
		return existing :: Frame
	end
	return new("Frame", {
		Name = "Fx",
		Size = UDim2.new(1, -8, 1, -8),
		Position = UDim2.fromOffset(4, 4),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = card.ZIndex + 1,
		Parent = card,
	})
end

-- Poussières lumineuses qui montent lentement dans un panneau (fond vivant)
function UIKit.dust(parent: GuiObject, count: number?, color: Color3?)
	local box = new("Frame", {
		Name = "Dust",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = parent.ZIndex,
		Parent = parent,
	})
	for _ = 1, count or 14 do
		local size = 6 + math.random() * 14
		local d = new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			Image = UIKit.Art.FxGlow,
			ImageColor3 = color or Color3.fromRGB(150, 220, 255),
			ImageTransparency = 0.35,
			ZIndex = parent.ZIndex,
			Parent = box,
		})
		local x, speed, ph = math.random(), 0.03 + math.random() * 0.05, math.random()
		UIKit.every(d, function(t)
			local y = 1.05 - ((t * speed + ph) % 1) * 1.1
			d.Position = UDim2.fromScale(x + math.sin(t + ph * 6) * 0.015, y)
		end)
	end
	return box
end

-- Flou de la scène derrière les fenêtres (le monde se met en retrait)
local blur: BlurEffect? = nil
local openWindows = 0
function UIKit.setBlur(on: boolean)
	openWindows = math.max(0, openWindows + (if on then 1 else -1))
	if not blur or not blur.Parent then
		blur = new("BlurEffect", { Name = "UIBlur", Size = 0, Parent = Lighting })
	end
	tween(blur :: BlurEffect, 0.3, { Size = if openWindows > 0 then 14 else 0 })
end

-- FENÊTRES ET CARTES ---------------------------------------------------------

-- Motif de surface Roblox discret, en mosaïque, posé sur un panneau ou un bouton.
-- pattern : "Studs" (relief, par défaut), "Inlets" (creux) ou "Weld" (croisillons) ; tile : taille d'une tuile
-- role : "panel" (panneau, carte, barre d'objets : par défaut), "header" (bandeau de titre) ou "button".
-- Config.UI.Studs décide quels rôles gardent leurs picots ; on peut changer en jeu (attribut StudsMode
-- du joueur, ou UIKit.setStuds) pour comparer avec et sans.
-- (les images portent l'étiquette STUDS_TAG et leur rôle en attribut : une table à clés faibles
-- perdrait des images encore affichées)
local STUDS_TAG = "UIStuds"
UIKit.StudsMode = Config.UI.Studs

local function studsShown(role: string): boolean
	local mode = UIKit.StudsMode
	return mode == "All" or (mode == "Titles" and role ~= "panel")
end

function UIKit.studs(parent: GuiObject, transparency: number?, pattern: string?, tile: number?, role: string?): ImageLabel
	local size = tile or 28
	local kind = role or "panel"
	local image = new("ImageLabel", {
		Name = "Studs",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = UIKit.Art[pattern or "Studs"],
		ImageTransparency = transparency or 0.55,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(size, size),
		ZIndex = parent.ZIndex,
		Visible = studsShown(kind),
		Parent = parent,
	}, { UIKit.corner(14) })
	image:SetAttribute("Role", kind)
	CollectionService:AddTag(image, STUDS_TAG)
	return image
end

-- Change le réglage des picots tout de suite, sur toute l'interface déjà affichée
function UIKit.setStuds(mode: string)
	if mode ~= "All" and mode ~= "Titles" and mode ~= "None" then
		return
	end
	UIKit.StudsMode = mode
	for _, image in ipairs(CollectionService:GetTagged(STUDS_TAG)) do
		if image:IsA("GuiObject") then
			image.Visible = studsShown((image:GetAttribute("Role") or "panel") :: string)
		end
	end
end
Players.LocalPlayer:GetAttributeChangedSignal("StudsMode"):Connect(function()
	local mode = Players.LocalPlayer:GetAttribute("StudsMode")
	if type(mode) == "string" then
		UIKit.setStuds(mode)
	end
end)

export type Window = {
	gui: ScreenGui,
	frame: Frame,
	body: ScrollingFrame,
	header: Frame,
	holder: Frame, -- support à l'échelle de l'écran (on peut le décaler)
	rig: Frame, -- ce qui s'anime à l'ouverture : la fenêtre et ce qu'on accroche autour (navigation)
	onOpen: { () -> () }, -- lancés à chaque ouverture, après la mise en place (ex. icônes en cascade)
	open: (prepare: (() -> ())?) -> (),
	close: () -> (),
	isOpen: () -> boolean,
}

-- Grande fenêtre : bandeau de titre en dégradé à reflets, croix rouge, corps sombre à picots qui défile
-- Fenêtres créées, par nom (props.name) : pour les fermer d'ailleurs (ex. en quittant le tapis d'un stand)
UIKit.Windows = {} :: { [string]: Window }

function UIKit.window(props: { name: string, title: string, color: string, size: Vector2? }): Window
	local size = props.size or Vector2.new(880, 600)
	local colors = UIKit.Colors[props.color] or UIKit.Colors.Green
	local gui = new("ScreenGui", {
		Name = props.name,
		ResetOnSpawn = false,
		DisplayOrder = 10,
		IgnoreGuiInset = true,
		Enabled = false,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local dim = new("TextButton", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Selectable = false, -- la manette ne doit pas s'arrêter sur le fond
		Parent = gui,
	})
	-- Le cadre extérieur porte l'échelle écran, la fenêtre porte l'animation (deux UIScale distincts)
	local holder = new("Frame", {
		Name = "Holder",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	-- Échelle écran, bornée par la place réelle (5 déc.) : sur un petit téléphone (Galaxy A06), l'échelle
	-- minimale de autoScale (0,55) faisait dépasser la fenêtre en haut et coupait la croix. La croix dépasse
	-- d'environ 42 au-dessus de la fenêtre ; la navigation de côté (sideNav) ajoute sa largeur (attribut NavW).
	local fit = new("UIScale", { Parent = holder })
	local function refit()
		local v = Workspace.CurrentCamera.ViewportSize
		local s = math.clamp(math.min(v.X / 1280, v.Y / 760), 0.55, 1.25)
		local room = gui.AbsoluteSize
		if room.Y > 0 then
			local navW = (holder:GetAttribute("NavW") or 0) :: number
			s = math.min(s, (room.Y - 12) / (size.Y + 56), (room.X - 12) / (size.X + navW + 24))
		end
		fit.Scale = s
	end
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refit)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
	holder:GetAttributeChangedSignal("NavW"):Connect(refit)
	refit()
	-- Le support porte l'échelle écran ; le « rig » porte l'animation (un seul UIScale par objet)
	local rig = new("Frame", { Name = "Rig", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = holder })
	local motion = new("UIScale", { Name = "Motion", Parent = rig })
	local frame = new("Frame", {
		Name = "Window",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = UIKit.Panel,
		Parent = rig,
	}, { UIKit.corner(18), UIKit.stroke(5) })
	-- Bouton invisible tout au fond de la fenêtre : un clic sur une image, un texte ou entre deux cartes
	-- s'arrête ici au lieu de traverser jusqu'au fond (Dim), qui fermait la fenêtre (1er déc.). On ne ferme
	-- plus qu'avec la croix ou en cliquant en dehors.
	new("TextButton", {
		Name = "Blocker",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		Parent = frame,
	})
	UIKit.studs(frame, 0.47, "Inlets", 30)
	-- manette : la sélection reste dans la fenêtre (onglets de côté compris : ils sont dans « rig »)
	rig.SelectionGroup = true
	-- Fond vivant : poussières lumineuses qui montent
	UIKit.dust(frame, 16)
	-- Bandeau de titre
	local header = new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 84),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = frame,
	}, { UIKit.corner(18), UIKit.stroke(5), UIKit.gradient(colors[1], colors[2]) })
	-- Reflets en diagonale qui glissent lentement
	for i, x in ipairs({ 0.56, 0.64, 0.69 }) do
		local band = new("Frame", {
			Size = UDim2.new(0, if i == 1 then 36 else 16, 1.8, 0),
			Position = UDim2.fromScale(x, -0.4),
			Rotation = 28,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.72,
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = header,
		})
		UIKit.every(band, function(t)
			band.Position = UDim2.fromScale(x + math.sin(t * 0.8) * 0.04, -0.4)
		end)
	end
	UIKit.studs(header, 0.53, "Weld", 34, "header")
	-- Lueur derrière le titre et éclat qui balaie le bandeau
	UIKit.glow(header, { size = 260, position = UDim2.new(0, 110, 0.5, 0), transparency = 0.6, z = 2 })
	UIKit.shine(header, 3)
	local title = UIKit.text({
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromScale(0.6, 0.7),
		Position = UDim2.new(0, 26, 0.5, 0),
		Text = props.title,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 4,
		Stroke = 4.5,
		Parent = header,
	})
	UIKit.float(title, 2, 1.5, 2.2)
	UIKit.sparkles(header, { count = 3, size = 26, z = 5 })
	-- Croix rouge
	local close = new("TextButton", {
		Name = "Close",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(72, 64),
		Position = UDim2.new(1, -16, 0, 10),
		BackgroundColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Text = "",
		ZIndex = 6,
		Parent = frame,
	}, { UIKit.corner(14), UIKit.stroke(4), UIKit.gradient(UIKit.Colors.Red[1], UIKit.Colors.Red[2]) })
	UIKit.text({ Size = UDim2.fromScale(0.6, 0.76), Position = UDim2.fromScale(0.2, 0.12), Text = "X", ZIndex = 7, Stroke = 4, Parent = close })
	UIKit.juice(close)
	close.MouseEnter:Connect(function()
		tween(close, 0.2, { Rotation = 10 }, Enum.EasingStyle.Back)
	end)
	close.MouseLeave:Connect(function()
		tween(close, 0.2, { Rotation = 0 })
	end)
	-- Corps qui défile
	local body = new("ScrollingFrame", {
		Name = "Body",
		Size = UDim2.new(1, -24, 1, -100),
		Position = UDim2.fromOffset(12, 92),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 10,
		ScrollBarImageColor3 = Color3.fromRGB(200, 205, 220),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 2,
		Parent = frame,
	}, {
		new("UIListLayout", {
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
		}),
		new("UIPadding", {
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 20),
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 18),
		}),
	})
	local opened = false
	local onOpen: { () -> () } = {}
	local padEntry: PadWindow = { frame = rig, close = function() end }
	-- prepare : lancé une fois la mise en page faite, avant l'animation (ex. sauter à une section)
	local function open(prepare: (() -> ())?)
		if opened then
			return
		end
		opened = true
		gui.Enabled = true
		Sfx.Play("Open")
		if prepare then
			task.wait()
			prepare()
		end
		dim.BackgroundTransparency = 1
		tween(dim, 0.2, { BackgroundTransparency = 0.6 })
		UIKit.setBlur(true)
		-- Ouverture éclair, comme les jeux d'œufs : 90 % → 100 % en 0,15 s avec un petit rebond
		-- (pas de rotation : elle désactiverait le rognage du défilement)
		rig.Position = UDim2.fromOffset(0, 14)
		motion.Scale = 0.9
		tween(rig, 0.15, { Position = UDim2.new() }, Enum.EasingStyle.Back)
		tween(motion, 0.15, { Scale = 1 }, Enum.EasingStyle.Back)
		for _, fn in ipairs(onOpen) do
			task.spawn(fn)
		end
		padOpened(padEntry)
	end
	local function closeWindow()
		if not opened then
			return
		end
		opened = false
		padClosed(padEntry)
		UIKit.setBlur(false)
		tween(dim, 0.16, { BackgroundTransparency = 1 })
		-- Fermeture : la fenêtre rétrécit en glissant un peu vers le bas, puis disparaît
		tween(rig, 0.16, { Position = UDim2.fromOffset(0, 30) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(motion, 0.16, { Scale = 0.72 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Connect(function()
			if not opened then
				gui.Enabled = false
				rig.Position = UDim2.new()
				motion.Scale = 1
			end
		end)
	end
	close.MouseButton1Click:Connect(closeWindow)
	dim.MouseButton1Click:Connect(closeWindow)
	padEntry.close = closeWindow
	local w: Window = {
		gui = gui,
		frame = frame,
		body = body,
		header = header,
		holder = holder,
		rig = rig,
		onOpen = onOpen,
		open = open,
		close = closeWindow,
		isOpen = function()
			return opened
		end,
	}
	UIKit.Windows[props.name] = w
	return w
end

export type NavItem = { key: string, text: string, art: string, color: Color3 }
export type Nav = { frame: Frame, set: (key: string) -> (), show: (key: string, visible: boolean) -> () }

-- Navigation par catégories accrochée à l'extérieur de la fenêtre, à droite (Break and Steal an Egg) :
-- grandes icônes sans bouton derrière, nom dessous, nom en couleur pour la section affichée,
-- arrivée en cascade à chaque ouverture. La fenêtre est décalée à gauche pour garder l'ensemble centré.
function UIKit.sideNav(win: Window, items: { NavItem }, onClick: (key: string) -> ()): Nav
	local W = 124
	win.holder.Position = win.holder.Position - UDim2.fromOffset(W / 2, 0)
	win.holder:SetAttribute("NavW", W) -- pour que la fenêtre et sa navigation tiennent à l'écran
	local nav = new("Frame", {
		Name = "Nav",
		Size = UDim2.new(0, W, 1, -96),
		Position = UDim2.new(1, 6, 0, 96),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = win.rig,
	}, {
		new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }),
	})
	type Entry = { button: TextButton, icon: ImageLabel, label: TextLabel, color: Color3 }
	local entries: { [string]: Entry } = {}
	local order: { Entry } = {}
	for i, item in ipairs(items) do
		local b = new("TextButton", {
			Name = item.key,
			Size = UDim2.fromOffset(W, 112),
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = i,
			ZIndex = 5,
			Parent = nav,
		})
		-- l'icône flotte dans un support fixe, pour que la cascade et le flottement ne se gênent pas
		local slot = new("Frame", { Size = UDim2.fromOffset(84, 84), Position = UDim2.new(0.5, -42, 0, 0), BackgroundTransparency = 1, ZIndex = 5, Parent = b })
		local icon = UIKit.icon(item.art, { Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = slot })
		UIKit.float(icon, 3, 4, 1.8, i * 1.3)
		local label = UIKit.text({
			Size = UDim2.new(1, 0, 0, 28),
			Position = UDim2.fromOffset(0, 80),
			Text = item.text,
			ZIndex = 7,
			Stroke = 3,
			Parent = b,
		})
		new("UITextSizeConstraint", { MaxTextSize = 24, MinTextSize = 10, Parent = label })
		local s = scaleOf(b)
		b.MouseEnter:Connect(function()
			tween(s, 0.15, { Scale = 1.12 }, Enum.EasingStyle.Back)
		end)
		b.MouseLeave:Connect(function()
			tween(s, 0.15, { Scale = 1 })
		end)
		b.MouseButton1Down:Connect(function()
			tween(s, 0.08, { Scale = 0.92 })
		end)
		b.MouseButton1Up:Connect(function()
			tween(s, 0.25, { Scale = 1.12 }, Enum.EasingStyle.Back)
		end)
		b.MouseButton1Click:Connect(function()
			Sfx.Play("Click")
			onClick(item.key)
		end)
		local e = { button = b, icon = icon, label = label, color = item.color }
		entries[item.key] = e
		table.insert(order, e)
	end
	-- Cascade : les icônes apparaissent l'une après l'autre après la fenêtre
	table.insert(win.onOpen, function()
		local k = 0
		for _, e in ipairs(order) do
			if e.button.Visible then
				local s = scaleOf(e.button)
				s.Scale = 0
				task.delay(0.08 + k * 0.07, function()
					tween(s, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
				end)
				k += 1
			end
		end
	end)
	local current: string? = nil
	return {
		frame = nav,
		set = function(key: string)
			if key == current then
				return
			end
			current = key
			for k, e in pairs(entries) do
				local on = k == key
				e.label.TextColor3 = if on then e.color else UIKit.Ink
				e.icon.ImageTransparency = if on then 0 else 0.15
				if on then
					UIKit.bump(e.icon, 0.12)
				end
			end
		end,
		show = function(key: string, visible: boolean)
			local e = entries[key]
			if e then
				e.button.Visible = visible
			end
		end,
	}
end

-- Titre de section : le nom en couleur à gauche (avec son icône si on en donne une), puis un trait qui
-- file jusqu'au bord. Net et aligné, comme les boutiques des jeux de référence (15 nov. : avant,
-- « -- Potions -- » centré et qui se balançait).
function UIKit.sectionTitle(parent: Instance, text: string, color: Color3, order: number, art: string?): Frame
	local row = new("Frame", {
		Name = "Title_" .. text,
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = parent,
	}, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }),
		new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 10) }),
	})
	if art then
		-- l'icône flotte dans un support fixe (la liste tient le support)
		local slot = new("Frame", { Name = "Icon", Size = UDim2.fromOffset(42, 42), BackgroundTransparency = 1, LayoutOrder = 1, ZIndex = 3, Parent = row })
		UIKit.float(UIKit.icon(art, { Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = slot }), 2, 3, 2)
	end
	local t = UIKit.text({
		Name = "Text",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		Text = string.upper(text),
		TextScaled = false,
		TextSize = 34,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 2,
		ZIndex = 3,
		Stroke = 4,
		Parent = row,
	})
	-- Reflet qui balaie le titre
	UIKit.shinyText(t, color)
	-- le trait prend toute la place qui reste
	new("Frame", {
		Name = "Line",
		Size = UDim2.fromOffset(20, 5),
		BackgroundColor3 = color,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		LayoutOrder = 3,
		ZIndex = 2,
		Parent = row,
	}, { new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }) })
	return row
end

-- Grille de cartes qui grandit avec son contenu
function UIKit.grid(parent: Instance, cell: Vector2, order: number): Frame
	return new("Frame", {
		Name = "Grid" .. order,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = parent,
	}, {
		new("UIGridLayout", {
			CellSize = UDim2.fromOffset(cell.X, cell.Y),
			CellPadding = UDim2.fromOffset(12, 18),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		-- Marge en haut : les pastilles penchées dépassent des cartes sans cacher le titre
		new("UIPadding", { PaddingTop = UDim.new(0, 12) }),
	})
end

-- Carte d'offre : fond en dégradé vif à picots, contour noir
function UIKit.card(props: { parent: Instance, color: string, order: number?, name: string? }): Frame
	local colors = UIKit.Colors[props.color] or UIKit.Colors.Blue
	local c = new("Frame", {
		Name = props.name or "Card",
		BackgroundColor3 = Color3.new(1, 1, 1),
		LayoutOrder = props.order or 0,
		Parent = props.parent,
	}, { UIKit.corner(14), UIKit.stroke(4), UIKit.gradient(colors[1], colors[2]) })
	UIKit.studs(c, 0.55)
	return c
end

-- Bouton de prix (vert par défaut, gris si on ne peut pas payer), avec l'icône Robux si besoin
function UIKit.priceButton(props: {
	parent: Instance,
	text: string,
	robux: boolean?,
	color: string?,
	size: UDim2?,
	position: UDim2?,
}): (TextButton, TextLabel, UIGradient)
	local colors = UIKit.Colors[props.color or "Green"]
	local grad = UIKit.gradient(colors[1], colors[2])
	local b = new("TextButton", {
		Name = "Price",
		Size = props.size or UDim2.new(1, -20, 0, 50),
		Position = props.position or UDim2.new(0, 10, 1, -60),
		BackgroundColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Text = "",
		ZIndex = 4,
		Parent = props.parent,
	}, { UIKit.corner(10), UIKit.stroke(3.5), grad })
	UIKit.studs(b, 0.41, "Studs", 18, "button")
	local row = new("Frame", { Name = "Row", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 4, Parent = b }, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	if props.robux then
		new("ImageLabel", {
			Name = "Robux",
			Size = UDim2.fromOffset(30, 30),
			BackgroundTransparency = 1,
			Image = UIKit.Art.Robux,
			ZIndex = 5,
			LayoutOrder = 1,
			Parent = row,
		})
	end
	local label = UIKit.text({
		Size = UDim2.fromOffset(0, 36),
		AutomaticSize = Enum.AutomaticSize.X,
		TextScaled = false,
		TextSize = 30,
		Text = props.text,
		ZIndex = 5,
		LayoutOrder = 2,
		Stroke = 3,
		Parent = row,
	})
	UIKit.shine(b, 6)
	UIKit.juice(b)
	return b, label, grad
end

-- Change la couleur d'un bouton de prix (vert = possible, gris = trop cher)
function UIKit.recolor(grad: UIGradient, color: string)
	local colors = UIKit.Colors[color]
	grad.Color = ColorSequence.new(colors[1], colors[2])
end

-- Petit bouton cadeau violet (offrir à un ami)
function UIKit.giftButton(parent: Instance, position: UDim2?): TextButton
	local b = new("TextButton", {
		Name = "Gift",
		Size = UDim2.fromOffset(54, 50),
		Position = position or UDim2.new(0, 10, 1, -60),
		BackgroundColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Text = "",
		ZIndex = 4,
		Parent = parent,
	}, { UIKit.corner(10), UIKit.stroke(3.5), UIKit.gradient(UIKit.Colors.Purple[1], UIKit.Colors.Purple[2]) })
	UIKit.studs(b, 0.41, "Studs", 18, "button")
	UIKit.icon("Rewards", { Size = UDim2.fromScale(0.9, 0.9), Position = UDim2.fromScale(0.05, 0.05), ZIndex = 5, Parent = b })
	UIKit.juice(b)
	return b
end

-- Pastille penchée « BEST VALUE! » en haut d'une carte
function UIKit.ribbon(parent: GuiObject, text: string, color: string?): Frame
	local colors = UIKit.Colors[color or "Red"]
	local r = new("Frame", {
		Name = "Ribbon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(140, 28),
		Position = UDim2.new(1, -50, 0, -12), -- à cheval sur le bord haut, pour ne pas cacher le titre
		Rotation = 7,
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 8,
		Parent = parent,
	}, { UIKit.corner(8), UIKit.stroke(3), UIKit.gradient(colors[1], colors[2]) })
	UIKit.studs(r, 0.45, "Weld", 16, "button")
	UIKit.text({ Size = UDim2.fromScale(0.9, 0.78), Position = UDim2.fromScale(0.05, 0.11), Text = text, ZIndex = 9, Stroke = 2.5, Parent = r })
	UIKit.wiggle(r, 4, 3.5)
	UIKit.shine(r, 2.5)
	return r
end

-- MESSAGES ---------------------------------------------------------------

local toastStack: Frame? = nil
local function stack(): Frame
	if toastStack and toastStack.Parent then
		return toastStack
	end
	local gui = new("ScreenGui", { Name = "Toasts", ResetOnSpawn = false, DisplayOrder = 20, Parent = Players.LocalPlayer:WaitForChild("PlayerGui") })
	local f = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(520, 300),
		Position = UDim2.new(0.5, 0, 0, 110),
		BackgroundTransparency = 1,
		Parent = gui,
	}, { new("UIListLayout", { Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center }) })
	UIKit.autoScale(f)
	toastStack = f
	return f
end

-- Bulle qui apparaît en « pop » puis s'efface : good (vert), warn/bad (rouge), info (bleu). Deux ou trois
-- mots écrits en grand (29 nov. : plus de phrases en petits caractères).
function UIKit.toast(text: string, kind: string?)
	local color = if kind == "good" then "Green" elseif kind == "bad" or kind == "warn" then "Red" else "Blue"
	local colors = UIKit.Colors[color]
	local box = new("Frame", {
		Size = UDim2.fromOffset(440, 84),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = stack(),
	}, { UIKit.corner(30), UIKit.stroke(4), UIKit.gradient(colors[1], colors[2]) })
	UIKit.text({ Size = UDim2.new(1, -36, 0.7, 0), Position = UDim2.new(0, 18, 0.15, 0), Text = text, Stroke = 3, Parent = box })
	UIKit.popIn(box)
	if kind == "warn" or kind == "bad" then
		UIKit.shake(box)
	end
	task.delay(2.6, function()
		local fade = tween(box, 0.3, { BackgroundTransparency = 1 })
		for _, d in ipairs(box:GetDescendants()) do
			if d:IsA("TextLabel") then
				tween(d, 0.3, { TextTransparency = 1 })
			elseif d:IsA("UIStroke") then
				tween(d, 0.3, { Transparency = 1 })
			end
		end
		fade.Completed:Wait()
		box:Destroy()
	end)
end

-- Gain qui s'envole (« +$12.5K ») à partir d'une position écran
function UIKit.flyText(parent: Instance, text: string, from: UDim2, color: Color3?)
	local t = UIKit.text({
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(220, 44),
		Position = from,
		Text = text,
		TextColor3 = color or UIKit.Money,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 20,
		Stroke = 3,
		Parent = parent,
	})
	UIKit.popIn(t)
	tween(t, 1.1, { Position = from + UDim2.fromOffset(20, -70), TextTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local stroke = t:FindFirstChildOfClass("UIStroke")
	if stroke then
		tween(stroke, 1.1, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end
	task.delay(1.2, function()
		t:Destroy()
	end)
end

-- Signaux entre scripts (ex. le HUD ouvre la fenêtre d'améliorations de Interface)
UIKit.Open = new("BindableEvent", { Name = "UIKitOpen" })

return UIKit
