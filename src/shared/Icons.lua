-- Icônes dessinées (style du jeu : 3D cartoon brillant, contour sombre épais), à la place des emojis.
-- Icons.Ids : nom -> image (aussi recopiées dans UIKit.Art).
-- Icons.Apply(label, "{Egg} You carry an egg") : le jeton {Nom} en début de texte devient une image
-- collée devant le texte (marche avec TextScaled et les trois alignements). À appeler côté client :
-- la position dépend de TextBounds, calculé seulement là où le texte est affiché.
-- Les textes envoyés par le serveur (notifications) utilisent la même écriture {Nom}.

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Icons = {}

Icons.Ids = {
	-- déjà dans le jeu
	Egg = "rbxassetid://126959641190337",
	Cash = "rbxassetid://119781577077916",
	Jetpack = "rbxassetid://101405938770705",
	Comet = "rbxassetid://97641885073649",
	Supernova = "rbxassetid://83408422703072", -- étoile qui explose (renaissance)
	Settings = "rbxassetid://131831924082787",
	-- jeu d'icônes du 7 nov. (ropilot_generate_ui_art, style « simulator »)
	Home = "rbxassetid://112808991360692",
	Lock = "rbxassetid://112490514299425",
	Warning = "rbxassetid://101051646622504",
	Freezing = "rbxassetid://105548630128276",
	Oxygen = "rbxassetid://117165302090830",
	Snowflake = "rbxassetid://81655278007754",
	WindTunnel = "rbxassetid://124670815550762",
	Lightning = "rbxassetid://124816685444573",
	Star = "rbxassetid://102151511950781",
	Hourglass = "rbxassetid://91431451397821",
	Hatch = "rbxassetid://89284819009348",
	Mouse = "rbxassetid://106721370272712",
	Tap = "rbxassetid://91401767168534",
	ArrowUp = "rbxassetid://89393697221320",
	Cross = "rbxassetid://130530490841529",
	Lifebuoy = "rbxassetid://104960365252528",
	Fire = "rbxassetid://101623438804796",
	Galaxy = "rbxassetid://97643043109062",
	Eye = "rbxassetid://118287707219483",
	Rift = "rbxassetid://88003725449676",
	Sparkles = "rbxassetid://74527316576347",
	MachineSpeed = "rbxassetid://72583628676499",
	MachineLuck = "rbxassetid://90531167835964",
	MachinePolish = "rbxassetid://126127533939603",
	MachineUp = "rbxassetid://124846923096618",
	BaseSkin = "rbxassetid://77089889111512",
	Suit = "rbxassetid://125589140972749",
	SuitPadded = "rbxassetid://102333416502789",
	SuitThermal = "rbxassetid://135505642204384",
	SuitArctic = "rbxassetid://98903776990393",
	SuitTitan = "rbxassetid://140531267535108",
	SuitStellar = "rbxassetid://101333545395906",
	SuitVoid = "rbxassetid://73108506358912",
	-- objets : photos des modèles 3D (tools/store-icons/gear_*_icon.png)
	Gear = "rbxassetid://137510781143272",
	Carpet = "rbxassetid://128329950682702",
	Boots = "rbxassetid://90875294112727",
	Hook = "rbxassetid://137510781143272",
	Shield = "rbxassetid://79967956733104",
	OreRock = "rbxassetid://138611183043411", -- minerai brut sur sa roche (rendu Blender, ropilot_blender_render)
}

local PAD = "     " -- place réservée devant le texte pour l'icône
local PAD_EM = 1.25 -- largeur de PAD, en hauteurs de ligne (environ)
local SIZE = 1.25 -- taille de l'icône, en hauteurs de ligne

-- TRADUCTION (10 déc.) : dans le jeu publié (pas dans Studio), Roblox remplace les textes par ceux de sa
-- traduction automatique, sans les espaces du début : la place de l'icône disparaissait et l'icône recouvrait
-- le texte. Un label à icône n'est donc plus traduit par Roblox (AutoLocalize coupé) : on traduit ici le texte
-- seul, puis on remet la place de l'icône devant. En anglais (langue du jeu), le texte reste tel quel.
local translator: Translator? = nil
local shown: { [TextLabel]: string } = setmetatable({}, { __mode = "k" }) :: any -- label à icône -> texte anglais

local function translate(label: TextLabel, text: string): string
	local tr = translator
	if not tr or text == "" or string.sub(tr.LocaleId, 1, 2) == "en" then
		return text
	end
	local ok, res = pcall(tr.Translate, tr, label, text)
	return if ok and type(res) == "string" and res ~= "" then res else text -- pas de traduction : anglais
end

-- Largeur réelle de PAD, mesurée par police (en hauteurs de ligne) ; l'icône est rétrécie pour y tenir.
local padEm: { [string]: number } = {}
local measuring: { [string]: { TextLabel } } = {}

local function fontKey(label: TextLabel): string
	local f = label.FontFace
	return f.Family .. "|" .. f.Weight.Name .. "|" .. f.Style.Name
end

local place: (TextLabel) -> ()

local function measure(label: TextLabel, key: string)
	local waiting = measuring[key]
	if waiting then
		table.insert(waiting, label)
		return
	end
	waiting = { label }
	measuring[key] = waiting
	task.spawn(function()
		local TextService = game:GetService("TextService")
		local function width(text: string): Vector2?
			local params = Instance.new("GetTextBoundsParams")
			params.Text = text
			params.Font = label.FontFace
			params.Size = 100
			params.Width = 100000
			local ok, v = pcall(TextService.GetTextBoundsAsync, TextService, params)
			return if ok then v else nil
		end
		local full, bare = width(PAD .. "X"), width("X")
		if full and bare and full.Y > 0 then
			padEm[key] = (full.X - bare.X) / full.Y
		else
			padEm[key] = PAD_EM
		end
		measuring[key] = nil
		for _, l in ipairs(waiting) do
			if l.Parent then
				place(l)
			end
		end
	end)
end

function place(label: TextLabel)
	local img = label:FindFirstChild("InlineIcon") :: ImageLabel?
	if not img or not img.Visible then
		return
	end
	local b = label.TextBounds
	local size = label.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 or b.Y <= 0 then
		return
	end
	-- hauteur d'une ligne : le texte est presque toujours sur une ligne
	local lineH = math.min(b.Y, size.Y)
	local x0 = if label.TextXAlignment == Enum.TextXAlignment.Left then 0
		elseif label.TextXAlignment == Enum.TextXAlignment.Right then size.X - b.X
		else (size.X - b.X) / 2
	local top = if label.TextYAlignment == Enum.TextYAlignment.Top then 0
		elseif label.TextYAlignment == Enum.TextYAlignment.Bottom then size.Y - b.Y
		else (size.Y - b.Y) / 2
	local key = fontKey(label)
	local em = padEm[key]
	if not em then
		measure(label, key)
		em = PAD_EM
	end
	local padW = lineH * em
	local s = math.min(lineH * SIZE, padW * 0.95)
	-- en fraction du label, pas en pixels : TextBounds et AbsoluteSize comptent déjà le UIScale des fenêtres,
	-- des pixels seraient agrandis une 2e fois (x1,25 sur un écran 1080p ou une télé : l'icône recouvrait le texte)
	img.Size = UDim2.fromScale(s / size.X, s / size.Y)
	img.Position = UDim2.fromScale((x0 + padW * 0.47) / size.X, (top + lineH * 0.5) / size.Y)
end

-- 10 déc. : TextBounds n'est mis à jour qu'au rendu, après AbsoluteSize : placée au moment du signal,
-- l'icône pouvait garder l'ancienne mesure. On replace donc aussi après les deux images suivantes.
local function schedule(label: TextLabel)
	place(label)
	if label:GetAttribute("IconPending") then
		return
	end
	label:SetAttribute("IconPending", true)
	task.spawn(function()
		for _ = 1, 2 do
			RunService.RenderStepped:Wait()
			place(label)
		end
		task.wait(0.3)
		place(label)
		label:SetAttribute("IconPending", nil)
	end)
end

-- Écrit le texte dans le label ; un jeton {Nom} en tête devient une icône
function Icons.Apply(label: TextLabel, text: string)
	if label:GetAttribute("IconText") == text and label:GetAttribute("IconShown") == label.Text then
		return -- déjà affiché (et pas réécrit entre-temps)
	end
	label:SetAttribute("IconText", text)
	local name, rest = string.match(text, "^{(%w+)}%s*(.*)$")
	local img = label:FindFirstChild("InlineIcon") :: ImageLabel?
	if name and Icons.Ids[name] then
		if label:GetAttribute("IconAuto") == nil then
			label:SetAttribute("IconAuto", label.AutoLocalize)
		end
		label.AutoLocalize = false
		shown[label] = rest
		label.Text = PAD .. translate(label, rest)
		if not img then
			local i = Instance.new("ImageLabel")
			i.Name = "InlineIcon"
			i.AnchorPoint = Vector2.new(0.5, 0.5)
			i.BackgroundTransparency = 1
			i.ZIndex = label.ZIndex + 1
			i.ImageTransparency = label.TextTransparency
			i.Parent = label
			img = i
			-- suit la position du texte et ses fondus
			label:GetPropertyChangedSignal("TextBounds"):Connect(function()
				schedule(label)
			end)
			label:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				schedule(label)
			end)
			label:GetPropertyChangedSignal("TextTransparency"):Connect(function()
				i.ImageTransparency = label.TextTransparency
			end)
		end
		local icon = img :: ImageLabel
		icon.Image = Icons.Ids[name]
		icon.Visible = true
		schedule(label)
	else
		shown[label] = nil
		if label:GetAttribute("IconAuto") ~= nil then
			label.AutoLocalize = label:GetAttribute("IconAuto") == true -- plus d'icône : Roblox traduit à nouveau
		end
		label.Text = if name then rest else text
		if img then
			img.Visible = false
		end
	end
	label:SetAttribute("IconShown", label.Text)
end

-- La traduction du joueur arrive un peu après son entrée : on réécrit alors les textes déjà affichés
local function useTranslator(tr: Translator)
	translator = tr
	for label, rest in pairs(shown) do
		label.Text = PAD .. translate(label, rest)
		label:SetAttribute("IconShown", label.Text)
		schedule(label)
	end
end
if RunService:IsClient() and Players.LocalPlayer then
	task.spawn(function()
		local function load()
			for _ = 1, 3 do
				local ok, tr = pcall(LocalizationService.GetTranslatorForPlayerAsync, LocalizationService, Players.LocalPlayer)
				if ok and tr then
					useTranslator(tr)
					return
				end
				task.wait(5)
			end
		end
		load()
		Players.LocalPlayer:GetPropertyChangedSignal("LocaleId"):Connect(load) -- langue changée en jeu
	end)
end

return Icons
