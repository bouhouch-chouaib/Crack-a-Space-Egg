-- Applique un thème (Config.BaseSkins) à une base : barrière de bois, panneaux, et le décor du skin aux deux
-- coins de l'entrée (modèles de ReplicatedStorage.Assets.BaseSkinKit, dossier « SkinDecor » de la base).
-- 3 déc. : le skin n'est plus choisi, il suit le niveau de l'enclos (Config.PenSkin, PenService).
-- Le rôle de chaque pièce (attribut SkinRole : Floor, Main, Trim, Glass) est posé par tools/build-yard.lua ;
-- le serveur note une fois sa couleur d'origine (SkinDefault), celle du thème de départ (herbe et bois) :
-- le client s'en sert aussi pour les miniatures de la fenêtre BASE SKINS et pour le thème arc-en-ciel.

local Config = require(script.Parent:WaitForChild("Config"))

local BaseSkin = {}

local GROUPS = { "Floor", "Walls", "Annex", "PenSign", "IncubatorSign" }

local function parts(base: Instance): { BasePart }
	local list = {}
	for _, name in ipairs(GROUPS) do
		local group = base:FindFirstChild(name)
		if group and group:IsA("BasePart") then
			table.insert(list, group)
		end
		if group then
			for _, d in ipairs(group:GetDescendants()) do
				if d:IsA("BasePart") then
					table.insert(list, d)
				end
			end
		end
	end
	return list
end

-- Une seule fois au démarrage, quand les bases ont encore leurs couleurs d'origine
function BaseSkin.Prepare(base: Instance)
	for _, p in ipairs(parts(base)) do
		-- rôle posé par l'outil de construction ; sinon deviné d'après la matière et la couleur
		local role = p:GetAttribute("SkinRole")
		if not role then
			role = "Main"
			if p.Material == Enum.Material.Glass then
				role = "Glass"
			elseif p.BrickColor.Name == "Dove blue" then
				role = "Trim"
			elseif p.BrickColor.Name == "Fog" then
				role = "Floor"
			end
		end
		p:SetAttribute("SkinRole", role)
		p:SetAttribute("SkinDefault", p.Color)
	end
end

-- Décor du skin : un modèle à chaque coin de l'entrée, devant la barrière, tourné vers la cour
local function decor(base: Instance, key: string)
	local old = base:FindFirstChild("SkinDecor")
	if old then
		old:Destroy()
	end
	local floor = base:FindFirstChild("Floor")
	local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	local kit = assets and assets:FindFirstChild("BaseSkinKit")
	local template = kit and kit:FindFirstChild(key)
	if not floor or not floor:IsA("BasePart") or not template or not template:IsA("Model") then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "SkinDecor"
	local D = Config.Pen.Decor
	local hz = floor.Size.Z / 2
	for _, side in ipairs({ -1, 1 }) do
		local m = template:Clone()
		m:ScaleTo(m:GetScale() * Config.Pen.DecorScale)
		m:PivotTo(floor.CFrame * CFrame.new(side * D.X, -floor.Size.Y / 2, hz + D.Z))
		m.Parent = folder
	end
	folder.Parent = base
end

function BaseSkin.Apply(base: Instance, key: string?)
	local s = Config.BaseSkin(key)
	for _, p in ipairs(parts(base)) do
		local role = p:GetAttribute("SkinRole")
		-- le sol garde toujours l'herbe de la cour (1er déc., demande de Chouaib) : seuls barrière, panneau et décor changent
		local color = if role == "Floor" then p:GetAttribute("SkinDefault") elseif role then s[role] or p:GetAttribute("SkinDefault") else p:GetAttribute("SkinDefault")
		if color then
			p.Color = color
		end
	end
	decor(base, s.Key)
end

-- Thème arc-en-ciel : les couleurs défilent lentement (côté client seulement)
local HUES = {
	Floor = { 0, 0.55, 0.95 },
	Main = { 0.12, 0.25, 1 },
	Trim = { 0.3, 0.8, 0.95 },
	Glass = { 0.45, 0.4, 1 },
}
function BaseSkin.Rainbow(base: Instance, t: number)
	local h = t * Config.BaseSkinRainbowSpeed
	for _, p in ipairs(parts(base)) do
		local role = p:GetAttribute("SkinRole")
		local hue = role ~= "Floor" and HUES[role]
		if hue then
			p.Color = Color3.fromHSV((h + hue[1]) % 1, hue[2], hue[3])
		end
	end
end

return BaseSkin
