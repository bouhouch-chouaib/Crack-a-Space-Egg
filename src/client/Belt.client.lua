-- Anime le tapis d'astéroïdes sur ce client, image par image.
-- Chaque astéroïde (un Model) porte la formule de son mouvement (attributs posés par BeltService) :
-- on calcule sa position à partir du temps serveur, donc tous les clients voient la même chose.
-- La vitesse donnée à la roche entraîne le joueur qui se tient dessus.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local folder = workspace:WaitForChild("World"):WaitForChild("Belt")
-- Roche entièrement cachée par le brouillard : déplacée seulement toutes les FAR_STEP secondes (téléphones)
local FAR_STEP = 0.5
local FADE = 30 -- studs d'arc sur lesquels une roche apparaît ou disparaît en fondu
-- Roche qu'on est en train de forer (posée par Controls.client) : elle tremble à chaque coup
local drillTarget = game:GetService("Players").LocalPlayer:WaitForChild("DrillTarget", 10) :: ObjectValue?

type Orbit = {
	radius: number,
	angle0: number,
	height: number,
	omega: number,
	t0: number,
	yaw: CFrame,
	root: BasePart?, -- la roche sur laquelle on marche
	half: number, -- demi-taille de la roche (pour le fondu au loin)
	fade: number, -- transparence de fondu actuelle (0 = bien visible)
	nextFar: number, -- cachée au loin : heure du prochain déplacement
	parts: { BasePart },
	offsets: { CFrame }, -- position de chaque pièce par rapport au pivot du modèle
}
local orbits: { [Instance]: Orbit } = {}

local function track(model: Instance)
	local radius = model:GetAttribute("Radius")
	if type(radius) ~= "number" or not model:IsA("Model") then
		return
	end
	local pivot = model:GetPivot()
	local o: Orbit = {
		radius = radius,
		angle0 = model:GetAttribute("Angle0") :: number,
		height = model:GetAttribute("Height") :: number,
		omega = model:GetAttribute("Omega") :: number,
		t0 = model:GetAttribute("T0") :: number,
		yaw = CFrame.Angles(0, (model:GetAttribute("Yaw") or 0) :: number, 0),
		root = model.PrimaryPart,
		half = if model.PrimaryPart then model.PrimaryPart.Size.Magnitude / 2 else 0,
		fade = -1, -- forcé au premier calcul
		nextFar = 0,
		parts = {},
		offsets = {},
	}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(o.parts, d)
			table.insert(o.offsets, pivot:ToObjectSpace(d.CFrame))
		end
	end
	orbits[model] = o
end

folder.ChildAdded:Connect(track)
folder.ChildRemoved:Connect(function(model)
	orbits[model] = nil
end)
for _, model in ipairs(folder:GetChildren()) do
	track(model)
end

local parts: { BasePart } = {}
local cframes: { CFrame } = {}

RunService.PreRender:Connect(function()
	local t = workspace:GetServerTimeNow()
	-- Au loin, les roches s'effacent avant la fin du brouillard (sinon silhouettes sombres sur le ciel)
	local cam = workspace.CurrentCamera.CFrame.Position
	local fogEnd = Lighting.FogEnd
	local farA, farB = fogEnd * Config.FarFade.Start, fogEnd * Config.FarFade.Finish
	table.clear(parts)
	table.clear(cframes)
	for _, o in pairs(orbits) do
		local angle = o.angle0 + o.omega * (t - o.t0)
		local pivot = CFrame.new(Config.OrbitPosition(o.radius, angle, o.height)) * o.yaw
		if drillTarget and o.root and drillTarget.Value == o.root then
			local j = 0.14
			pivot = pivot * CFrame.new((math.random() - 0.5) * j, (math.random() - 0.5) * j, (math.random() - 0.5) * j)
				* CFrame.Angles((math.random() - 0.5) * 0.02, 0, (math.random() - 0.5) * 0.02)
		end
		-- Apparition et disparition en fondu aux deux bouts du tapis (pas de roche qui « pop »)
		local fade = 1 - math.clamp((Config.Belt.SpawnArc - math.abs(angle * o.radius)) / FADE, 0, 1)
		local far = math.clamp(((pivot.Position - cam).Magnitude - o.half - farA) / (farB - farA), 0, 1)
		fade = math.max(fade, far)
		local fadeChanged = math.abs(fade - o.fade) > 0.02 or ((fade == 0 or fade == 1) and o.fade ~= fade)
		if fadeChanged then
			o.fade = fade
		end
		if far >= 1 and not fadeChanged then
			if t < o.nextFar then
				continue
			end
			o.nextFar = t + FAR_STEP * (0.75 + 0.5 * math.random()) -- pas toutes à la même image
		end
		for i, part in ipairs(o.parts) do
			table.insert(parts, part)
			table.insert(cframes, pivot * o.offsets[i])
			if fadeChanged then
				part.LocalTransparencyModifier = fade
			end
		end
		-- Vitesse tangentielle (dérivée de la position) : transporte le joueur posé dessus
		if o.root then
			local speed = o.radius * o.omega
			o.root.AssemblyLinearVelocity = Vector3.new(math.cos(angle) * speed, 0, -math.sin(angle) * speed)
		end
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end)
