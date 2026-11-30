-- Casque et plastron des combinaisons (Config.Suits), faits de pièces à picots soudées à la tête et au torse.
-- Partagé (2 déc.) : SuitService les pose sur l'avatar des joueurs, et l'atelier (DrillShop.client) montre le vrai
-- objet sur un buste de mannequin (SuitModel.Preview).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local SuitModel = {}

local STUDS = "rbxassetid://99589690361139"
local SHOULDERS_FROM = 5 -- palier à partir duquel le plastron a des épaulettes
local ANTENNA_FROM = 6 -- palier à partir duquel le casque a une antenne

local function studs(p: BasePart)
	for _, face in ipairs(Enum.NormalId:GetEnumItems()) do
		local t = Instance.new("Texture")
		t.Name = "Studs"
		t.Texture = STUDS
		t.Face = face
		t.StudsPerTileU = 1
		t.StudsPerTileV = 1
		t.ZIndex = 2
		t.Parent = p
	end
end

local BALL, CYLINDER = Enum.PartType.Ball, Enum.PartType.Cylinder
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- un cylindre est couché sur X : on le met debout

local function piece(parent: Instance, bone: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, withStuds: boolean?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CFrame = bone.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0 = bone
	weld.Part1 = p
	weld.C0 = offset
	weld.Parent = p
	if withStuds ~= false then
		studs(p)
	end
	p.Parent = parent
	return p
end

-- Casque rond : une boule, deux boules plus petites poussées vers l'avant font le rebord et la visière bombée
function SuitModel.Helmet(model: Model, head: BasePart, s, tier: number)
	local r = math.max(head.Size.X, head.Size.Y, head.Size.Z) * 0.88
	local y = 0.16
	local function ball(d: number): Vector3
		return Vector3.new(d, d, d)
	end
	piece(model, head, "Shell", ball(2 * r), CFrame.new(0, y, 0), s.Color, true, BALL)
	piece(model, head, "Stripe", Vector3.new(0.3, 2 * r + 0.08, 2 * r + 0.08), CFrame.new(0, y, 0), s.Accent, true, CYLINDER)
	piece(model, head, "VisorRim", ball(1.62 * r), CFrame.new(0, y, -0.36 * r), s.Accent, false, BALL)
	local visor = piece(model, head, "Visor", ball(1.46 * r), CFrame.new(0, y, -0.46 * r), s.Visor, false, BALL)
	visor.Reflectance = 0.12
	-- petit reflet de dessin animé sur la visière
	piece(model, head, "Shine", ball(0.26 * r), CFrame.new(-0.3 * r, y + 0.36 * r, -1.08 * r), Color3.new(1, 1, 1), false, BALL)
	for _, side in ipairs({ -1, 1 }) do
		piece(model, head, "Ear", Vector3.new(0.24, 0.95 * r, 0.95 * r), CFrame.new(side * (r + 0.05), y, 0), s.Accent, true, CYLINDER)
	end
	piece(model, head, "Neck", Vector3.new(0.22, 1.5 * r, 1.5 * r), CFrame.new(0, -0.66, 0) * UPRIGHT, s.Accent, true, CYLINDER)
	if tier >= ANTENNA_FROM then
		local x, z = 0.62 * r, 0.2 * r
		piece(model, head, "Antenna", Vector3.new(0.1, 1.1, 0.1), CFrame.new(x, y + 0.78 * r + 0.45, z), s.Accent, false)
		piece(model, head, "AntennaTip", ball(0.3), CFrame.new(x, y + 0.78 * r + 1.02, z), s.Visor, false, BALL)
	end
end

function SuitModel.Plate(model: Model, torso: BasePart, s, tier: number)
	local w, h, d = torso.Size.X + 0.2, torso.Size.Y + 0.08, torso.Size.Z + 0.26
	piece(model, torso, "Plate", Vector3.new(w, h, d), CFrame.new(), s.Color)
	piece(model, torso, "Panel", Vector3.new(w * 0.52, h * 0.46, 0.12), CFrame.new(0, h * 0.08, -(d / 2 + 0.05)), s.Accent)
	piece(model, torso, "Light", Vector3.new(w * 0.3, h * 0.14, 0.08), CFrame.new(0, h * 0.08, -(d / 2 + 0.13)), s.Visor, false)
	if tier >= SHOULDERS_FROM then
		for _, side in ipairs({ -1, 1 }) do
			local at = CFrame.new(side * (w / 2 + 0.22), h / 2 - 0.08, 0)
			piece(model, torso, "Shoulder", Vector3.new(0.98, 0.98, 0.98), at, s.Color, true, BALL)
			piece(model, torso, "ShoulderTrim", Vector3.new(0.14, 1.04, 1.04), at * UPRIGHT, s.Accent, false, CYLINDER)
		end
	end
end

-- Buste de mannequin portant la combinaison du palier donné (aperçu de l'atelier) : tête, torse et bras gris ;
-- le palier 1 (l'avatar tel quel) n'a ni casque ni plastron. Le devant regarde vers -Z ; centré sur le torse.
function SuitModel.Preview(tier: number): Model
	local s = Config.Suits[math.clamp(tier, 1, #Config.Suits)]
	local model = Instance.new("Model")
	model.Name = "SuitPreview"
	local skin = Color3.fromRGB(196, 202, 216)
	local function body(name: string, size: Vector3, at: Vector3, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = name
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.Color = skin
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = true
		p.CFrame = CFrame.new(at)
		p.Parent = model
		return p
	end
	local torso = body("UpperTorso", Vector3.new(2, 2, 1), Vector3.zero)
	local head = body("Head", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 1.6, 0), BALL)
	body("LeftArm", Vector3.new(0.9, 1.9, 0.9), Vector3.new(-1.5, 0, 0))
	body("RightArm", Vector3.new(0.9, 1.9, 0.9), Vector3.new(1.5, 0, 0))
	if tier > 1 then
		SuitModel.Helmet(model, head, s, tier)
		SuitModel.Plate(model, torso, s, tier)
	end
	model.PrimaryPart = torso
	return model
end

return SuitModel
