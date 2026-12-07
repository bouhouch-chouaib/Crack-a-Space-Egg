-- Éclosion dans la base, côté joueur (serveur : HatchService).
-- - L'œuf qui sort de la machine atterrit dans les mains du joueur (le serveur le soude au torse,
--   ici on lève les bras). Tant qu'il le tient, un fantôme de l'œuf suit la souris sur le sol de
--   sa base : cercle vert = place libre, rouge = interdit. Clic (ou doigt) = poser.
-- - Au-dessus de chaque œuf qui incube : nom, barre de progression, temps restant, puis « READY! ».
--   Bouton « Hatch now ⚡ » (R) pour faire éclore tout de suite contre des Robux (serveur).
-- - Éclosion : l'œuf tremble de plus en plus fort et blanchit, puis éclate en lumière ;
--   le propriétaire voit une grande bannière avec la créature née et ses $/s.
-- - Créatures posées : leur carte (image, nom, $/s) flotte au-dessus de leur socle,
--   en attendant les modèles 3D des créatures.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Icons = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Icons"))
local Format = require(ReplicatedStorage.Shared:WaitForChild("Format"))
local Mutation = require(ReplicatedStorage.Shared:WaitForChild("Mutation"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))
local EggModel = require(script.Parent:WaitForChild("EggModel"))
local HatchFx = require(script.Parent:WaitForChild("HatchFx"))
local HatchCinema = require(script.Parent:WaitForChild("HatchCinema"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local LayeredFx = require(script.Parent:WaitForChild("LayeredFx"))
local Settings = require(script.Parent:WaitForChild("Settings"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local H = Config.Hatch
local new = UIKit.new

local GOOD = Color3.fromRGB(110, 255, 90)
local BAD = Color3.fromRGB(255, 70, 70)
local GOLD = Color3.fromRGB(255, 215, 60)

local function rarityOf(r: number)
	return Config.Rarities[r] or Config.Rarities[1]
end

local function timeText(s: number): string
	s = math.max(0, math.ceil(s))
	if s >= 3600 then
		return ("%dh %02dm"):format(s // 3600, (s % 3600) // 60)
	end
	return ("%d:%02d"):format(s // 60, s % 60)
end

-- $/s lisibles même petits (« 0.9 », « 3.5 », « 12 », « 2.7K »)
local function money(n: number): string
	return if n < 10 then string.format("%.1f", n) else Format.Short(n)
end

local function artOf(ring: number, name: string): string?
	for _, c in ipairs(Config.Creatures[ring] or {}) do
		if c.Name == name and c.Art ~= "" then
			return c.Art
		end
	end
	return nil
end

-- ŒUF DANS LES MAINS : POSE DIRECTE ------------------------------------------------------
-- Le serveur soude l'œuf tenu au torse et pose l'attribut HeldEgg (« anneau:rareté »).
-- Tant qu'on le tient : un fantôme montre où il ira sur le sol de sa base, clic (ou doigt) = poser.

local gui = new(
	"ScreenGui",
	{
		Name = "Hatchery",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 4,
		Parent = player:WaitForChild("PlayerGui"),
	}
)

local banner = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 110),
	Size = UDim2.fromOffset(560, 62),
	BackgroundColor3 = Color3.new(1, 1, 1),
	Visible = false,
	Parent = gui,
}, { UIKit.corner(), UIKit.stroke(3), UIKit.gradient(UIKit.Colors.Gold[1], UIKit.Colors.Gold[2]) })
UIKit.autoScale(banner)
local bannerText =
	UIKit.text({ Size = UDim2.new(1, -24, 0.56, 0), Position = UDim2.new(0, 12, 0.08, 0), Text = "", Parent = banner })
local bannerSub = UIKit.text({
	Size = UDim2.new(1, -24, 0.32, 0),
	Position = UDim2.new(0, 12, 0.62, 0),
	Text = "",
	TextColor3 = Color3.fromRGB(255, 250, 220),
	Parent = banner,
})

local placing: { ring: number, rarity: number }? = nil
local ghost: Model? = nil
local ring3d: Part? = nil
local placeX, placeZ, placeOk = 0, 0, false
local pointer: Vector2? = nil
local Device = require(script.Parent:WaitForChild("Device"))

local function myBase(): Model?
	local index = player:GetAttribute("Base")
	local bases = workspace:FindFirstChild("Ship") and workspace.Ship:FindFirstChild("Bases")
	if not bases or type(index) ~= "number" then
		return nil
	end
	for _, b in ipairs(bases:GetChildren()) do
		if b:GetAttribute("Index") == index then
			return b :: Model
		end
	end
	return nil
end

-- Même règle que le serveur (HatchService.CanPlace), pour la couleur du cercle
-- (on pose une roche : sa rareté est secrète, on montre la place d'une roche ; le serveur vérifie la vraie)
local function canPlace(base: Model, floor: BasePart, x: number, z: number, _rarity: number): (boolean, string?)
	local foot = H.Rock.Foot
	if
		math.abs(x) > floor.Size.X / 2 - H.Margin - foot * 0.5
		or math.abs(z) > floor.Size.Z / 2 - H.Margin - foot * 0.5
	then
		return false, "Too close to the wall"
	end
	for name, radius in pairs(H.KeepOut) do
		local thing = base:FindFirstChild(name)
		local pos = if thing and thing:IsA("Model")
			then thing:GetPivot().Position
			elseif thing and thing:IsA("BasePart") then thing.Position
			else nil
		if pos then
			local p = floor.CFrame:PointToObjectSpace(pos)
			if Vector2.new(p.X - x, p.Z - z).Magnitude < radius + foot * 0.4 then
				return false, if name == "Spawn" then "Not on the spawn!" else "Too close to the machine"
			end
		end
	end
	local hatchery = base:FindFirstChild("Hatchery")
	for _, m in ipairs(hatchery and hatchery:GetChildren() or {}) do
		-- un œuf peut se poser sur une créature (5 déc. : elles se traversent de toute façon) : seuls les œufs et
		-- les roches comptent
		if m:IsA("Model") and not m:GetAttribute("Creature") then
			-- La créature se promène : on mesure depuis son socle
			local pad = m:FindFirstChild("Pad") :: BasePart?
			local p = floor.CFrame:PointToObjectSpace(if pad then pad.Position else m:GetPivot().Position)
			-- (une roche ne dit pas sa rareté : on compte sa place de roche, le serveur vérifie la vraie)
			local other = if m:GetAttribute("Rock") then H.Rock.Foot else H.Footprint[(m:GetAttribute("Rarity") or 1) :: number] or 3
			if Vector2.new(p.X - x, p.Z - z).Magnitude < foot + other then
				return false, "Too close to another egg"
			end
		end
	end
	return true, nil
end

local function stopPlacing()
	placing = nil
	player:SetAttribute("PlacingEgg", nil)
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	if ring3d then
		ring3d:Destroy()
		ring3d = nil
	end
	banner.Visible = false
end

local function startPlacing(ring: number, rarity: number)
	stopPlacing()
	placing = { ring = ring, rarity = rarity }
	player:SetAttribute("PlacingEgg", true)
	-- fantôme : la roche de l'anneau (sa rareté est secrète jusqu'à la fin de l'incubation)
	local g: Model
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local set = assets and assets:FindFirstChild("Asteroids") and assets.Asteroids:FindFirstChild("Ring" .. ring)
	local template = set and (if set:IsA("Folder") then set:FindFirstChild("V1") else set)
	if template and template:IsA("Model") then
		g = template:Clone()
		local size = g:GetExtentsSize()
		g:ScaleTo(g:GetScale() * H.Rock.Start / math.max(0.1, size.Y))
		for _, d in ipairs(g:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			elseif d:IsA("LuaSourceContainer") or d:IsA("ParticleEmitter") or d:IsA("BillboardGui") then
				d:Destroy()
			end
		end
	else
		g = EggModel.Make(ring, 1, H.Rock.Start)
	end
	for _, d in ipairs(g:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 then
			d.Transparency = 0.45
		end
	end
	g:PivotTo(CFrame.new(0, -500, 0))
	g.Parent = workspace
	ghost = g
	ring3d = new("Part", {
		Name = "PlaceRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.15, H.Rock.Foot * 2, H.Rock.Foot * 2),
		Material = Enum.Material.Neon,
		Transparency = 0.45,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CFrame = CFrame.new(0, -500, 0),
		Parent = workspace,
	})
	banner.Visible = true
	UIKit.popIn(banner)
	pointer = nil
end

-- L'œuf tenu change (nouvel œuf sorti de la machine, œuf posé) : on suit
local function onHeld()
	local key = player:GetAttribute("HeldEgg")
	local ring, rarity = nil, nil
	if type(key) == "string" then
		local a, b = key:match("(%d+):(%d+)")
		ring, rarity = tonumber(a), tonumber(b)
	end
	if ring and rarity then
		if not placing or placing.ring ~= ring or placing.rarity ~= rarity then
			startPlacing(ring, rarity)
		end
	elseif placing then
		stopPlacing()
	end
end
player:GetAttributeChangedSignal("HeldEgg"):Connect(onHeld)
task.defer(onHeld)

local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Include

RunService.RenderStepped:Connect(function()
	if not placing or not ghost or not ring3d then
		return
	end
	local current = placing :: { ring: number, rarity: number }
	local waiting = (player:GetAttribute("WaitingEggs") or 0) :: number
	local name = "rock"
	Icons.Apply(
		bannerSub,
		("{Home} Base %d/%d"):format(
			(player:GetAttribute("BaseUsed") or 0) :: number,
			(player:GetAttribute("BaseSlots") or H.Slots) :: number
		)
			.. (
				if waiting > 0
					then ("   ·   +%d egg%s waiting"):format(waiting, if waiting > 1 then "s" else "")
					else ""
			)
	)
	local hide = function(text: string)
		ghost:PivotTo(CFrame.new(0, -500, 0))
		ring3d.CFrame = CFrame.new(0, -500, 0)
		placeOk = false
		Icons.Apply(bannerText, text)
	end
	local base = myBase()
	local floor = base and base:FindFirstChild("Floor") :: BasePart?
	if not base or not floor then
		return hide("{Home} Bring your " .. name .. " to your base!")
	end
	-- Loin de sa base : on lui dit d'y retourner
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp and (hrp.Position - floor.Position).Magnitude > math.max(floor.Size.X, floor.Size.Z) * 1.2 then
		return hide("{Home} Bring your " .. name .. " to your base!")
	end
	-- base pleine : la roche reste dans les mains (6 déc.), on le dit ; un clic secoue ce message
	if ((player:GetAttribute("BaseUsed") or 0) :: number) >= ((player:GetAttribute("BaseSlots") or H.Slots) :: number) then
		return hide("{Cross} BASE FULL! Sell a creature to make room")
	end
	local kind = Device.Kind()
	local touch = kind == "Touch"
	local pad = kind == "Gamepad"
	floorParams.FilterDescendantsInstances = { floor }
	local hit: RaycastResult? = nil
	if pad and hrp then
		-- manette : l'œuf ira juste devant le joueur ; il marche pour choisir la place
		local look = hrp.CFrame.LookVector * Vector3.new(1, 0, 1)
		local ahead = hrp.Position + (if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis) * (3 + H.Rock.Foot)
		hit = workspace:Raycast(ahead + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), floorParams)
		if not hit then
			return hide("{Home} Walk onto your base floor")
		end
	else
		local screen = if touch then pointer else UserInputService:GetMouseLocation()
		if not screen then
			return hide("{Tap} Tap your base floor to place your " .. name)
		end
		-- Souris : position dans la fenêtre ; doigt : position dans l'interface (sans la barre du haut)
		local ray = if touch
			then camera:ScreenPointToRay(screen.X, screen.Y)
			else camera:ViewportPointToRay(screen.X, screen.Y)
		hit = workspace:Raycast(ray.Origin, ray.Direction * 500, floorParams)
		if not hit then
			return hide(if touch then "{Tap} Tap your base floor to place your " .. name else "{Mouse} Point at your base floor to place your " .. name)
		end
	end
	if not hit then
		return
	end
	local p = floor.CFrame:PointToObjectSpace(hit.Position)
	placeX, placeZ = p.X, p.Z
	local ok, why = canPlace(base, floor, placeX, placeZ, current.rarity)
	placeOk = ok
	local h = H.Rock.Start
	local top = floor.CFrame * CFrame.new(placeX, floor.Size.Y / 2, placeZ)
	-- (le fantôme est posé par son centre)
	local t = os.clock()
	local center = CFrame.new(top.Position + Vector3.new(0, h / 2 + 0.6 + math.sin(t * 4) * 0.15, 0)) * CFrame.Angles(0, t, 0)
	local cf = ghost:GetBoundingBox()
	ghost:PivotTo(center * cf:ToObjectSpace(ghost:GetPivot()))
	ring3d.CFrame = CFrame.new(top.Position + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	ring3d.Color = if ok then GOOD else BAD
	Icons.Apply(
		bannerText,
		if ok
			then (if pad then ("Press %s to place your "):format(Device.Key("place")) elseif touch then "{Tap} Tap to place your " else "{Mouse} Click to place your ") .. name
			else "{Cross} " .. (why or "Not here")
	)
end)

local function tryPlace()
	if not placing then
		return
	end
	if not placeOk then
		UIKit.shake(banner)
		return
	end
	local current = placing :: { ring: number, rarity: number }
	Remotes.PlaceEgg:FireServer(current.ring, current.rarity, placeX, placeZ)
	-- Le fantôme disparaît tout de suite ; le serveur pose l'œuf et met le suivant dans les mains
	if ghost then
		ghost:PivotTo(CFrame.new(0, -500, 0))
	end
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not placing or processed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Device.Pad.Place then
		tryPlace()
	elseif input.UserInputType == Enum.UserInputType.Touch then
		pointer = Vector2.new(input.Position.X, input.Position.Y)
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if placing and input.UserInputType == Enum.UserInputType.Touch then
		pointer = Vector2.new(input.Position.X, input.Position.Y)
	end
end)
UserInputService.InputEnded:Connect(function(input, processed)
	if placing and not processed and input.UserInputType == Enum.UserInputType.Touch then
		pointer = Vector2.new(input.Position.X, input.Position.Y)
		task.wait() -- laisse le fantôme se placer
		tryPlace()
	end
end)

-- Bras qui portent l'œuf (tous les joueurs qui tiennent un œuf, R15)
local DOWN = Vector3.new(0, -1, 0)
local function rotFromTo(a: Vector3, b: Vector3): CFrame
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-5 then
		return CFrame.new()
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(a:Dot(b), -1, 1)))
end
local function aimArm(
	character: Model,
	upper: string,
	shoulderName: string,
	lower: string,
	elbowName: string,
	grip: Vector3
)
	local up = character:FindFirstChild(upper)
	local shoulder = up and up:FindFirstChild(shoulderName) :: Motor6D?
	if not shoulder or not shoulder.Part0 then
		return
	end
	local joint = shoulder.Part0.CFrame * shoulder.C0
	local d = grip - joint.Position
	if d.Magnitude < 0.05 then
		return
	end
	shoulder.Transform = rotFromTo(DOWN, joint:VectorToObjectSpace(d.Unit))
	local low = character:FindFirstChild(lower)
	local elbow = low and low:FindFirstChild(elbowName) :: Motor6D?
	if elbow then
		elbow.Transform = CFrame.Angles(0.35, 0, 0)
	end
end
RunService.PreSimulation:Connect(function()
	local camPos = camera.CFrame.Position
	for _, p in ipairs(Players:GetPlayers()) do
		local character = p.Character
		-- l'œuf dérroché, ou la roche qu'on rapporte à la base (CarryService)
		local egg = character and (character:FindFirstChild("HeldEgg") or character:FindFirstChild("CarriedRock")) :: Model?
		local core = egg and egg.PrimaryPart
		if character and core and (core.Position - camPos).Magnitude < 150 then
			local h = (egg:GetAttribute("BodyHeight") or 2) :: number
			local side = core.CFrame.RightVector * h * 0.42
			local right = character:FindFirstChild("RightUpperArm") :: BasePart?
			local a, b = core.Position + side, core.Position - side
			if right and (b - right.Position).Magnitude < (a - right.Position).Magnitude then
				a, b = b, a
			end
			aimArm(character, "RightUpperArm", "RightShoulder", "RightLowerArm", "RightElbow", a)
			aimArm(character, "LeftUpperArm", "LeftShoulder", "LeftLowerArm", "LeftElbow", b)
		end
	end
end)

-- ŒUFS QUI INCUBENT ---------------------------------------------------------------------

type Incub = {
	model: Model,
	gui: BillboardGui,
	fill: Frame,
	time: TextLabel,
	ready: boolean,
	prompts: { ProximityPrompt },
}
local incubating: { [Model]: Incub } = {}

local function trackIncubating(m: Instance)
	if not m:IsA("Model") or incubating[m] then
		return
	end
	local core = m:WaitForChild("Core", 10) :: BasePart?
	if not core or incubating[m] then
		return
	end
	local h = (m:GetAttribute("BodyHeight") or 3) :: number
	local name = (m:GetAttribute("EggName") or "Egg") :: string
	local rarity = (m:GetAttribute("Rarity") or 1) :: number
	-- une roche ne dit pas sa rareté : couleurs neutres (sa lumière, dans les fissures, la dévoile peu à peu)
	local r = if m:GetAttribute("Rock") then { Color = Color3.fromRGB(205, 210, 225) } else rarityOf(rarity)
	local isRock = m:GetAttribute("Rock") == true
	if isRock then
		-- elle grossit : le minuteur se place au-dessus de sa taille finale probable
		h = math.max(h, 4)
	end
	local b = new("BillboardGui", {
		Name = "HatchTimer",
		Size = UDim2.fromOffset(170, 66),
		StudsOffsetWorldSpace = Vector3.new(0, h * 0.9 + 1.4, 0),
		MaxDistance = 90,
		LightInfluence = 0,
		Adornee = core,
		Parent = gui,
	})
	UIKit.text({
		Size = UDim2.new(1, 0, 0, 22),
		Text = name,
		TextColor3 = r.Color:Lerp(Color3.new(1, 1, 1), 0.25),
		Parent = b,
	})
	local bar = new(
		"Frame",
		{
			Size = UDim2.new(1, -20, 0, 18),
			Position = UDim2.fromOffset(10, 24),
			BackgroundColor3 = Color3.fromRGB(30, 32, 44),
			Parent = b,
		},
		{ UIKit.corner(), UIKit.stroke(2) }
	)
	local fill = new(
		"Frame",
		{ Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = bar },
		{ UIKit.gradient(r.Color:Lerp(Color3.new(1, 1, 1), 0.4), r.Color) }
	)
	local time =
		UIKit.text({ Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 44), Text = "", Parent = b })
	local prompts = {}
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			table.insert(prompts, d)
		end
	end
	incubating[m] = { model = m, gui = b, fill = fill, time = time, ready = false, prompts = prompts }
end

local function untrackIncubating(m: Instance)
	local st = incubating[m :: Model]
	if st then
		st.gui:Destroy()
		incubating[m :: Model] = nil
	end
end

-- ROCHES QUI SE FISSURENT ET ŒUF RÉVÉLÉ (nouveau cycle du 1er déc.) ---------------------------------
-- La roche posée grossit (le serveur la redimensionne) et se fissure par étapes (attribut Crack) : des fissures
-- s'ouvrent sur ses faces et une lumière de la couleur de sa rareté (attribut Glow, posé à la première fissure)
-- filtre de plus en plus. Quand elle éclate, l'œuf révélé (attribut RevealedAt) apparaît dans un éclat.
local CRACKS = { "rbxassetid://94972210493198", "rbxassetid://94296533181521", "rbxassetid://125866557757494" }
local CRACK_FACES = { Enum.NormalId.Front, Enum.NormalId.Right, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Top }

local function rockParts(m: Model): { BasePart }
	local list = {}
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "Core" and d.Transparency < 1 then
			table.insert(list, d)
		end
	end
	return list
end

local function crackRock(m: Model)
	local stage = (m:GetAttribute("Crack") or 0) :: number
	local glow = m:GetAttribute("Glow") :: Color3?
	local color = if glow then glow:Lerp(Color3.new(1, 1, 1), 0.25) else Color3.fromRGB(255, 240, 200)
	local done = (m:GetAttribute("CracksShown") or 0) :: number
	for _, p in ipairs(rockParts(m)) do
		for k = done + 1, stage do
			for j = 1, 2 do
				local d = Instance.new("Decal")
				d.Name = "Crack"
				d.Texture = CRACKS[(k + j) % #CRACKS + 1]
				d.Face = CRACK_FACES[((k - 1) * 2 + j - 1) % #CRACK_FACES + 1]
				d.Color3 = color
				d.ZIndex = k
				d.Parent = p
			end
		end
		for _, d in ipairs(p:GetChildren()) do
			if d:IsA("Decal") and d.Name == "Crack" then
				d.Color3 = color
			end
		end
	end
	m:SetAttribute("CracksShown", stage)
	-- la lumière de la rareté, de plus en plus forte ; quelques éclats qui s'échappent des fissures
	local core = m:FindFirstChild("Core") :: BasePart?
	if core and glow and stage > 0 then
		local light = core:FindFirstChild("RockGlow") :: PointLight?
		if not light then
			light = Instance.new("PointLight")
			light.Name = "RockGlow"
			light.Shadows = false
			light.Parent = core
		end
		local l = light :: PointLight
		l.Color = glow
		l.Brightness = 0.6 + 0.9 * stage
		l.Range = 6 + 3 * stage
		local e = core:FindFirstChild("RockSparks") :: ParticleEmitter?
		if not e then
			e = Instance.new("ParticleEmitter")
			e.Name = "RockSparks"
			e.Texture = UIKit.Art.FxGlow
			e.LightEmission = 1
			e.LightInfluence = 0
			e.Speed = NumberRange.new(1.5, 3.5)
			e.SpreadAngle = Vector2.new(180, 180)
			e.Lifetime = NumberRange.new(0.6, 1.1)
			e.Transparency = NumberSequence.new(0.2, 1)
			e.Parent = core
		end
		local em = e :: ParticleEmitter
		em.Color = ColorSequence.new(glow:Lerp(Color3.new(1, 1, 1), 0.4), glow)
		em.Size = NumberSequence.new(0.5, 0.1)
		em.Rate = 2 + 4 * stage
		if stage > done then
			Sfx.Play("Crack", { at = core.Position, volume = 0.45, pitch = 0.9 + 0.12 * stage })
		end
	end
end

local function watchRock(m: Instance)
	if not m:IsA("Model") or not m:GetAttribute("Rock") then
		return
	end
	m:WaitForChild("Core", 10)
	crackRock(m)
	m:GetAttributeChangedSignal("Crack"):Connect(function()
		crackRock(m)
	end)
	m:GetAttributeChangedSignal("Glow"):Connect(function()
		crackRock(m)
	end)
end

-- l'œuf révélé (la roche vient d'éclater) : éclats de roche, éclair de sa couleur, son
local function revealEgg(m: Instance)
	if not m:IsA("Model") or m:GetAttribute("Rock") then
		return
	end
	local at = m:GetAttribute("RevealedAt") :: number?
	if not at then
		m:GetAttributeChangedSignal("RevealedAt"):Wait()
		at = m:GetAttribute("RevealedAt") :: number?
	end
	if not at or workspace:GetServerTimeNow() - at > 3 then
		return
	end
	local core = m:WaitForChild("Core", 5) :: BasePart?
	if not core then
		return
	end
	local r = rarityOf((m:GetAttribute("Rarity") or 1) :: number)
	local h = (m:GetAttribute("BodyHeight") or 3) :: number
	local a = Instance.new("Attachment")
	a.Parent = core
	LayeredFx.new(a, { kind = "Shatter", size = h * 3.2, colors = { r.Color, r.Color:Lerp(Color3.new(1, 1, 1), 0.5) }, lifetime = 0.6, zOffset = h }):Emit()
	LayeredFx.new(a, { kind = "EggPop", size = h * 2.6, colors = { r.Color, r.Color:Lerp(Color3.new(1, 1, 1), 0.55) }, lifetime = 0.7, upright = true }):Emit()
	local light = Instance.new("PointLight")
	light.Color = r.Color
	light.Brightness = 6
	light.Range = 18
	light.Shadows = false
	light.Parent = a
	game:GetService("TweenService"):Create(light, TweenInfo.new(0.7), { Brightness = 0 }):Play()
	game:GetService("Debris"):AddItem(a, 1.2)
	Sfx.Play("RockBreak", { at = core.Position, volume = if m:GetAttribute("Owner") == player.UserId then 1 else 0.5 })
	Sfx.Play("Pop", { at = core.Position, pitch = 1.2 })
end

CollectionService:GetInstanceAddedSignal("Incubating"):Connect(function(m)
	task.spawn(watchRock, m)
	task.spawn(revealEgg, m)
end)
for _, m in ipairs(CollectionService:GetTagged("Incubating")) do
	task.spawn(watchRock, m)
end

CollectionService:GetInstanceAddedSignal("Incubating"):Connect(trackIncubating)
CollectionService:GetInstanceRemovedSignal("Incubating"):Connect(untrackIncubating)
for _, m in ipairs(CollectionService:GetTagged("Incubating")) do
	task.spawn(trackIncubating, m)
end

-- Éclosion en cours : l'œuf n'est plus animé par Eggs.client ; HatchFx le charge (il tremble, brille,
-- se fissure de rayons, grossit jusqu'à la taille de la créature) puis le fait éclater à Remotes.Hatched
local charging: { [Model]: any } = {}
local recent: { any } = {} -- charges finies (œuf détruit), en attendant leur Remotes.Hatched

local function startCharge(m: Model)
	if charging[m] then
		return
	end
	CollectionService:RemoveTag(m, "Egg")
	local core = m.PrimaryPart
	if not core or (core.Position - camera.CFrame.Position).Magnitude > 220 then
		return
	end
	local rarity = (m:GetAttribute("Rarity") or 1) :: number
	local started = (m:GetAttribute("Hatching") or workspace:GetServerTimeNow()) :: number
	local dur = (m:GetAttribute("HatchDuration") or 2) :: number
	local mine = m:GetAttribute("Owner") == player.UserId
	local left = math.max(0.3, dur - (workspace:GetServerTimeNow() - started))
	local grow = (m:GetAttribute("HatchGrow") or 1) :: number
	-- les œufs les plus rares du joueur (attribut Cinema, décidé par HatchService) : la charge se joue sur une
	-- copie de l'œuf, dans la salle noire (client/HatchCinema) ; les autres joueurs voient l'éclosion normale
	local stage: Model? = nil
	if mine and m:GetAttribute("Cinema") == true and left > 2 then
		stage = HatchCinema.Start(m, left)
	end
	local where: Vector3? = nil -- position des sons (aucune dans la salle noire : on y est)
	if stage then
		grow = math.min(grow, H.Cinema.MaxGrow)
	else
		where = core.Position
	end
	local fx = HatchFx.Charge(stage or m, {
		rarity = rarity,
		grow = grow,
		duration = left,
		owner = mine,
		odds = Config.LuckShown((m:GetAttribute("Ring") or 1) :: number, rarity, m:GetAttribute("HatchOdds") :: number?),
		chance = m:GetAttribute("HatchOdds") :: number?,
		luck = m:GetAttribute("HatchLuck") :: number?,
		-- éclair de chance : un claquement sec, et un coup de tonnerre court derrière lui
		onStrike = function(i: number)
			Sfx.Play("Crack", { at = where, volume = if mine then 0.8 else 0.4, pitch = 1.45 + 0.05 * i })
			local thunder = Sfx.Play("Boom", { at = where, volume = if mine then 0.45 else 0.22, pitch = 1.9 })
			if thunder then
				task.delay(0.3, function()
					if thunder.Parent then
						UIKit.tween(thunder, 0.3, { Volume = 0 })
						task.wait(0.35)
						if thunder.Parent then
							thunder:Destroy()
						end
					end
				end)
			end
		end,
		onCrack = function(i: number)
			Sfx.Play("Crack", { at = where, volume = if mine then 0.5 else 0.25, pitch = 0.8 + 0.08 * i })
		end,
		-- compteur de chance : cliquetis qui montent, « ding » à chaque palier ×10, arrivée (propriétaire)
		onLuck = if mine
			then function(kind: string, v: number)
				if kind == "tick" then
					Sfx.Play("Click", { volume = 0.35, pitch = 0.9 + 0.9 * v })
				elseif kind == "step" then
					Sfx.Play("Coin", { volume = 0.7, pitch = 0.9 + 0.1 * v })
				else
					Sfx.Play("Reward", { volume = 0.9, pitch = 1.2 })
				end
			end
			else nil,
	})
	if stage then
		-- Remotes.Hatched donne la place de l'œuf dans la base : c'est par elle qu'on retrouve cette charge
		fx.origin = core.Position
		fx.stage = stage
	end
	charging[m] = fx
	if rarity >= 3 then
		-- la montée dure 2,6 s à vitesse normale : sur une longue charge, elle part plus tard pour finir
		-- pile sur l'éclatement
		local pitch = math.clamp(2.6 / left, 0.6, 1.2)
		task.delay(math.max(0, left - 2.6 / pitch), function()
			if charging[m] == fx then
				Sfx.Play("Riser", { at = where, volume = if mine then 1 else 0.5, pitch = pitch })
			end
		end)
	end
end

RunService.RenderStepped:Connect(function()
	local now = workspace:GetServerTimeNow()
	local t = os.clock()
	for m, st in pairs(incubating) do
		if not m.Parent then
			untrackIncubating(m)
			continue
		end
		-- Les boutons « Hatch » et « Hatch now » ne s'affichent que chez le propriétaire de l'œuf
		if m:GetAttribute("Owner") ~= player.UserId then
			for _, pr in ipairs(st.prompts) do
				if pr.Enabled then
					pr.Enabled = false
				end
			end
		end
		local at = (m:GetAttribute("HatchAt") or 0) :: number
		local total = (m:GetAttribute("HatchTime") or 1) :: number
		local left = at - now
		local f = math.clamp(1 - left / total, 0, 1)
		st.fill.Size = UDim2.fromScale(f, 1)
		if m:GetAttribute("Hatching") then
			Icons.Apply(st.time, "{Hatch} HATCHING!")
			st.time.TextColor3 = GOLD
			startCharge(m)
		elseif left <= 0 then
			if not st.ready then
				st.ready = true
				UIKit.bump(st.time, 0.3)
			end
			local own = m:GetAttribute("Owner") == player.UserId
			Icons.Apply(st.time, if own then (if Device.IsTouch() then "{Hatch} READY! Tap HATCH" else "{Hatch} READY! Press " .. Device.Key("hatch")) else "{Hatch} READY!")
			st.time.TextColor3 = GOLD:Lerp(Color3.new(1, 1, 1), 0.5 + 0.5 * math.sin(t * 6))
		else
			Icons.Apply(st.time, "{Hourglass} " .. timeText(left))
			st.time.TextColor3 = Color3.new(1, 1, 1)
		end
	end
	for m, fx in pairs(charging) do
		if not m.Parent then
			-- l'œuf vient d'être détruit par le serveur : l'éclatement arrive avec Remotes.Hatched
			fx.stop()
			charging[m] = nil
			fx.ended = os.clock()
			table.insert(recent, fx)
		end
	end
end)

-- ÉCLATEMENT ET BANNIÈRE ------------------------------------------------------------------

-- rarity : rareté affichée ; species : rang de l'espèce dans l'anneau (son modèle)
local function hatchBanner(ring: number, rarity: number, name: string, income: number, petSize: number?, special: string?, mutation: string?, odds: number?, species: number?)
	-- 5 déc. : présentée en plein écran, comme dans la salle noire des œufs rares (HatchCinema) : la créature seule
	-- au milieu, son nom et sa rareté en haut, ses gains et sa taille en bas, sa chance penchée sur les côtés,
	-- deux bandes noires. Elle se ferme seule (H.BannerTime) ou d'un clic.
	local r = rarityOf(rarity)
	local tier = Config.PetSize(petSize)
	local mut = Config.Mutation(mutation)
	local wow = special == "wow" -- la créature rare du tutoriel
	local fxColor = if wow then Color3.fromRGB(255, 205, 60) elseif mut then mut.Color else r.Color
	-- sa propre interface, au-dessus de tout le reste (HUD, fenêtres)
	local playerGui = player:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("PetReveal")
	if old then
		old:Destroy()
	end
	local screen = new("ScreenGui", {
		Name = "PetReveal",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 50,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = playerGui,
	})
	local frame = new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.25,
		AutoButtonColor = false,
		Text = "",
		ZIndex = 30,
		Parent = screen,
	})
	-- bandes noires : pas sur téléphone, où l'écran est déjà petit (7 déc.)
	for _, y in ipairs(if Device.IsTouch() then {} else { 0, 1 }) do
		new("Frame", {
			AnchorPoint = Vector2.new(0, y),
			Position = UDim2.fromScale(0, y),
			Size = UDim2.fromScale(1, 0.1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 31,
			Parent = frame,
		})
	end
	-- rayons et halo derrière la créature
	UIKit.rays(frame, { color = fxColor, size = if wow then 1000 else 800, transparency = 0.25, position = UDim2.fromScale(0.5, 0.5), z = 31 })
	UIKit.glow(frame, { color = fxColor, size = if wow then 820 else 640, transparency = if wow then 0.4 else 0.6, position = UDim2.fromScale(0.5, 0.5), z = 31 })
	if rarity >= 4 or wow or mut then
		UIKit.sparkles(frame, { count = if wow or mut then 14 else 8 + rarity, color = fxColor, z = 33 })
	end
	if mut then
		-- une mutation : la fête monte d'un cran
		UIKit.burst(frame, UDim2.fromScale(0.5, 0.5), fxColor)
		task.delay(0.3, UIKit.burst, frame, UDim2.fromScale(0.3, 0.4), fxColor)
		task.delay(0.5, UIKit.burst, frame, UDim2.fromScale(0.7, 0.4), fxColor)
		Sfx.Play("LevelUp", { pitch = 1.15 })
	end
	if wow then
		UIKit.burst(frame, UDim2.fromScale(0.5, 0.5), fxColor)
		task.delay(0.35, UIKit.burst, frame, UDim2.fromScale(0.3, 0.4), fxColor)
		task.delay(0.6, UIKit.burst, frame, UDim2.fromScale(0.7, 0.4), fxColor)
		Sfx.Play("Reward")
	end
	-- La créature en 3D qui se balance (ou son image tant qu'elle n'a pas de modèle), au milieu
	local folder = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("Creatures")
	local template = folder and folder:FindFirstChild(("R%d_T%d"):format(ring, species or rarity)) :: Model?
	local img: GuiObject
	if template then
		local vp = new("ViewportFrame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromScale(0.46, 0.46),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(190, 190, 205),
			LightColor = Color3.new(1, 1, 1),
			LightDirection = Vector3.new(-1, -1.5, -1),
			ZIndex = 32,
			Parent = frame,
		})
		local c = template:Clone()
		Mutation.Apply(c, mutation)
		c:PivotTo(CFrame.new())
		c.Parent = vp
		local _, size = c:GetBoundingBox()
		local cam = new("Camera", { FieldOfView = 30, Parent = vp })
		local dist = math.max(size.X, size.Y, size.Z) * 2.1
		local mid = Vector3.new(0, size.Y * 0.45, 0)
		cam.CFrame = CFrame.lookAt(mid + Vector3.new(0, size.Y * 0.2, -dist), mid)
		vp.CurrentCamera = cam
		local conn
		conn = RunService.RenderStepped:Connect(function()
			if not vp.Parent then
				conn:Disconnect()
				return
			end
			c:PivotTo(CFrame.Angles(0, math.sin(os.clock() * 1.4) * 0.6, 0))
		end)
		img = vp
	else
		local art = artOf(ring, name)
		img = UIKit.icon(art or "Creatures", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromScale(0.36, 0.36),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			ZIndex = 32,
			Parent = frame,
		})
	end
	UIKit.popIn(img)
	local function label(props: { [string]: any }): TextLabel
		props.ZIndex = props.ZIndex or 34
		props.Parent = frame
		local t = UIKit.text(props)
		UIKit.popIn(t)
		return t
	end
	-- en haut : son nom en grand (mutation comprise) et sa rareté dessous
	local nameLabel = label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.115),
		Size = UDim2.fromScale(0.8, 0.1),
		Text = ((if mut then mut.Name .. " " else "") .. name):upper(),
		TextColor3 = (if mut then mut.Color else r.Color):Lerp(Color3.new(1, 1, 1), 0.2),
		Stroke = 5,
	})
	UIKit.shinyText(nameLabel, if mut then mut.Color else r.Color)
	label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.215),
		Size = UDim2.fromScale(0.4, 0.055),
		Text = r.Name,
		TextColor3 = r.Color:Lerp(Color3.new(1, 1, 1), 0.2),
		Stroke = 3,
	})
	-- première créature, ou la rare du tutoriel : dit dans la bande du haut
	if wow or special == "first" then
		label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.05),
			Size = UDim2.fromScale(0.6, 0.06),
			Text = if wow then "{Hatch} WOW! SO RARE!" else "{Hatch} YOUR FIRST CREATURE!",
			ZIndex = 35,
			Stroke = 3,
		})
	end
	-- en bas : ce qu'elle rapporte, et sa taille si elle en a une
	label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, if tier.Name ~= "" then 0.8 else 0.885),
		Size = UDim2.fromScale(0.4, 0.065),
		Text = "+$" .. money(income) .. "/s",
		TextColor3 = UIKit.Money,
		Stroke = 4,
	})
	if tier.Name ~= "" then
		local sizeLabel = label({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.885),
			Size = UDim2.fromScale(0.4, 0.08),
			Text = tier.Name:upper(),
			TextColor3 = tier.Color,
			Stroke = 5,
		})
		UIKit.wiggle(sizeLabel, 3, 3)
	end
	-- penchées sur les côtés : la vraie chance « 1 in N » à gauche, le compteur de chance « x N » à droite
	if odds and odds >= 2 then
		label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.19, 0.56),
			Size = UDim2.fromScale(0.26, 0.075),
			Rotation = -14,
			Text = "1 in " .. HatchFx.LuckText(odds),
			TextColor3 = HatchFx.OddsColor(odds),
			Stroke = 5,
		})
	end
	do
		local row, luckLabel, icon = HatchFx.LuckRow(frame, 44)
		row.AnchorPoint = Vector2.new(0.5, 0.5)
		row.Position = UDim2.fromScale(0.81, 0.46)
		row.Size = UDim2.fromScale(0.3, 0.07)
		row.Rotation = 12
		row.ZIndex = 34
		luckLabel.ZIndex = 34
		luckLabel.Text = "x" .. HatchFx.LuckText(Config.LuckShown(ring, rarity, odds))
		icon.ZIndex = 34
		for _, d in ipairs(icon:GetDescendants()) do
			if d:IsA("GuiObject") then
				d.ZIndex = 35
			end
		end
		UIKit.popIn(row)
	end
	label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.95),
		Size = UDim2.fromScale(0.4, 0.04),
		Text = if Device.IsTouch() then "TAP TO CONTINUE" else "CLICK TO CONTINUE",
		TextColor3 = Color3.new(1, 1, 1),
		ZIndex = 35,
		Stroke = 2,
	})
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		UIKit.tween(frame, 0.25, { BackgroundTransparency = 1 })
		for _, d in ipairs(frame:GetDescendants()) do
			if d:IsA("GuiObject") then
				d.Visible = false
			end
		end
		task.wait(0.25)
		screen:Destroy()
	end
	-- un clic juste après l'apparition ne compte pas (le joueur cliquait peut-être encore pour faire éclore)
	task.delay(0.6, function()
		frame.MouseButton1Click:Connect(close)
	end)
	task.delay(H.BannerTime, close)
end

Remotes:WaitForChild("Hatched").OnClientEvent
	:Connect(function(owner: Player, pos: Vector3, ring: number, rarity: number, name: string, income: number, size: number?, special: string?, mutation: string?, odds: number?, tier: number?)
		-- l'œuf qui a éclaté : la charge partie de ce point (il a grossi et s'est peut-être élevé)
		local fx = nil
		for i = #recent, 1, -1 do
			local f = recent[i]
			if os.clock() - f.ended > 3 then
				table.remove(recent, i)
			elseif (f.origin - pos).Magnitude < 2 then
				fx = f
				table.remove(recent, i)
				break
			end
		end
		-- (1er déc. : ce message peut arriver avant que la boucle d'affichage ait vu l'œuf disparaître ; la charge
		-- est alors encore dans « charging ». Sans cette recherche, la cinématique des œufs rares ne recevait
		-- jamais l'éclatement : la copie de l'œuf restait figée dans la salle noire jusqu'au garde-fou.)
		if not fx then
			for m, f in pairs(charging) do
				if (f.origin - pos).Magnitude < 2 then
					fx = f
					f.stop()
					charging[m] = nil
					break
				end
			end
		end
		local look = if special == "wow" then math.max(rarity, 5) else rarity -- la créature rare : effets de Légendaire
		if fx and fx.stage then
			-- cinématique : l'œuf éclate dans la salle noire, la caméra plonge dans sa lumière, la créature est
			-- présentée, puis retour à la base
			fx.stage:Destroy()
			HatchFx.Burst(fx.center, fx.size, fx.groundY, look, true)
			-- pas de bannière au retour (1er déc.) : la cinématique a déjà présenté la créature et son nom
			HatchCinema.Reveal({ ring = ring, rarity = rarity, tier = tier, size = size, mutation = mutation, name = name, income = income, odds = odds }, function() end)
			return
		end
		if (pos - camera.CFrame.Position).Magnitude < 220 then
			if fx then
				HatchFx.Burst(fx.center, fx.size, fx.groundY, look, owner == player)
			else
				local h = H.EggHeight[rarity] or 3
				HatchFx.Burst(pos, h, pos.Y - h / 2 - 0.6, look, owner == player)
			end
		end
		if owner == player then
			-- la bannière attend que la créature soit sortie de l'œuf
			task.delay(0.7 + 0.12 * rarity, hatchBanner, ring, rarity, name, income, size, special, mutation, odds, tier)
		end
	end)

-- CRÉATURES POSÉES ------------------------------------------------------------------------

local creatures: { [Model]: BillboardGui } = {}

local function trackCreature(m: Instance)
	-- réglage « cacher les créatures des autres » : pas d'étiquette non plus
	if not m:IsA("Model") or creatures[m] or Settings.Hidden(m) then
		return
	end
	-- Créature en 3D : le nom et les $/s flottent au-dessus de sa tête (elle se promène : Creatures.client)
	if m:GetAttribute("Has3D") then
		local body = m:WaitForChild("Body", 10) :: Model?
		local bcore = body and body:WaitForChild("Core", 10) :: BasePart?
		if not body or not bcore or creatures[m] then
			return
		end
		local r = rarityOf((m:GetAttribute("Rarity") or 1) :: number)
		local h = (body:GetAttribute("Height") or 3) :: number
		h *= Settings.HeightScale(h) -- réglage « même taille » : l'étiquette suit la taille montrée
		local tier = Config.PetSize((m:GetAttribute("Size") or 1) :: number)
		local tag = new("BillboardGui", {
			Name = "CreatureTag",
			Size = UDim2.fromOffset(170, 46),
			StudsOffsetWorldSpace = Vector3.new(0, h + 1.1, 0),
			MaxDistance = 90,
			LightInfluence = 0,
			Adornee = bcore,
			Parent = gui,
		})
		-- nom (« Giant Dust Bunny ») : le mot de la taille à sa couleur
		local shown = (m:GetAttribute("Creature") or "?") :: string
		local nameText = UIKit.text({
			Size = UDim2.fromScale(1, 0.55),
			Text = shown,
			TextColor3 = r.Color:Lerp(Color3.new(1, 1, 1), 0.2),
			Parent = tag,
		})
		-- le mot de la mutation et celui de la taille, chacun à sa couleur (« Gold Giant Dust Bunny »)
		local mut = Config.Mutation(m:GetAttribute("Mutation") :: string?)
		local rest = shown
		local rich = ""
		if mut and rest:sub(1, #mut.Name + 1) == mut.Name .. " " then
			rich ..= ('<font color="#%s">%s</font> '):format(mut.Color:ToHex(), mut.Name)
			rest = rest:sub(#mut.Name + 2)
		end
		if tier.Name ~= "" and rest:sub(1, #tier.Name + 1) == tier.Name .. " " then
			rich ..= ('<font color="#%s">%s</font> '):format(tier.Color:ToHex(), tier.Name)
			rest = rest:sub(#tier.Name + 2)
		end
		if rich ~= "" then
			nameText.RichText = true
			nameText.Text = rich .. rest
		end
		UIKit.text({
			Size = UDim2.fromScale(1, 0.45),
			Position = UDim2.fromScale(0, 0.55),
			Text = "{Cash} " .. money((m:GetAttribute("Income") or 0) :: number) .. "/s",
			TextColor3 = UIKit.Money,
			Parent = tag,
		})
		creatures[m] = tag
		return
	end
	local core = m:WaitForChild("Core", 10) :: BasePart?
	if not core or creatures[m] then
		return
	end
	local ring = (m:GetAttribute("Ring") or 1) :: number
	local rarity = (m:GetAttribute("Rarity") or 1) :: number
	local name = (m:GetAttribute("Creature") or "?") :: string
	local species = (m:GetAttribute("Species") or name) :: string
	local size = (m:GetAttribute("Size") or 1) :: number
	local income = (m:GetAttribute("Income") or 0) :: number
	local r = rarityOf(rarity)
	-- Taille de la carte : plus grande pour les créatures rares et les grands spécimens
	local s = (1.8 + rarity * 0.25) * size
	local b = new("BillboardGui", {
		Name = "CreatureCard",
		Size = UDim2.fromScale(s, s * 1.35),
		StudsOffsetWorldSpace = Vector3.new(0, s * 0.35, 0),
		MaxDistance = 120,
		LightInfluence = 0,
		Adornee = core,
		Parent = gui,
	})
	local holder = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = b })
	if rarity >= 4 then
		UIKit.glow(holder, { color = r.Color, size = 1.3, transparency = 0.45, position = UDim2.fromScale(0.5, 0.38) })
	end
	local art = artOf(ring, species)
	local img = UIKit.icon(art or "Creatures", { Size = UDim2.fromScale(1, 0.74), Parent = holder })
	if not art then
		img.ImageColor3 = r.Color:Lerp(Color3.new(1, 1, 1), 0.3)
	end
	UIKit.float(img, 4, 3, 1.6, math.random() * 6)
	UIKit.text({
		Size = UDim2.fromScale(1, 0.13),
		Position = UDim2.fromScale(0, 0.74),
		Text = name,
		TextColor3 = r.Color:Lerp(Color3.new(1, 1, 1), 0.2),
		Parent = holder,
	})
	UIKit.text({
		Size = UDim2.fromScale(1, 0.12),
		Position = UDim2.fromScale(0, 0.87),
		Text = "{Cash} " .. money(income) .. "/s",
		TextColor3 = UIKit.Money,
		Parent = holder,
	})
	creatures[m] = b
end

local function untrackCreature(m: Instance)
	local b = creatures[m :: Model]
	if b then
		b:Destroy()
		creatures[m :: Model] = nil
	end
end

CollectionService:GetInstanceAddedSignal("Creature"):Connect(trackCreature)
CollectionService:GetInstanceRemovedSignal("Creature"):Connect(untrackCreature)
Settings.Changed:Connect(function(key: string)
	if key == "HideOthers" or key == "NormalSize" then
		for _, m in ipairs(CollectionService:GetTagged("Creature")) do
			untrackCreature(m)
			task.spawn(trackCreature, m)
		end
	end
end)
for _, m in ipairs(CollectionService:GetTagged("Creature")) do
	task.spawn(trackCreature, m)
end
