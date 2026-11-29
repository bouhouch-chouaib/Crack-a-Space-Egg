-- Éclosion dans la base (docs/Mecaniques.md §7).
-- 1. L'œuf dérroché atterrit dans les mains du joueur (modèle « HeldEgg » soudé au torse) ;
--    il le pose où il veut sur le sol de sa base (Remotes.PlaceEgg). S'il en a plusieurs,
--    le suivant arrive dans ses mains dès que le premier est posé.
-- 2. L'œuf (vrai modèle, animé par Eggs.client) incube : HatchAt = fin, en temps Unix (le temps
--    passe aussi hors ligne). Le client affiche le compte à rebours (Hatchery.client).
-- 3. Quand il est prêt, le propriétaire appuie sur « Hatch » : l'œuf tremble et éclate,
--    la créature de l'anneau et de la rareté naît à sa place (Remotes.Hatched pour les effets).
-- 4. Chaque créature rapporte des $ chaque seconde (Config.CreatureIncome).
-- 5. Pendant l'incubation, le propriétaire peut payer des Robux pour faire éclore tout de suite
--    (bouton « Hatch now », un produit par rareté : Config.Hatch.Skip, reçu dans MonetizationService).
-- Les positions sont gardées dans le repère du sol de la base : tout se reconstruit au retour du joueur,
-- même s'il obtient une autre base.

local CollectionService = game:GetService("CollectionService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Mutation = require(ReplicatedStorage.Shared.Mutation)
local DataService = require(script.Parent.DataService)
local AnnounceService = require(script.Parent.AnnounceService)
local GameService = require(script.Parent.GameService)
local Bases = require(script.Parent.Bases)
local BoostService = require(script.Parent.BoostService)
local Tracking = require(script.Parent.Tracking)

local Remotes = ReplicatedStorage.Remotes
local H = Config.Hatch

local HatchService = {}
-- Appelé au chargement d'une partie, juste avant de reposer les œufs et créatures (branché par PenService)
HatchService.BeforeBuild = nil :: ((Player) -> ())?

local rng = Random.new()
local models: { [Player]: { [string]: Model } } = {}
local remainder: { [Player]: number } = {}
local held: { [Player]: Model } = {}
local readyCount: { [Player]: number } = {}
local pendingSkip: { [Player]: string } = {}
local nextId = 0

local function floorOf(base: Model): BasePart?
	return base:FindFirstChild("Floor") :: BasePart?
end

local function folderOf(base: Model): Folder
	local f = base:FindFirstChild("Hatchery") :: Folder?
	if not f then
		local nf = Instance.new("Folder")
		nf.Name = "Hatchery"
		nf.Parent = base
		f = nf
	end
	return f :: Folder
end

-- Point du sol (x, z dans le repère du sol) en coordonnées du monde, à la surface
local function surface(floor: BasePart, x: number, z: number): CFrame
	local top = floor.CFrame * CFrame.new(x, floor.Size.Y / 2, z)
	return CFrame.new(top.Position) * (floor.CFrame - floor.CFrame.Position)
end

local function totalIncome(d): number
	local sum = 0
	for _, item in ipairs(d.base) do
		if item.kind == "pet" then
			sum += item.income or 0
		end
	end
	return sum
end

local function syncBase(player: Player)
	local d = DataService.Get(player)
	if not d then
		return
	end
	player:SetAttribute("BaseUsed", #d.base)
	player:SetAttribute("BaseSlots", BoostService.BaseSlots(player))
	player:SetAttribute("Income", totalIncome(d) * BoostService.IncomeMult(player))
	GameService.Sync(player)
end

-- MODÈLES DANS LA BASE --------------------------------------------------------------

-- Œuf en incubation : le vrai modèle, réduit à la taille de la base, avec le bouton « Hatch »
local function buildEgg(player: Player, floor: BasePart, item): Model?
	local eggs = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("Eggs")
	local template = eggs and eggs:FindFirstChild(("R%d_T%d"):format(item.ring, item.rarity))
	if not template then
		warn("[Hatch] Modèle d'œuf absent", item.ring, item.rarity)
		return nil
	end
	local m = template:Clone() :: Model
	local h = H.EggHeight[item.rarity] or 3
	local body = (m:GetAttribute("BodyHeight") or 1) :: number
	m:ScaleTo(m:GetScale() * h / body)
	m:SetAttribute("BodyHeight", h)
	-- Les effets du modèle étaient réglés pour sa grande taille : on les ramène à la taille posée
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BillboardGui") and d.Name == "Rays" then
			d.Size = UDim2.fromScale(h * 1.9, h * 1.9)
		elseif d:IsA("ParticleEmitter") and d.Name == "Aura" then
			d.Size =
				NumberSequence.new({ NumberSequenceKeypoint.new(0, h * 0.9), NumberSequenceKeypoint.new(1, h * 1.3) })
		elseif d:IsA("ParticleEmitter") and d.Name == "Sparkles" then
			d.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.3, 0.35 + item.rarity * 0.06),
				NumberSequenceKeypoint.new(1, 0),
			})
		end
	end
	local yaw = CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), 0)
	m:PivotTo(surface(floor, item.x, item.z) * CFrame.new(0, h / 2 + 0.6, 0) * yaw)
	m.Name = "Egg_" .. item.id
	m:SetAttribute("Owner", player.UserId)
	m:SetAttribute("ItemId", item.id)
	m:SetAttribute("HatchAt", item.hatchAt)
	m:SetAttribute("HatchTime", item.hatchTotal or H.Time[item.rarity] or 60)
	m:SetAttribute("EggName", Config.EggName(item.ring, item.rarity))
	CollectionService:AddTag(m, "Incubating")
	local core = m.PrimaryPart :: BasePart
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HatchPrompt"
	prompt.ActionText = "Hatch!"
	prompt.ObjectText = Config.EggName(item.ring, item.rarity)
	-- F (et pas E) : la machine à dérocher, juste à côté, utilise déjà E
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 10 + h
	prompt.RequiresLineOfSight = false
	prompt.Enabled = os.time() >= item.hatchAt
	prompt.Parent = core
	prompt.Triggered:Connect(function(who)
		HatchService.Hatch(who, item.id)
	end)
	-- Faire éclore tout de suite (Robux) : visible seulement pendant l'incubation
	local skip = Config.Hatch.Skip[item.rarity]
	if skip then
		local sp = Instance.new("ProximityPrompt")
		sp.Name = "SkipPrompt"
		sp.ActionText = "Hatch now"
		sp.ObjectText = "R$ " .. skip.Price
		sp.KeyboardKeyCode = Enum.KeyCode.R
		sp.GamepadKeyCode = Enum.KeyCode.ButtonX
		sp.HoldDuration = 0
		sp.MaxActivationDistance = 10 + h
		sp.RequiresLineOfSight = false
		sp.Enabled = os.time() < item.hatchAt
		sp.Parent = core
		sp.Triggered:Connect(function(who)
			if who.UserId ~= player.UserId then
				return
			end
			if skip.ProductId == 0 then
				GameService.Notice(who, "Coming soon!", "info")
				return
			end
			pendingSkip[who] = item.id
			MarketplaceService:PromptProductPurchase(who, skip.ProductId)
		end)
	end
	m.Parent = folderOf(floor.Parent :: Model)
	return m
end

-- Créature : socle invisible (repère de sa place) + son modèle 3D en briques (Assets.Creatures.R<anneau>_T<rareté>),
-- à la taille de sa rareté et de son tirage. Le modèle s'appelle « Body » : chaque client le fait se
-- promener autour du socle et l'anime (Creatures.client). Sans modèle 3D : un centre invisible, et le
-- client affiche la carte de la créature (image, nom, $/s).
-- fresh : elle vient d'éclore. Le disque de lumière de sa rareté s'éteint alors en fondu (sinon on ne le
-- voit pas : il ne reste pas comme une flaque sous la créature)
local function buildPet(player: Player, floor: BasePart, item, fresh: boolean?): Model
	local m = Instance.new("Model")
	m.Name = "Pet_" .. item.id
	local r = Config.Rarities[item.rarity] or Config.Rarities[1]
	local at = surface(floor, item.x, item.z)
	local pad = Instance.new("Part")
	pad.Name = "Pad"
	pad.Shape = Enum.PartType.Cylinder
	local foot = (H.PetHeight[item.rarity] or 3.5) * (item.size or 1) * 0.55 -- disque sous la créature, à sa taille
	pad.Size = Vector3.new(0.2, foot, foot)
	pad.CFrame = at * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.pi / 2)
	pad.Color = r.Color
	pad.Material = Enum.Material.Neon
	pad.Transparency = if fresh then 0.55 else 1
	pad.Anchored = true
	pad.CanCollide = false
	pad.CanTouch = false
	pad.CanQuery = false
	pad.Parent = m
	if fresh then
		TweenService:Create(
			pad,
			TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 1.2),
			{ Transparency = 1 }
		):Play()
	end
	local creatures = ReplicatedStorage:FindFirstChild("Assets")
		and ReplicatedStorage.Assets:FindFirstChild("Creatures")
	local template = creatures and creatures:FindFirstChild(("R%d_T%d"):format(item.ring, item.rarity)) :: Model?
	if template then
		local body = template:Clone()
		body.Name = "Body"
		local stage = Config.PetRules.Stages[item.stage or 1] or Config.PetRules.Stages[1]
		local h = (H.PetHeight[item.rarity] or 3.5) * (item.size or 1) * stage.Scale
		body:ScaleTo(body:GetScale() * h / ((body:GetAttribute("Height") or 1) :: number))
		body:SetAttribute("Height", h)
		-- créature mutée : tout son corps prend la matière et la couleur de la mutation, avec sa lumière,
		-- ses étincelles et ses éclats en étoile (shared/Mutation)
		local mut = Config.Mutation(item.mut)
		if mut then
			Mutation.Apply(body, mut.Key)
			Mutation.Effects(body, mut.Key, h)
		end
		if fresh then
			-- elle jaillit de l'œuf (Creatures.client)
			m:SetAttribute("BornAt", workspace:GetServerTimeNow())
		end
		-- Il regarde vers le centre de la base, un peu de travers
		local toCenter = floor.CFrame:PointToObjectSpace(floor.Position) - Vector3.new(item.x, 0, item.z)
		local yaw = math.atan2(-toCenter.X, -toCenter.Z) + rng:NextNumber(-0.6, 0.6)
		body:PivotTo(at * CFrame.Angles(0, yaw, 0))
		body.Parent = m
		m.PrimaryPart = body.PrimaryPart
		m:SetAttribute("Has3D", true)
	else
		local core = Instance.new("Part")
		core.Name = "Core"
		core.Size = Vector3.one
		core.Transparency = 1
		core.Anchored = true
		core.CanCollide = false
		core.CanQuery = false
		core.CanTouch = false
		core.CFrame = at * CFrame.new(0, 2.6, 0)
		core.Parent = m
		m.PrimaryPart = core
	end
	m:SetAttribute("Owner", player.UserId)
	m:SetAttribute("ItemId", item.id)
	m:SetAttribute("Ring", item.ring)
	m:SetAttribute("Rarity", item.rarity)
	m:SetAttribute("Creature", Config.PetName(item)) -- nom affiché (taille et stade compris)
	m:SetAttribute("Species", item.name) -- espèce seule (mouvements, image)
	m:SetAttribute("Stage", item.stage or 1) -- stade (le guide repère 3 créatures à fusionner)
	m:SetAttribute("Size", item.size)
	m:SetAttribute("Mutation", item.mut)
	m:SetAttribute("Income", item.income)
	CollectionService:AddTag(m, "Creature")
	m.Parent = folderOf(floor.Parent :: Model)
	return m
end

local function build(player: Player, item, fresh: boolean?)
	local base = Bases.Get(player)
	local floor = base and floorOf(base)
	if not floor then
		return
	end
	models[player] = models[player] or {}
	local old = models[player][item.id]
	if old then
		old:Destroy()
	end
	local m = if item.kind == "egg" then buildEgg(player, floor, item) else buildPet(player, floor, item, fresh)
	if m then
		models[player][item.id] = m
	end
end

-- Sortir une créature de la base (rangée dans le sac, vendue ou fusionnée) : renvoie la créature
function HatchService.TakePet(player: Player, id: string): any?
	local d = DataService.Get(player)
	if not d then
		return nil
	end
	for i, item in ipairs(d.base) do
		if item.id == id and item.kind == "pet" then
			table.remove(d.base, i)
			local m = models[player] and models[player][id]
			if m then
				m:Destroy()
				models[player][id] = nil
			end
			syncBase(player)
			return item
		end
	end
	return nil
end

-- Poser une créature dans la base, à la première place libre (en partant de l'entrée)
function HatchService.PlacePet(player: Player, item): boolean
	local d = DataService.Get(player)
	local base = Bases.Get(player)
	local floor = base and floorOf(base)
	if not d or not base or not floor then
		return false
	end
	if #d.base >= BoostService.BaseSlots(player) then
		return false
	end
	local hx, hz = floor.Size.X / 2, floor.Size.Z / 2
	local best
	for z = hz, -hz, -1.5 do
		for x = 0, hx, 1.5 do
			for _, sx in ipairs(if x == 0 then { 0 } else { x, -x }) do
				if HatchService.CanPlace(base, d, sx, z, item.rarity) then
					best = Vector2.new(sx, z)
					break
				end
			end
			if best then
				break
			end
		end
		if best then
			break
		end
	end
	if not best then
		return false
	end
	item.kind = "pet"
	item.x, item.z = best.X, best.Y
	table.insert(d.base, item)
	build(player, item)
	syncBase(player)
	return true
end

local function clear(player: Player)
	for _, m in pairs(models[player] or {}) do
		m:Destroy()
	end
	models[player] = nil
end

-- Repose tous les œufs et créatures de la base (le sol vient de changer : enclos agrandi, PenService)
function HatchService.Rebuild(player: Player)
	local d = DataService.Get(player)
	if not d then
		return
	end
	clear(player)
	for _, item in ipairs(d.base or {}) do
		build(player, item)
	end
	syncBase(player)
end

-- POSER UN ŒUF ------------------------------------------------------------------------

-- Une place est libre si elle est sur le sol (loin des murs), loin de la machine, du point
-- d'apparition et des autres objets posés
function HatchService.CanPlace(base: Model, d, x: number, z: number, rarity: number): (boolean, string?)
	local floor = floorOf(base)
	if not floor then
		return false, "No floor"
	end
	local foot = H.Footprint[rarity] or 3
	-- la clôture est basse : une géante peut la dépasser un peu (moitié de sa place)
	local hx, hz = floor.Size.X / 2 - H.Margin - foot * 0.5, floor.Size.Z / 2 - H.Margin - foot * 0.5
	if math.abs(x) > hx or math.abs(z) > hz then
		return false, "Too close!"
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
	for _, item in ipairs(d.base) do
		if Vector2.new(item.x - x, item.z - z).Magnitude < foot + (H.Footprint[item.rarity] or 3) then
			return false, "Too close!"
		end
	end
	return true, nil
end

local function placeEgg(player: Player, ring: any, rarity: any, x: any, z: any)
	if type(ring) ~= "number" or type(rarity) ~= "number" or type(x) ~= "number" or type(z) ~= "number" then
		return
	end
	if x ~= x or z ~= z then
		return -- NaN
	end
	local d = DataService.Get(player)
	local base = Bases.Get(player)
	if not d or not base then
		return
	end
	local slots = BoostService.BaseSlots(player)
	if #d.base >= slots then
		GameService.Notice(player, "{Home} BASE FULL!", "warn")
		Tracking.Event(player, "BaseFull")
		return
	end
	local index = nil
	for i, egg in ipairs(d.ready) do
		if egg.ring == ring and egg.rarity == rarity then
			index = i
			break
		end
	end
	if not index then
		return
	end
	local ok, why = HatchService.CanPlace(base, d, x, z, rarity)
	if not ok then
		GameService.Notice(player, why or "Not here!", "warn")
		return
	end
	local rock = d.ready[index].rock -- type de l'astéroïde d'origine (chance affichée à l'éclosion)
	table.remove(d.ready, index)
	nextId += 1
	-- le tout premier œuf du joueur éclot en quelques secondes
	local first = next(d.index) == nil and #d.base == 0
	local total = if first then H.FirstTime else math.ceil((H.Time[rarity] or 60) * BoostService.HatchTimeMult(player))
	-- pendant le tutoriel, on n'attend jamais longtemps : il refait la boucle deux fois de suite
	if (d.guide or 0) < Config.Guide.Steps then
		total = math.min(total, Config.Guide.EggTime)
	end
	local item = {
		kind = "egg",
		id = ("%d%03d"):format(os.time(), nextId % 1000),
		ring = ring,
		rarity = rarity,
		rock = rock,
		x = x,
		z = z,
		hatchAt = os.time() + total,
		hatchTotal = total,
	}
	table.insert(d.base, item)
	build(player, item)
	GameService.Quest(player, "place", 1)
	readyCount[player] = #d.ready
	syncBase(player)
	HatchService.UpdateHeld(player)
end

-- ÉCLOSION ------------------------------------------------------------------------------

function HatchService.Hatch(player: Player, id: string)
	local d = DataService.Get(player)
	if not d then
		return
	end
	local item = nil
	for _, it in ipairs(d.base) do
		if it.id == id then
			item = it
			break
		end
	end
	local m = models[player] and models[player][id]
	if not item or item.kind ~= "egg" or not m then
		-- L'œuf d'un autre joueur
		if not item then
			GameService.Notice(player, "Not your egg", "warn")
		end
		return
	end
	if os.time() < item.hatchAt then
		GameService.Notice(player, "Not ready yet!", "info")
		return
	end
	-- La créature est décidée tout de suite (pas de double éclosion possible)
	local c = Config.CreatureFor(item.ring, item.rarity)
	-- tutoriel : la toute première est la créature rare imposée (moment « wow ») ; ensuite, normale à Giant
	local special = if next(d.index) ~= nil then nil
		elseif (d.guide or 0) < Config.Guide.Steps and item.rarity == Config.Guide.FirstRarity then "wow"
		else "first"
	-- mutations (de matière et de taille) : la chance du joueur (scanner, potion, Index, groupe) et le rayon de
	-- la machine les favorisent ; jamais sur la toute première créature (le tutoriel reste simple)
	local luck = Config.Luck(d.levels.Scanner) * BoostService.LuckMult(d) * Config.MachineMutation((d.machine or {}).Mutation or 0)
	local size = if special then H.FirstSize else Config.RollPetSize(rng, luck)
	item.kind = "pet"
	item.name = c.Name
	item.size = math.floor(size * 100 + 0.5) / 100
	item.weight = math.floor(rng:NextNumber(c.Weight[1], c.Weight[2]) * 10 + 0.5) / 10
	item.mut = if special then nil else Config.RollMutation(rng, luck)
	item.income = Config.PetIncome(item)
	-- « 1 in N » montré pendant l'éclosion : la vraie chance d'obtenir exactement cette créature
	local p = Config.HatchOdds(item.ring, item.rarity, item.rock, item.size, item.mut, luck)
	item.odds = if p > 0 then math.max(1, math.floor(1 / p + 0.5)) else nil
	item.rock = nil
	item.hatchAt = nil
	GameService.Quest(player, "hatch", 1)
	local key = item.ring .. ":" .. item.rarity
	-- nouvelle espèce dans l'Index : petite récompense en $ (donnée quand elle sort de l'œuf)
	local newSpecies = (d.index[key] or 0) == 0
	d.index[key] = (d.index[key] or 0) + 1
	-- progression : 1re, 3e, 5e, 10e, 25e, 50e, 100e éclosion
	local hatched = 0
	for _, n in pairs(d.index) do
		hatched += n
	end
	for i, n in ipairs({ 1, 3, 5, 10, 25, 50, 100 }) do
		if hatched == n then
			Tracking.Funnel(player, "Hatches", i, ("%d hatched"):format(n))
		end
	end
	d.seen = d.seen or {}
	d.seen[key] = true -- l'Index la montre (plus de silhouette)
	d.stats.best = math.max(d.stats.best, item.rarity)
	d.stats.hatched = (d.stats.hatched or 0) + 1 -- classement EGGS HATCHED
	-- L'œuf tremble et se fissure chez tous les clients, puis éclate
	local prompt = m:FindFirstChild("HatchPrompt", true) :: ProximityPrompt?
	if prompt then
		prompt.Enabled = false
	end
	-- Charge plus longue et plus spectaculaire avec la rareté (et encore plus pour une mutation ou une grande
	-- taille) ; l'œuf grossit jusqu'à la taille de la créature à naître (HatchFx sur les clients)
	local dur = Config.HatchBurst(item.rarity, item.size, item.mut)
	local petHeight = (H.PetHeight[item.rarity] or 3.5) * item.size
	local eggHeight = (m:GetAttribute("BodyHeight") or 3) :: number
	m:SetAttribute("Rarity", item.rarity)
	m:SetAttribute("HatchDuration", dur)
	m:SetAttribute("HatchGrow", math.max(H.MinGrow, petHeight * H.Grow / eggHeight))
	m:SetAttribute("HatchOdds", item.odds)
	-- chance du joueur à cet instant : au-dessus de Config.Hatch.Lightning.From, des éclairs tombent sur l'œuf
	m:SetAttribute("HatchLuck", if special then nil else math.floor(luck * 100 + 0.5) / 100)
	m:SetAttribute("Hatching", workspace:GetServerTimeNow())
	local pos = m:GetPivot().Position
	task.delay(dur, function()
		if models[player] and models[player][id] == m then
			m:Destroy()
			models[player][id] = nil
		end
		if player.Parent then
			build(player, item, true)
			syncBase(player)
			Remotes.Hatched:FireAllClients(player, pos, item.ring, item.rarity, item.name, item.income, item.size, special, item.mut, item.odds)
			AnnounceService.Creature(player, item)
			if newSpecies then
				-- laisse le temps de voir la créature sortir avant le message
				task.delay(1.5, function()
					local dd = DataService.Get(player)
					if not dd or not player.Parent then
						return
					end
					-- la créature surprise du tutoriel : petite prime, sinon le tube et la foreuse ne comptent plus
					local reward = if special == "wow" then Config.IndexReward.NewMin else math.max(Config.IndexReward.NewMin, math.floor(item.income * Config.IndexReward.NewSeconds))
					dd.credits += reward
					GameService.Sync(player)
				end)
			end
		end
	end)
end

-- ŒUF DANS LES MAINS --------------------------------------------------------------------

-- Copie de l'œuf soudée devant le torse (visible par tous ; Hatchery.client lève les bras)
local function makeHeld(character: Model, ring: number, rarity: number): Model?
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	local eggs = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("Eggs")
	local template = eggs and eggs:FindFirstChild(("R%d_T%d"):format(ring, rarity)) :: Model?
	if not torso or not template then
		return nil
	end
	local m = template:Clone()
	CollectionService:RemoveTag(m, "Egg")
	local h = H.HeldHeight[rarity] or 2
	m:ScaleTo(m:GetScale() * h / ((m:GetAttribute("BodyHeight") or 1) :: number))
	m:SetAttribute("BodyHeight", h)
	local core = m.PrimaryPart :: BasePart
	local offset = CFrame.new(0, 0.15, -(1.0 + h * 0.35))
	m:PivotTo(torso.CFrame * offset)
	for _, d in ipairs(m:GetDescendants()) do
		if (d:IsA("ParticleEmitter") and d.Name ~= "Sparkles") or d:IsA("BillboardGui") then
			d:Destroy()
		elseif d:IsA("ParticleEmitter") then
			d.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.3, 0.3),
				NumberSequenceKeypoint.new(1, 0),
			})
		elseif d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			if d ~= core then
				local w = Instance.new("WeldConstraint")
				w.Part0 = core
				w.Part1 = d
				w.Parent = d
			end
		end
	end
	local weld = Instance.new("Weld")
	weld.Name = "HoldWeld"
	weld.Part0 = torso
	weld.Part1 = core
	weld.C0 = offset
	weld.Parent = core
	m.Name = "HeldEgg"
	m:SetAttribute("Key", ring .. ":" .. rarity)
	m.Parent = character
	return m
end

-- L'œuf à tenir : le premier œuf dérroché, s'il reste une place dans la base
function HatchService.UpdateHeld(player: Player)
	local d = DataService.Get(player)
	local character = player.Character
	local want = nil
	if d and #d.ready > 0 then
		if #d.base < BoostService.BaseSlots(player) then
			want = d.ready[1]
		end
	end
	local key = if want then want.ring .. ":" .. want.rarity else nil
	player:SetAttribute("HeldEgg", key)
	player:SetAttribute("WaitingEggs", if d then math.max(0, #d.ready - (if key then 1 else 0)) else 0)
	local cur = held[player]
	if cur and cur.Parent and character and cur:IsDescendantOf(character) and cur:GetAttribute("Key") == key then
		return
	end
	if cur then
		cur:Destroy()
		held[player] = nil
	end
	if want and character then
		held[player] = makeHeld(character, want.ring, want.rarity)
	end
end

-- Un nouvel œuf sort de la machine : il apparaît dans les mains quand l'œuf révélé y arrive
local function onReadyChanged(player: Player)
	local d = DataService.Get(player)
	local n = if d then #d.ready else 0
	local before = readyCount[player] or 0
	readyCount[player] = n
	if n > before then
		task.delay(H.HandDelay, HatchService.UpdateHeld, player)
	else
		HatchService.UpdateHeld(player)
	end
end

-- ACCÉLÉRER L'ÉCLOSION (Robux) --------------------------------------------------------------

-- Appelé par MonetizationService quand l'achat est payé : l'œuf visé (ou, à défaut, l'œuf de cette
-- rareté qui a le plus longtemps à attendre) devient prêt tout de suite. Renvoie false si aucun œuf
-- ne peut le recevoir (Roblox redemandera plus tard).
function HatchService.SkipEgg(player: Player, rarity: number): boolean
	local d = DataService.Get(player)
	if not d then
		return false
	end
	local now = os.time()
	local target = nil
	for _, item in ipairs(d.base) do
		if item.kind == "egg" and item.id == pendingSkip[player] and item.hatchAt > now then
			target = item
		end
	end
	if not target then
		for _, item in ipairs(d.base) do
			if
				item.kind == "egg"
				and item.rarity == rarity
				and item.hatchAt > now
				and (not target or item.hatchAt > target.hatchAt)
			then
				target = item
			end
		end
	end
	if not target then
		return false
	end
	pendingSkip[player] = nil
	target.hatchAt = now
	local m = models[player] and models[player][target.id]
	if m then
		m:SetAttribute("HatchAt", now)
	end
	return true
end

-- REVENUS --------------------------------------------------------------------------------

local function payIncome()
	for _, player in ipairs(Players:GetPlayers()) do
		local d = DataService.Get(player)
		if d and d.base then
			local inc = totalIncome(d) * BoostService.IncomeMult(player)
			-- revenu affiché à jour (passe ou potion achetés, potion terminée)
			if player:GetAttribute("Income") ~= inc then
				player:SetAttribute("Income", inc)
			end
			if inc > 0 then
				-- Les $ sont entiers : on garde les fractions pour la seconde suivante
				local total = (remainder[player] or 0) + inc
				local whole = math.floor(total)
				remainder[player] = total - whole
				if whole > 0 then
					d.credits += whole
					GameService.Sync(player)
					GameService.Quest(player, "income", whole)
				end
			end
		end
	end
end

-- REVENU HORS LIGNE (Config.Offline) ----------------------------------------------------------------
-- À l'arrivée, le temps passé hors ligne (depuis la dernière sauvegarde) est mis de côté dans la partie
-- (d.offlineDue) : si le joueur repart avant le paiement, rien n'est perdu. Il est payé quelques
-- secondes plus tard, quand les passes sont chargés : Rate × revenu des créatures de la base, sans les
-- potions. Publié sur le joueur : OfflineEarned ($) et OfflineSeconds, affichés par Offers.client.
local OFFLINE_DELAY = 4

local function bankOffline(d)
	local O = Config.Offline
	local last = d.lastSeen or 0
	if last > 0 then
		local away = os.time() - last
		if away >= O.MinSeconds then
			d.offlineDue = math.min((d.offlineDue or 0) + away, O.MaxHours * 3600)
		end
	end
	d.lastSeen = os.time()
end

local function payOffline(player: Player)
	local d = DataService.Get(player)
	local seconds = d and d.offlineDue or 0
	if not d or seconds <= 0 then
		return
	end
	d.offlineDue = 0
	local amount = math.floor(totalIncome(d) * BoostService.IncomeMult(player, true) * Config.Offline.Rate * seconds)
	if amount <= 0 then
		return
	end
	d.credits += amount
	GameService.Sync(player)
	player:SetAttribute("OfflineSeconds", seconds)
	-- réserve pleine : le joueur a été absent plus longtemps que ce que les créatures peuvent garder
	player:SetAttribute("OfflineFull", seconds >= Config.Offline.MaxHours * 3600)
	player:SetAttribute("OfflineEarned", amount)
end

-- Œufs prêts : on active le bouton « Hatch »
local function refreshPrompts()
	local now = os.time()
	for player, list in pairs(models) do
		local d = DataService.Get(player)
		if d then
			for _, item in ipairs(d.base) do
				local m = list[item.id]
				if item.kind == "egg" and m and now >= item.hatchAt and not m:GetAttribute("Hatching") then
					local prompt = m:FindFirstChild("HatchPrompt", true) :: ProximityPrompt?
					if prompt and not prompt.Enabled then
						prompt.Enabled = true
					end
					local sp = m:FindFirstChild("SkipPrompt", true) :: ProximityPrompt?
					if sp and sp.Enabled then
						sp.Enabled = false
					end
				end
			end
		end
	end
end

function HatchService.Start()
	Remotes.PlaceEgg.OnServerEvent:Connect(placeEgg)
	DataService.Loaded:Connect(function(player: Player)
		local d = DataService.Get(player)
		if not d then
			return
		end
		d.base = d.base or {}
		bankOffline(d)
		task.delay(OFFLINE_DELAY, payOffline, player)
		-- Attendre la base (attribuée à l'arrivée du joueur)
		for _ = 1, 50 do
			if Bases.Get(player) then
				break
			end
			task.wait(0.1)
		end
		-- l'enclos prend d'abord la taille de son niveau (PenService) : les positions sont dans le repère du sol
		if HatchService.BeforeBuild then
			HatchService.BeforeBuild(player)
		end
		for _, item in ipairs(d.base) do
			if item.kind == "pet" then
				item.income = Config.PetIncome(item)
			end
			build(player, item)
		end
		-- Studio seulement : œufs de test. S'il existe un StringValue « TestEggs » dans ServerStorage (texte
		-- « anneau:rareté », plusieurs séparés par des virgules, ex. « 1:6, 5:7 »), ils sont posés dans la base,
		-- prêts à éclore, à chaque partie de test (pour voir la cinématique des œufs rares sans forer). Rien de
		-- tel dans le jeu publié ; supprimer la valeur pour retrouver une partie de test normale.
		if RunService:IsStudio() then
			local test = game:GetService("ServerStorage"):FindFirstChild("TestEggs")
			if test and test:IsA("StringValue") then
				local spots = { { 8, 5 }, { -8, 5 }, { 0, -7 }, { 8, -7 }, { -8, -7 } }
				local n = 0
				for ring, rarity in string.gmatch(test.Value, "(%d+):(%d+)") do
					n += 1
					local spot = spots[n]
					if not spot then
						break
					end
					local r, t = tonumber(ring) or 1, tonumber(rarity) or 1
					table.insert(d.ready, { ring = r, rarity = t, rock = 3 })
					placeEgg(player, r, t, spot[1], spot[2])
				end
				for _, item in ipairs(d.base) do
					if item.kind == "egg" then
						item.hatchAt = os.time()
						local m = models[player] and models[player][item.id]
						if m then
							m:SetAttribute("HatchAt", item.hatchAt)
						end
					end
				end
			end
		end
		syncBase(player)
		readyCount[player] = #d.ready
		HatchService.UpdateHeld(player)
		player:GetAttributeChangedSignal("ReadyList"):Connect(function()
			onReadyChanged(player)
		end)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("UpperTorso", 5)
			HatchService.UpdateHeld(player)
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		clear(player)
		remainder[player] = nil
		held[player] = nil
		readyCount[player] = nil
		pendingSkip[player] = nil
	end)
	-- Studio seulement : point d'accès de test (donner des œufs prêts, finir les incubations, lire l'état)
	if RunService:IsStudio() then
		local debug = Instance.new("BindableFunction")
		debug.Name = "HatchDebug"
		debug.OnInvoke = function(cmd: string, arg: any)
			local player = Players:GetPlayers()[1]
			local d = player and DataService.Get(player)
			if not d then
				return "pas de partie chargée"
			end
			if cmd == "give" then
				for _, e in ipairs(arg) do
					-- e[3] : type d'astéroïde d'origine (sinon celui qui donne surtout cette rareté), pour la chance affichée
					local rock = e[3] or math.clamp(math.ceil((e[2] - 1) / 2), 1, 3)
					table.insert(d.ready, { ring = e[1], rarity = e[2], rock = rock })
				end
			elseif cmd == "hatchall" then
				for _, item in ipairs(d.base) do
					if item.kind == "egg" then
						HatchService.Hatch(player, item.id)
					end
				end
			elseif cmd == "offline" then -- ("offline", secondes) : comme si le joueur revenait après ce temps
				d.offlineDue = arg
				payOffline(player)
			elseif cmd == "skip" then
				return tostring(HatchService.SkipEgg(player, arg))
			elseif cmd == "finish" then
				for _, item in ipairs(d.base) do
					if item.kind == "egg" then
						item.hatchAt = os.time()
						local m = models[player] and models[player][item.id]
						if m then
							m:SetAttribute("HatchAt", item.hatchAt)
						end
					end
				end
			end
			syncBase(player)
			local parts = {}
			for _, item in ipairs(d.base) do
				table.insert(
					parts,
					("%s %d:%d (%.1f,%.1f)%s"):format(
						item.kind,
						item.ring,
						item.rarity,
						item.x,
						item.z,
						if item.name then " " .. item.name .. " $" .. item.income .. "/s" else ""
					)
				)
			end
			return ("credits=%d ready=%d base=[%s]"):format(d.credits, #d.ready, table.concat(parts, "; "))
		end
		debug.Parent = game:GetService("ServerStorage")
	end
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 1 then
			acc -= 1
			payIncome()
			refreshPrompts()
		end
	end)
end

return HatchService
