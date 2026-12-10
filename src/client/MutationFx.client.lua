-- Créatures arc-en-ciel (Config.Mutations, shared/Mutation) : leurs pièces changent de couleur en continu.
-- Chaque pièce porte l'étiquette Mutation.RainbowTag et son décalage de teinte (attribut Hue).
-- Lumières des créatures mutées (Mutation.LightTag) : elles pulsent doucement, chacune à son rythme.
-- Reflets sur la peau (Mutation.ShineTag) : la bande de reflet glisse en continu sur le corps et la tête.
-- Vingt fois par seconde suffit : couleurs et reflets bougent doucement.
-- 10 déc. : budget de lumières (une base pleine de créatures rares était aveuglante) : seules les MAX_LIGHTS
-- plus proches de la caméra éclairent, et elles baissent quand beaucoup sont proches (DIM_COUNT, DIM_MIN).
-- Les lumières de rareté (Creatures.client, attribut Steady) ne pulsent pas, elles suivent juste le budget.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Mutation = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Mutation"))

local SHINE_PERIOD = 2.6 -- secondes entre deux passages du reflet
local MAX_LIGHTS = 8
local NEAR = 60 -- studs autour de la caméra
local DIM_COUNT = 4 -- jusqu'à ce nombre de lumières proches, pleine force
local DIM_MIN = 0.35

local scale: { [Instance]: number } = {}
local nextBudget = 0

local function worldPos(light: Instance): Vector3?
	local p = light.Parent
	if p and p:IsA("Attachment") then
		return p.WorldPosition
	elseif p and p:IsA("BasePart") then
		return p.Position
	end
	return nil
end

local function budget()
	local cam = workspace.CurrentCamera.CFrame.Position
	local list = {}
	for _, light in ipairs(CollectionService:GetTagged(Mutation.LightTag)) do
		local pos = light:IsA("PointLight") and worldPos(light)
		if pos then
			table.insert(list, { light = light, d = (pos - cam).Magnitude })
		end
	end
	table.sort(list, function(a, b)
		return a.d < b.d
	end)
	local near = 0
	for _, e in ipairs(list) do
		if e.d <= NEAR then
			near += 1
		end
	end
	local k = math.clamp(math.sqrt(DIM_COUNT / math.max(near, 1)), DIM_MIN, 1)
	table.clear(scale)
	for i, e in ipairs(list) do
		scale[e.light] = if i <= MAX_LIGHTS then k else 0
	end
end

while true do
	local t = os.clock()
	for _, part in ipairs(CollectionService:GetTagged(Mutation.RainbowTag)) do
		if part:IsA("BasePart") then
			part.Color = Mutation.RainbowColor((part:GetAttribute("Hue") or 0) :: number, t)
		elseif part:IsA("Texture") then
			-- voile de couleur posé sur la peau
			part.Color3 = Mutation.RainbowColor((part:GetAttribute("Hue") or 0) :: number, t)
		end
	end
	for _, shine in ipairs(CollectionService:GetTagged(Mutation.ShineTag)) do
		if shine:IsA("Texture") then
			-- un passage toutes les SHINE_PERIOD secondes environ, quelle que soit la taille de la créature
			shine.OffsetStudsU = (t / SHINE_PERIOD % 1) * shine.StudsPerTileU
		end
	end
	if t >= nextBudget then
		nextBudget = t + 0.5
		budget()
	end
	for i, light in ipairs(CollectionService:GetTagged(Mutation.LightTag)) do
		if light:IsA("PointLight") then
			local base = (light:GetAttribute("Base") or 1) :: number
			local pulse = if light:GetAttribute("Steady") then 1 else 0.75 + 0.35 * math.sin(t * 2.4 + i * 1.7)
			light.Brightness = base * pulse * (scale[light] or 1)
		end
	end
	task.wait(0.05)
end
