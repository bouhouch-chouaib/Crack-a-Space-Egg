-- Outil de Studio (mode édition) : la cour en herbe du départ. Installé comme ModuleScript (ServerStorage.BuildYard),
-- lancé avec require(...).Build(). Relançable.
-- 1er déc. (sur une image de référence de Chouaib) : une arène en contrebas, bordée de gradins d'herbe sur
-- terre (plus de hauts murs de brique) ; les 6 enclos côte à côte au fond, tous tournés vers la sortie, qui
-- grandissent en longueur vers le fond (Config.Pen) ; devant chaque enclos, un parvis avec la
-- soufflerie et son bouton rouge (le portail au nom du propriétaire, essayé le même jour, est retiré) ; au milieu,
-- une place libre ;
-- stands, machine à fusion et classements le long du mur de devant, de part et d'autre de la sortie (sans arche)
-- vers le couloir d'astéroïdes. Retouches du même jour : tout est resserré comme sur la référence (4 studs entre
-- deux enclos ; derrière eux, juste la place de grandir jusqu'aux gradins), et les machines à dérocher sont
-- retirées (la roche forée se dépose directement dans la base, MachineService).
-- Ce qui ne change pas : le conteneur s'appelle toujours Workspace.Ship (tout le code s'en sert), les 6 bases
-- gardent leur contenu (Bases.BaseN : Floor, Walls, boutons, Spawn), le bout du quai (DockEnd)
-- reste en z = 64 et la sortie fait la largeur du couloir (120). L'ancien atelier (Annex) est retiré.
local Build = {}

local STUDS = "rbxassetid://99589690361139"
local CHECKER = "rbxassetid://136038449389796" -- damier noir transparent (tools/ui-icons/yard_checker.png)

local GRASS = Color3.fromRGB(98, 212, 60)
local GRASS_TOP = Color3.fromRGB(72, 186, 62) -- dessus des murs, feuillages
local LEAF = Color3.fromRGB(58, 166, 66)
local DIRT = Color3.fromRGB(146, 96, 62)
local DIRT_DARK = Color3.fromRGB(112, 72, 48)
local WOOD = Color3.fromRGB(166, 102, 60)
local WOOD_DARK = Color3.fromRGB(122, 74, 46)
local WOOD_LIGHT = Color3.fromRGB(226, 188, 134)
local RED = Color3.fromRGB(232, 44, 52)

local X_IN = 150 -- demi-largeur intérieure de la cour
local Z_BACK = -56 -- pied des gradins du fond
-- les 6 enclos, de gauche à droite (vus depuis la sortie) : centre du sol au niveau 1, tous tournés vers la sortie,
-- 46 de large et 4 studs entre deux enclos ; au dernier niveau (60 de long) leur fond arrive à 1 stud des gradins
local LOT_Z = Z_BACK + 1 + 60 - 18 -- avant des enclos en z = 5 ; fond en z = -31 au niveau 1, z = -55 au dernier
local LOTS = {
	Base1 = Vector3.new(-125, 0, LOT_Z),
	Base2 = Vector3.new(-75, 0, LOT_Z),
	Base3 = Vector3.new(-25, 0, LOT_Z),
	Base4 = Vector3.new(25, 0, LOT_Z),
	Base5 = Vector3.new(75, 0, LOT_Z),
	Base6 = Vector3.new(125, 0, LOT_Z),
}
-- gradins : trois marches d'herbe de STEP studs de large, de plus en plus hautes en s'éloignant de la cour
local STEP, RISE = 10, 9
local Z_FRONT = 60 -- face intérieure du mur de devant
local LINE_Z = 64 -- ligne rouge : début du couloir (Config.Map.FrontZ)
local EDGE_Z = 68 -- bord du sol
local GATE = 60 -- demi-largeur de la sortie (= demi-largeur du couloir)

local function texture(p: BasePart, id: string, face: Enum.NormalId, tile: number, name: string)
	local t = Instance.new("Texture")
	t.Name = name
	t.Texture = id
	t.Face = face
	t.StudsPerTileU = tile
	t.StudsPerTileV = tile
	t.ZIndex = if name == "Studs" then 2 else 1
	t.Parent = p
end

local function studs(p: BasePart)
	for _, face in ipairs(Enum.NormalId:GetEnumItems()) do
		texture(p, STUDS, face, 2, "Studs")
	end
end

local function part(props: { [string]: any }, withStuds: boolean?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local parent = props.Parent
	for k, v in pairs(props) do
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	if withStuds ~= false then
		studs(p)
	end
	p.Parent = parent
	return p
end

-- Pièce posée entre deux coins (x0..x1, y0..y1, z0..z1)
local function box(parent: Instance, name: string, color: Color3, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number): Part
	return part({
		Name = name,
		Color = color,
		Size = Vector3.new(math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0)),
		Position = Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		Parent = parent,
	})
end

-- Mur de terre couronné d'herbe (le mur de devant, de part et d'autre de la sortie)
local function wall(parent: Instance, x0: number, x1: number, z0: number, z1: number, h: number)
	local w = box(parent, "Wall", DIRT, x0, x1, 0, h - 2, z0, z1)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }) do
		texture(w, CHECKER, face, 16, "Checker")
	end
	local top = box(parent, "WallTop", GRASS_TOP, x0, x1, h - 2, h, z0, z1)
	texture(top, CHECKER, Enum.NormalId.Top, 12, "Checker")
end

-- Gradins : trois marches de terre à dessus d'herbe, de plus en plus hautes en s'éloignant de la cour.
-- (a, b) : bord intérieur le long du mur (de a à b) ; out : direction vers l'extérieur (Vector3 unitaire en x ou z)
local function terraces(parent: Instance, a: Vector3, b: Vector3, out: Vector3)
	for k = 0, 2 do
		local p0 = a + out * (k * STEP)
		local p1 = b + out * ((k + 1) * STEP)
		local h = (k + 1) * RISE
		wall(parent, math.min(p0.X, p1.X), math.max(p0.X, p1.X), math.min(p0.Z, p1.Z), math.max(p0.Z, p1.Z), h)
	end
end

-- Arbre en cubes (comme le décor des cartes du genre)
local function tree(parent: Instance, x: number, y: number, z: number, s: number)
	local m = Instance.new("Model")
	m.Name = "Tree"
	box(m, "Trunk", WOOD_DARK, x - s, x + s, y, y + 5 * s, z - s, z + s)
	box(m, "Leaves", LEAF, x - 4 * s, x + 4 * s, y + 5 * s, y + 10 * s, z - 4 * s, z + 4 * s)
	box(m, "Leaves", GRASS_TOP, x - 2.5 * s, x + 2.5 * s, y + 10 * s, y + 13.5 * s, z - 2.5 * s, z + 2.5 * s)
	m.Parent = parent
end

-- La barrière et la taille des enclos viennent des modules du jeu (ReplicatedStorage.Shared : PenBuilder, Config,
-- BaseSkin), les mêmes que le serveur utilise pour les agrandir. On en charge des copies fraîches, ensemble dans un
-- dossier à part : dans Studio, require garde en mémoire l'ancienne version d'un module même après sa mise à jour
-- (le 1er déc., les enclos ont été construits une fois avec l'ancienne taille à cause de ça).
local function loadShared()
	local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
	local tmp = Instance.new("Folder")
	tmp.Name = "Shared_Tool"
	for _, n in ipairs({ "Config", "BaseSkin", "PenBuilder" }) do
		shared:WaitForChild(n):Clone().Parent = tmp
	end
	tmp.Parent = shared
	local ok, pb = pcall(require, tmp.PenBuilder)
	local okC, config = pcall(require, tmp.Config)
	tmp:Destroy()
	assert(ok, pb)
	assert(okC, config)
	return pb, config
end

-- Bouton rouge au sol : on monte dessus puis on appuie (E) pour ouvrir la fenêtre « window » (ShipShops.client).
-- lift : hauteur du sol sous le bouton (0 sur l'herbe, 0.2 sur le sol de l'enclos)
local function redButton(base: Instance, name: string, window: string, iconId: string, at: CFrame, lift: number)
	local old = base:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = name
	m:SetAttribute("Window", window)
	local function disc(n: string, y: number, height: number, size: number, color: Color3): Part
		return part({ Name = n, Shape = Enum.PartType.Cylinder, Color = color, Size = Vector3.new(height, size, size), CFrame = (at + Vector3.new(0, y, 0)) * CFrame.Angles(0, 0, math.pi / 2), CanCollide = false, CanQuery = false, CanTouch = false, Parent = m })
	end
	disc("Ring", lift + 0.15, 0.3, 5.4, Color3.fromRGB(34, 40, 72))
	local top = disc("RedTop", lift + 0.5, 0.5, 4.2, Color3.fromRGB(232, 48, 48))
	local icon = Instance.new("Decal")
	icon.Name = "Icon"
	icon.Face = Enum.NormalId.Right -- le dessus du cylindre couché
	icon.Texture = iconId
	icon.ZIndex = 3
	icon.Parent = top
	m.PrimaryPart = top
	m.Parent = base
end

-- Tourne un modèle autour de la verticale pour que « front » regarde vers « goal », centre de sa boîte en (x, z)
local function face(model: Model, front: Vector3, goal: Vector3, x: number, z: number)
	local cf = model:GetBoundingBox()
	local c = cf.Position
	local yaw = math.atan2(goal.X, goal.Z) - math.atan2(front.X, front.Z)
	local T = CFrame.new(x, c.Y, z) * CFrame.Angles(0, yaw, 0) * CFrame.new(-c)
	model:PivotTo(T * model:GetPivot())
end

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 0.01 then f.Unit else Vector3.new(0, 0, -1)
end

function Build.Build(): string
	local ship = workspace:FindFirstChild("Ship")
	assert(ship, "Workspace.Ship introuvable")
	local toYard = Vector3.new(0, 0, -1) -- les stands regardent vers la cour
	local PenBuilder, Config = loadShared()
	local PEN = Config.Pen

	-- 1. L'ancien vaisseau part à la réserve
	local store = game:GetService("ServerStorage"):FindFirstChild("OldShipParts") or Instance.new("Folder")
	store.Name = "OldShipParts"
	store.Parent = game:GetService("ServerStorage")
	local archive = store:FindFirstChild("Ship_2026_11_26") or Instance.new("Folder")
	archive.Name = "Ship_2026_11_26"
	archive.Parent = store
	for _, name in ipairs({ "Hull", "Deck" }) do
		local old = ship:FindFirstChild(name)
		if old then
			old.Parent = archive
		end
	end
	local oldYard = ship:FindFirstChild("Yard")
	if oldYard then
		oldYard:Destroy()
	end

	-- 2. La cour
	local yard = Instance.new("Model")
	yard.Name = "Yard"
	local xo = X_IN + 3 * STEP -- bord extérieur
	local zo = Z_BACK - 3 * STEP
	local grass = box(yard, "Grass", GRASS, -xo, xo, -4, 0, zo, EDGE_Z)
	texture(grass, CHECKER, Enum.NormalId.Top, 24, "Checker")
	-- île de terre sous l'herbe, en gradins
	box(yard, "Dirt", DIRT, -xo, xo, -16, -4, zo, EDGE_Z)
	box(yard, "Dirt", DIRT_DARK, -xo + 22, xo - 22, -27, -16, zo + 22, EDGE_Z - 22)
	box(yard, "Dirt", DIRT_DARK, -xo + 52, xo - 52, -38, -27, zo + 50, EDGE_Z - 50)
	-- gradins d'herbe : fond et côtés ; mur de devant de part et d'autre de la sortie (une marche, le couloir
	-- commence juste derrière)
	terraces(yard, Vector3.new(-X_IN, 0, Z_BACK), Vector3.new(X_IN, 0, Z_BACK), Vector3.new(0, 0, -1))
	terraces(yard, Vector3.new(-X_IN, 0, Z_BACK - 3 * STEP), Vector3.new(-X_IN, 0, EDGE_Z), Vector3.new(-1, 0, 0))
	terraces(yard, Vector3.new(X_IN, 0, Z_BACK - 3 * STEP), Vector3.new(X_IN, 0, EDGE_Z), Vector3.new(1, 0, 0))
	wall(yard, -X_IN, -GATE, Z_FRONT, EDGE_Z, RISE * 2)
	wall(yard, GATE, X_IN, Z_FRONT, EDGE_Z, RISE * 2)
	-- la sortie reste ouverte jusqu'au ciel : ni arche ni panneau (retirés le 26 nov. à la demande de Chouaib)
	-- ligne rouge : au-delà, c'est l'espace et le couloir d'astéroïdes
	part({ Name = "SafeLine", Color = RED, Size = Vector3.new(GATE * 2, 0.3, 1.6), Position = Vector3.new(0, 0.1, LINE_Z), CanCollide = false, Parent = yard }, false)
	part({ Name = "DockEnd", Size = Vector3.one, Position = Vector3.new(0, 0, LINE_Z), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, Parent = yard }, false)
	-- décor : arbres en cubes sur les gradins seulement (aucun là où l'on marche)
	for _, t in ipairs({
		{ -xo + 5, 3 * RISE, -70, 1 }, { -xo + 5, 3 * RISE, -20, 0.8 }, { -xo + 5, 3 * RISE, 34, 1 },
		{ xo - 5, 3 * RISE, -60, 0.8 }, { xo - 5, 3 * RISE, -4, 1 }, { xo - 5, 3 * RISE, 46, 0.8 },
		{ -120, 3 * RISE, zo + 5, 1 }, { -40, 3 * RISE, zo + 5, 0.8 }, { 40, 3 * RISE, zo + 5, 1 }, { 116, 3 * RISE, zo + 5, 0.8 },
		{ -X_IN - 5, RISE, -40, 0.6 }, { X_IN + 5, RISE, 20, 0.6 }, { 0, RISE, Z_BACK - 5, 0.6 },
	}) do
		tree(yard, t[1], t[2], t[3], t[4])
	end
	yard.PrimaryPart = grass
	yard.Parent = ship

	-- 3. Les enclos : côte à côte au fond, tous tournés vers la sortie (repère du sol : +z = vers la sortie)
	local bases = ship:FindFirstChild("Bases")
	local pens = 0
	for _, base in ipairs(if bases then bases:GetChildren() else {}) do
		local floor = base:FindFirstChild("Floor")
		local walls = base:FindFirstChild("Walls")
		local lot = LOTS[base.Name]
		if floor and floor:IsA("BasePart") and walls and lot and base:IsA("Model") then
			-- toute la base (sol, barrière, machine, boutons, apparition) se déplace d'un bloc vers sa place
			local old = PenBuilder.Origin(base) :: CFrame
			local new = CFrame.new(lot.X, old.Position.Y, lot.Z) -- sans rotation : le devant regarde vers +z
			base:PivotTo((new * old:Inverse()) * base:GetPivot())
			base:SetAttribute("Origin", new)
			base:SetAttribute("TunnelSide", 1) -- soufflerie à gauche de l'entrée, machine à droite
			base:SetAttribute("GrowBack", nil)
			base:SetAttribute("GrowSide", nil)
			-- l'ancien atelier en terre battue disparaît
			local annex = base:FindFirstChild("Annex")
			if annex then
				annex:Destroy()
			end
			-- le sol de l'enclos est l'herbe de la cour, quel que soit le skin (1er déc.)
			floor.Color = GRASS
			floor:SetAttribute("SkinRole", "Floor")
			floor:SetAttribute("SkinDefault", GRASS)
			if not floor:FindFirstChild("Checker") then
				texture(floor, CHECKER, Enum.NormalId.Top, 12, "Checker")
			end
			-- (le 1er déc., les enclos ont grandi vers l'avant pendant quelques heures : on efface leurs anciens repères)
			for _, n in ipairs({ "Gateway", "Spawn", "PenButton", "TunnelButton" }) do
				local o = base:FindFirstChild(n)
				if o then
					o:SetAttribute("HomePivot", nil)
				end
			end
			PenBuilder.Build(base, 1)
			local F = new
			local function spot(x: number, z: number): CFrame
				local p = F:PointToWorldSpace(Vector3.new(x, 0, z))
				return CFrame.new(p.X, 0, p.Z)
			end
			-- on apparaît juste derrière l'entrée, tourné vers la sortie
			local spawn = base:FindFirstChild("Spawn")
			if spawn and spawn:IsA("BasePart") then
				local at = F:PointToWorldSpace(Vector3.new(0, 0, 12))
				spawn.CFrame = CFrame.lookAt(Vector3.new(at.X, spawn.Position.Y, at.Z), Vector3.new(at.X, spawn.Position.Y, at.Z + 10))
			end
			-- plus de machine à dérocher (1er déc.) : la roche forée se dépose directement dans la base
			for _, n in ipairs({ "DerockMachine", "MachineButton" }) do
				local o = base:FindFirstChild(n)
				if o then
					o:Destroy()
				end
			end
			-- bouton rouge de la soufflerie (devant elle, sur le parvis) ; plus de bouton d'agrandissement dans l'enclos :
			-- c'est le panneau de la base qui l'ouvre (1er déc.)
			local oldButton = base:FindFirstChild("PenButton")
			if oldButton then
				oldButton:Destroy()
			end
			redButton(base, "TunnelButton", "TunnelUp", "rbxassetid://124670815550762", spot(-13, 38), 0) -- 5 déc. : échangé avec la soufflerie, puis tous deux avancés de 14 (soufflerie z = 47)
			-- panneau de la base, à droite de l'entrée : un gros bouton vert UPGRADE (2 déc. : plus de nom du
			-- propriétaire). Le joueur clique dessus (ShipShops.client pose un bouton cliquable par-dessus celui de sa
			-- base) ou s'avance devant (zone « Pad ») et appuie : la fenêtre d'agrandissement s'ouvre.
			local oldSign = base:FindFirstChild("PenSign")
			if oldSign then
				oldSign:Destroy()
			end
			local sign = Instance.new("Model")
			sign.Name = "PenSign"
			sign:SetAttribute("Window", "PenUp")
			local S = PEN.Sign
			local signAt = F * CFrame.new(S.X, 0, S.Z)
			for _, x in ipairs({ -3.6, 3.6 }) do
				local post = part({ Name = "SignPost", Color = WOOD_DARK, Size = Vector3.new(0.9, 6.4, 0.9), CFrame = signAt * CFrame.new(x, 3.2, 0), Parent = sign })
				post:SetAttribute("SkinRole", "Trim")
				post:SetAttribute("SkinDefault", post.Color)
			end
			local board = part({ Name = "SignBoard", Color = WOOD, Size = Vector3.new(8.6, 3.4, 0.6), CFrame = signAt * CFrame.new(0, 4.6, 0.1), Parent = sign })
			board:SetAttribute("SkinRole", "Main")
			board:SetAttribute("SkinDefault", board.Color)
			local cap = part({ Name = "SignCap", Color = WOOD_DARK, Size = Vector3.new(9.2, 0.5, 0.9), CFrame = signAt * CFrame.new(0, 6.55, 0.1), Parent = sign })
			cap:SetAttribute("SkinRole", "Trim")
			cap:SetAttribute("SkinDefault", cap.Color)
			local sg = Instance.new("SurfaceGui")
			sg.Name = "Sign"
			sg.Face = Enum.NormalId.Back -- vers la cour (+z)
			sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			sg.PixelsPerStud = 40
			sg.LightInfluence = 0
			sg.Parent = board
			local button = Instance.new("Frame")
			button.Name = "UpgradeButton"
			button.AnchorPoint = Vector2.new(0.5, 0.5)
			button.Position = UDim2.fromScale(0.5, 0.5)
			button.Size = UDim2.fromScale(0.68, 0.8) -- entre les deux poteaux, qui cachent les bords de la planche
			button.BackgroundColor3 = Color3.new(1, 1, 1)
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.28, 0)
			corner.Parent = button
			local stroke = Instance.new("UIStroke")
			stroke.Thickness = 6
			stroke.Color = Color3.fromRGB(24, 60, 30)
			stroke.Parent = button
			local gradient = Instance.new("UIGradient")
			gradient.Rotation = 90
			gradient.Color = ColorSequence.new(Color3.fromRGB(140, 240, 100), Color3.fromRGB(40, 170, 70))
			gradient.Parent = button
			-- picots en relief, comme les boutons de l'écran (UIKit.Art.Studs)
			local studsImage = Instance.new("ImageLabel")
			studsImage.Name = "Studs"
			studsImage.BackgroundTransparency = 1
			studsImage.Size = UDim2.fromScale(1, 1)
			studsImage.Image = "rbxassetid://99589690361139"
			studsImage.ImageTransparency = 0.5
			studsImage.ScaleType = Enum.ScaleType.Tile
			studsImage.TileSize = UDim2.fromOffset(26, 26)
			local studsCorner = Instance.new("UICorner")
			studsCorner.CornerRadius = UDim.new(0.28, 0)
			studsCorner.Parent = studsImage
			studsImage.Parent = button
			local arrow = Instance.new("ImageLabel")
			arrow.Name = "Arrow"
			arrow.BackgroundTransparency = 1
			arrow.AnchorPoint = Vector2.new(0, 0.5)
			arrow.Position = UDim2.fromScale(0.04, 0.5)
			arrow.Size = UDim2.fromScale(0.22, 0.76)
			arrow.ScaleType = Enum.ScaleType.Fit
			arrow.Image = "rbxassetid://89393697221320" -- Icons.Ids.ArrowUp
			arrow.ZIndex = 2
			arrow.Parent = button
			local label = Instance.new("TextLabel")
			label.Name = "Label"
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromScale(0.27, 0.12)
			label.Size = UDim2.fromScale(0.69, 0.76)
			label.Text = "UPGRADE"
			label.TextScaled = true
			label.Font = Enum.Font.FredokaOne
			label.TextColor3 = Color3.new(1, 1, 1)
			label.ZIndex = 2
			local labelStroke = Instance.new("UIStroke")
			labelStroke.Thickness = 4
			labelStroke.Color = Color3.fromRGB(24, 60, 30)
			labelStroke.Parent = label
			label.Parent = button
			-- le bouton de sa propre base bat doucement (ShipShops.client)
			local pulse = Instance.new("UIScale")
			pulse.Name = "Pulse"
			pulse.Parent = button
			button.Parent = sg
			part({ Name = "Pad", Size = Vector3.new(6, 0.2, 4), CFrame = signAt * CFrame.new(0, 0.1, 3.6), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, Parent = sign }, false)
			sign.PrimaryPart = board
			sign.Parent = base
			for _, n in ipairs({ "MachineSign", "TunnelSign" }) do
				local o = base:FindFirstChild(n)
				if o then
					o:Destroy()
				end
			end
			-- plus de portail au-dessus de l'entrée (retiré le 1er déc. à la demande de Chouaib)
			local gate = base:FindFirstChild("Gateway")
			if gate then
				gate:Destroy()
			end
			pens += 1
		end
	end

	-- 4. Stands, machine à fusion et classements : le long du mur de devant, de part et d'autre de la
	-- porte et tournés vers la cour ; l'allée centrale reste vide jusqu'au couloir
	local shops = ship:FindFirstChild("Shops")
	local spots = { StoreStand = -84, ItemsStand = -106, SellStand = 84 }
	for name, x in pairs(spots) do
		local stand = shops and shops:FindFirstChild(name)
		if stand and stand:IsA("Model") then
			local back, mat = stand:FindFirstChild("BackWall"), stand:FindFirstChild("Mat")
			if back and mat then
				face(stand, flat(mat.Position - back.Position), toYard, x, 49)
			end
			for _, d in ipairs(stand:GetChildren()) do
				if d.Name == "Antenna" or d.Name == "AntennaBall" then
					d:Destroy()
				elseif d:IsA("BasePart") and (d.Name == "Pillar" or d.Name == "BackWall") then
					d.Color = WOOD_LIGHT
				elseif d:IsA("BasePart") and (d.Name == "Platform" or d.Name == "Step") then
					d.Color = WOOD_DARK
				end
			end
		end
	end
	local fusion = ship:FindFirstChild("Fusion")
	if fusion and fusion:IsA("Model") then
		local body, point = fusion:FindFirstChild("FM_Body"), fusion:FindFirstChild("FusionPoint")
		if body and point then
			face(fusion, flat(point.Position - body.Position), toYard, 104, 46)
		end
	end
	local boards = ship:FindFirstChild("Leaderboards")
	for i, name in ipairs({ "Richest", "EggsCracked", "BestFind" }) do
		local b = boards and boards:FindFirstChild(name)
		local screen = b and b:FindFirstChild("Screen")
		if b and b:IsA("Model") and screen and screen:IsA("BasePart") then
			local gui = screen:FindFirstChildOfClass("SurfaceGui")
			local normal = Vector3.FromNormalId(if gui then gui.Face else Enum.NormalId.Front)
			face(b, flat(screen.CFrame:VectorToWorldSpace(normal)), toYard, 108 + i * 11, Z_FRONT - 1.6)
		end
	end

	return ("Cour construite : %d pièces, %d enclos refaits"):format(#yard:GetDescendants(), pens)
end

return Build
