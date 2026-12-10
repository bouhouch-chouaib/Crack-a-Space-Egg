-- La boucle de jeu côté serveur : forage, soute, casse des œufs, améliorations, anneaux.
-- Le serveur décide de tout ce qui rapporte : le client n'envoie que des intentions.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DrillSkin = require(ReplicatedStorage.Shared.DrillSkin)
local Format = require(ReplicatedStorage.Shared.Format)
local DataService = require(script.Parent.DataService)
local BeltService = require(script.Parent.BeltService)
local WorldBuilder = require(script.Parent.WorldBuilder)
local Tracking = require(script.Parent.Tracking)

local Remotes = ReplicatedStorage.Remotes

local GameService = {}

local rng = Random.new()
local lastDrill: { [Player]: number } = {}
local lastNotice: { [Player]: number } = {}

local function notice(player: Player, text: string, kind: string?)
	-- Pas plus d'un message par seconde pour ne pas noyer l'écran
	local now = os.clock()
	if lastNotice[player] and now - lastNotice[player] < 1 then
		return
	end
	lastNotice[player] = now
	Remotes.Notice:FireClient(player, text, kind or "info")
end

-- Recopie l'état utile dans les attributs du joueur (répliqués au client pour le HUD)
local function sync(player: Player)
	local d = DataService.Get(player)
	if not d then
		return
	end
	player:SetAttribute("Credits", d.credits)
	player:SetAttribute("Cargo", #d.cargo)
	player:SetAttribute("CargoMax", Config.CargoSlots())
	-- (1er déc. : plus de raretés des roches de la soute publiées : rien ne doit dire leur rareté avant la fin
	-- de l'incubation)
	player:SetAttribute("CargoRarities", nil)
	player:SetAttribute("ReadyEggs", #(d.ready or {}))
	-- Roches prêtes à poser (« 1:0,2:0 » = anneau, la rareté reste secrète), pour la barre (Hatchery.client)
	local ready = {}
	for _, egg in ipairs(d.ready or {}) do
		table.insert(ready, egg.ring .. ":0")
	end
	player:SetAttribute("ReadyList", table.concat(ready, ","))
	player:SetAttribute("Ring", d.ring)
	-- Starter Pack : fin de l'offre (3 jours après la première partie) et achat déjà fait
	player:SetAttribute("StarterEnds", (d.firstJoin or 0) + Config.Shop.Featured.Duration)
	player:SetAttribute("StarterBought", d.starterBought == true)
	-- Guide de la première minute (Guide.client) : étape atteinte, Config.Guide.Steps à la fin
	player:SetAttribute("GuideStep", d.guide or 0)
	for key in pairs(d.tips or {}) do
		player:SetAttribute("Tip_" .. key, true)
	end
	player:SetAttribute("Drill", d.drill)
	player:SetAttribute("Trail", d.trail or 0) -- traînée portée (monde complété dans l'Index, Trails.client)
	player:SetAttribute("TunnelTier", d.tunnel or 0)
	player:SetAttribute("Suit", d.suit or 1)
	player:SetAttribute("Shields", d.shields or 0)
	for key, level in pairs(d.machine or {}) do
		player:SetAttribute("Mach_" .. key, level)
	end
	-- Niveau du jetpack (HUD) et vitesses qui en découlent (Jetpack.client)
	local jl, jx, jn = Config.JetpackLevel(d.jetXP or 0)
	player:SetAttribute("JetLevel", jl)
	player:SetAttribute("JetXP", jx)
	player:SetAttribute("JetXPNeed", jn)
	-- « Speed » affichée à la place du niveau (18 nov.) : l'XP totale du jetpack ; c'est elle que
	-- les monstres demandent (Config.Monsters.Kinds[].Need)
	player:SetAttribute("JetSpeed", math.floor(d.jetXP or 0))
	player:SetAttribute("GroundSpeed", Config.GroundSpeed(jl))
	player:SetAttribute("AirSpeed", Config.AirSpeed(jl))
	-- palier du jetpack (modèle porté, jauge) : un changement rééquipe le joueur (Start)
	player:SetAttribute("JetTier", (Config.JetpackTier(jl)))
	for id in pairs(Config.Upgrades) do
		player:SetAttribute("Lvl_" .. id, d.levels[id])
	end
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		(ls:FindFirstChild("Credits") :: StringValue).Value = "$" .. Format.Short(d.credits)
	end
end
GameService.Sync = sync
GameService.Notice = notice
-- Quêtes du jour : les services signalent ce que fait le joueur (RewardService remplace cette fonction)
GameService.Quest = function(_player: Player, _kind: string, _amount: number?) end
-- Fin du tutoriel : RewardService remplace cette fonction
GameService.GuideDone = function(_player: Player) end
-- Première créature du tutoriel née (RewardService) : potion de chance et de quoi payer la soufflerie
GameService.GuideGift = function(_player: Player) end
-- Appelé à chaque coup de foreuse (posé par MonsterService) : (player, roche, anneau)
-- Œuf sorti d'un astéroïde : (joueur, roche, anneau). MonsterService y lance le monstre de l'anneau.
GameService.EggHook = nil :: ((Player, BasePart, number) -> ())?

local function root(player: Player): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function pick(weights: { number }): number
	local x = rng:NextNumber()
	local acc = 0
	local fallback = 1
	for i, w in ipairs(weights) do
		acc += w
		if w > 0 and fallback == 1 and weights[1] <= 0 then
			fallback = i -- premier œuf possible de l'anneau (anneaux 5-7 : pas de Common)
		end
		if x < acc then
			return i
		end
	end
	return fallback
end

-- Rareté d'un œuf, tirée au forage (ses veines brillent de cette couleur pendant le retour) : elle
-- dépend du type d'astéroïde (Config.RockTypes). La chance du joueur n'y change rien : elle joue sur les
-- mutations, à l'éclosion (HatchService).
local function rollRarity(ringIndex: number, rockType: number?): number
	return pick(Config.RockChances(ringIndex, rockType))
end

-- 10 déc. : jamais la même créature plus de MAX_SAME fois de suite au forage (frustrant) : si le tirage donne
-- encore la même, on retire au sort parmi les autres. d.streak = { ring, rarity, n } (le rang dans l'anneau est
-- l'espèce : R<anneau>_T<rang>).
local MAX_SAME = 2
local function noRepeat(d, ringIndex: number, rarity: number, rockType: number?): number
	local s = d.streak
	if type(s) == "table" and s.ring == ringIndex and s.rarity == rarity and (s.n or 0) >= MAX_SAME then
		local weights = table.clone(Config.RockChances(ringIndex, rockType))
		weights[rarity] = 0
		local total = 0
		for _, w in ipairs(weights) do
			total += w
		end
		if total > 0 then
			for i, w in ipairs(weights) do
				weights[i] = w / total
			end
			rarity = pick(weights)
		end
	end
	if type(s) == "table" and s.ring == ringIndex and s.rarity == rarity then
		s.n = (s.n or 0) + 1
	else
		d.streak = { ring = ringIndex, rarity = rarity, n = 1 }
	end
	return rarity
end

-- Rang que le tutoriel impose au prochain œuf foré (ou nil), dans l'anneau 1 :
--   le tout premier œuf du joueur est toujours Config.Guide.FirstRarity (Orbitoad, une Uncommon) ;
--   ensuite, tant que sa créature mutée du tutoriel n'est pas née (d.guideMut, HatchService), les œufs sont des
--   créatures courantes (rareté affichée au plus SecondMaxRarity) : la première à éclore sortira mutée.
local function tutorialDrop(d, ringIndex: number, rockType: number?): number?
	local G = Config.Guide
	if (d.guide or 0) >= G.Steps or ringIndex ~= 1 then
		return nil
	end
	local first = next(d.index) == nil and #d.ready == 0 and #d.cargo == 0
	for _, item in ipairs(d.base) do
		if item.kind == "egg" then
			first = false
		end
	end
	if first then
		return G.FirstRarity
	end
	if not d.guideMut then
		for _ = 1, 20 do
			local rarity = rollRarity(ringIndex, rockType)
			if Config.RarityOf(ringIndex, rarity) <= G.SecondMaxRarity then
				return rarity
			end
		end
		return 1
	end
	return nil
end

-- FORAGE ------------------------------------------------------------------

local function onDrill(player: Player, target: any, at: any)
	local d = DataService.Get(player)
	if not d or typeof(target) ~= "Instance" then
		return
	end
	local a = BeltService.Get(target)
	if not a then
		return
	end
	-- Cadence : un coup tous les DrillTick, avec un peu de marge pour la latence
	local now = os.clock()
	if lastDrill[player] and now - lastDrill[player] < Config.DrillTick * 0.6 then
		return
	end
	lastDrill[player] = now

	local hrp = root(player)
	if not hrp then
		return
	end
	local pos = BeltService.Position(a, workspace:GetServerTimeNow())
	-- Distance à la surface, au plus large de la roche (les formes allongées ne sont pas pénalisées).
	-- 5 déc. : il faut être posé dessus (centre du joueur à environ 3 studs de la surface, + DrillStand)
	local s = a.part.Size
	local reach = (hrp.Position - pos).Magnitude - math.max(s.X, s.Y, s.Z) / 2
	if reach > 3 + Config.DrillStand + Config.DrillSlack then
		return
	end
	-- État de forage pour l'animation chez tous les clients (le point d'impact n'est que visuel :
	-- on le ramène sur l'astéroïde s'il en est trop loin)
	local character = player.Character
	if character then
		local point = if typeof(at) == "Vector3" and (at - pos).Magnitude < a.part.Size.Magnitude then at else pos
		character:SetAttribute("DrillAt", point)
		character:SetAttribute("DrillingUntil", workspace:GetServerTimeNow() + Config.DrillTick * 2)
	end
	local max = Config.CargoSlots()
	local room = max - #d.cargo
	if room <= 0 then
		return -- pas de message : la roche dans les mains le montre (CarryService)
	end

	local damage = Config.DrillPower(d.drill) * Config.DrillTick
	local eggs, broken, progress = BeltService.Hit(a, player, damage, room)
	if eggs > 0 then
		GameService.Quest(player, "drill", eggs)
		-- un œuf volé : le monstre de l'anneau fonce sur le joueur (MonsterService)
		if GameService.EggHook then
			GameService.EggHook(player, a.part, a.ring)
		end
	end
	if broken then
		GameService.Quest(player, "break", 1)
	end
	local rarities = {}
	if eggs > 0 then
		for _ = 1, eggs do
			-- (pendant le tutoriel, ses œufs imposés passent avant)
			local rarity = tutorialDrop(d, a.ring, a.type) or noRepeat(d, a.ring, rollRarity(a.ring, a.type), a.type)
			-- rock : type de l'astéroïde d'origine, gardé jusqu'à l'éclosion (chance affichée, HatchService)
			table.insert(d.cargo, { ring = a.ring, rarity = rarity, rock = a.type })
			table.insert(rarities, 0) -- (les clients ne voient qu'une roche : rareté secrète)
		end
		-- tous les anneaux sont ouverts (on y va à ses risques) : d.ring retient le plus lointain
		-- où l'on a déjà sorti un œuf (onglets de l'Index, montant des paquets d'argent)
		if a.ring > d.ring then
			d.ring = a.ring
			notice(player, "{Star} FIRST EGG!", "good")
			Tracking.Funnel(player, "Rings", a.ring, Config.Rings[a.ring].Name)
		end
		sync(player)
	end
	-- reliques : tirage à part, une chance par œuf sorti (RelicService)
	if eggs > 0 and GameService.RelicHook then
		GameService.RelicHook(player, a.ring, eggs)
	end
	-- Coup visible par tous : nombres de dégâts, œufs qui jaillissent (avec leur rareté), casse.
	-- Les effets ne passent pas par la position du modèle (il défile) : on envoie la roche visée.
	-- eggLeft : vie restante de l'œuf en cours pour ce joueur (sa barre), eggHP : vie d'un œuf
	local eggHP = a.eggHP
	Remotes.DrillHit:FireAllClients(a.part, player, damage, rarities, broken, eggHP - progress, eggHP)
end

-- egg : { ring, rarity } ; les anciennes sauvegardes n'ont que l'anneau (rareté tirée maintenant)
GameService.RollRarity = function(_d, ringIndex: number): number
	return rollRarity(ringIndex, 1)
end

-- AMÉLIORATIONS ET ANNEAUX ---------------------------------------------------

local function buyUpgrade(player: Player, id: any)
	local d = DataService.Get(player)
	if not d or type(id) ~= "string" or not Config.Upgrades[id] then
		return
	end
	local level = d.levels[id]
	if level >= Config.Upgrades[id].Max then
		return
	end
	local cost = Config.UpgradeCost(id, level)
	if d.credits < cost then
		notice(player, "Not enough $", "warn")
		return
	end
	d.credits -= cost
	d.levels[id] = level + 1
	Tracking.Funnel(player, id, level + 1, ("%s %d"):format(id, level + 1))
	sync(player)
end

-- FOREUSE TENUE ----------------------------------------------------------------
-- Le modèle de la foreuse équipée est soudé au torse (visible par tous). Au repos il est
-- porté sur le dos ; l'animation de forage (côté client) le ramène devant, à deux mains.
local function equipDrill(player: Player)
	local d = DataService.Get(player)
	local character = player.Character
	if not d or not character then
		return
	end
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local drills = assets and assets:FindFirstChild("Drills")
	local def = Config.Drills[d.drill]
	-- (les dernières foreuses reprennent le modèle d'une autre, avec leurs couleurs : Config.Drills[n].Model, Skin)
	local template = drills and def and drills:FindFirstChild("Drill" .. (def.Model or d.drill)) :: Model?
	if not torso or not template then
		return
	end
	local old = character:FindFirstChild("EquippedDrill")
	if old then
		old:Destroy()
	end
	local model = template:Clone()
	model.Name = "EquippedDrill"
	model:SetAttribute("Tier", d.drill)
	model:ScaleTo(Config.DrillHold.Scale)
	DrillSkin.Apply(model, def.Skin, true)
	local body = model.PrimaryPart :: BasePart
	local handle = body:FindFirstChild("Handle") :: Attachment?
	local weld = Instance.new("Weld")
	weld.Name = "DrillWeld"
	weld.Part0 = torso
	weld.Part1 = body
	weld.C0 = Config.DrillHold.Carry
	weld.C1 = if handle then handle.CFrame else CFrame.new()
	weld.Parent = body
	model.Parent = character
end
GameService.EquipDrill = equipDrill

-- JETPACK PORTÉ ----------------------------------------------------------------------
-- Le modèle du palier (ReplicatedStorage.Assets.Jetpacks.JetN, sinon Assets.Jetpack) est soudé au
-- dos (visible par tous). Ses tuyères (attachements NozzleL / NozzleR) portent les flammes,
-- gérées par Jetpack.client.
local function equipJetpack(player: Player)
	local character = player.Character
	local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local _, tier = Config.JetpackTier((player:GetAttribute("JetLevel") or 1) :: number)
	local tiers = assets and assets:FindFirstChild("Jetpacks")
	local template = (tiers and tiers:FindFirstChild(tier.Model) or assets and assets:FindFirstChild("Jetpack")) :: Model?
	if not character or not torso or not template then
		return
	end
	local old = character:FindFirstChild("EquippedJetpack")
	if old then
		old:Destroy()
	end
	local model = template:Clone()
	model.Name = "EquippedJetpack"
	local handle = model.PrimaryPart :: BasePart
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end
	local weld = Instance.new("Weld")
	weld.Name = "JetpackWeld"
	weld.Part0 = torso
	weld.Part1 = handle
	-- au dos, plaque contre le torse, tuyères vers l'arrière et le bas
	weld.C0 = CFrame.new(0, 0.05, torso.Size.Z / 2 + handle.Size.Z * 0.42) * CFrame.Angles(0, math.pi, 0)
	-- modèles générés à l'envers (plaque de dos vers -Z) : on les retourne
	if template:GetAttribute("Flip") then
		weld.C1 = CFrame.Angles(0, math.pi, 0)
	end
	weld.Parent = handle
	model.Parent = character
end
GameService.EquipJetpack = equipJetpack

-- État du jetpack envoyé par le client (0 = éteint, 1 = poussée, 2 = vol plané), recopié sur le
-- personnage pour que tous les joueurs voient les flammes et la traînée
local lastJet: { [Player]: number } = {}
local function onJetState(player: Player, state: any)
	if type(state) ~= "number" or (state ~= 0 and state ~= 1 and state ~= 2) then
		return
	end
	local now = os.clock()
	if lastJet[player] and now - lastJet[player] < 0.05 then
		return
	end
	lastJet[player] = now
	local character = player.Character
	if character then
		character:SetAttribute("Jet", state)
	end
end

-- Foreuse suivante, payée en $ (en Robux : MonetizationService)
local function buyDrill(player: Player)
	local d = DataService.Get(player)
	if not d then
		return
	end
	local nextDrill = Config.Drills[d.drill + 1]
	if not nextDrill then
		return
	end
	if d.credits < nextDrill.Cost then
		notice(player, "Not enough $", "warn")
		return
	end
	d.credits -= nextDrill.Cost
	d.drill += 1
	Tracking.Funnel(player, "Drills", d.drill, nextDrill.Name)
	sync(player)
	equipDrill(player)
	notice(player, nextDrill.Name .. " equipped!", "good")
end

-- Donne une foreuse achetée en Robux (appelé par MonetizationService). On ne redescend jamais.
function GameService.GrantDrill(player: Player, tier: number): boolean
	local d = DataService.Get(player)
	if not d or not Config.Drills[tier] then
		return false
	end
	if tier > d.drill then
		d.drill = tier
		Tracking.Funnel(player, "Drills", tier, Config.Drills[tier].Name)
		sync(player)
		equipDrill(player)
		notice(player, Config.Drills[tier].Name .. " equipped!", "good")
	end
	return true
end

-- CHUTE DANS LE VIDE ---------------------------------------------------------

-- Tomber dans le Vide (5 déc.) : le joueur est remis sur le dernier astéroïde où il s'est posé et garde son
-- œuf (avant : mort, retour à la base, œuf perdu). Si cette roche a disparu, sur la plus proche de l'endroit
-- où elle était ; s'il ne s'est posé sur aucune roche depuis le vaisseau, au bout du quai.
-- Le carburant du jetpack (Config.Jetpack.Tiers) décide jusqu'où on peut aller sans tomber.
local lastRock: { [Player]: { a: any, pos: Vector3 } } = {}
Players.PlayerRemoving:Connect(function(player)
	lastRock[player] = nil
end)

-- Dans la boîte du vaisseau (attributs SafeMin / SafeMax de Ship, publiés par ColdService)
local function inShip(pos: Vector3): boolean
	local ship = workspace:FindFirstChild("Ship")
	local mn = ship and ship:GetAttribute("SafeMin")
	local mx = ship and ship:GetAttribute("SafeMax")
	if typeof(mn) ~= "Vector3" or typeof(mx) ~= "Vector3" then
		return false
	end
	return pos.X >= mn.X and pos.X <= mx.X and pos.Z >= mn.Z and pos.Z <= mx.Z
end

-- Retenir la roche où le joueur est posé (centre du joueur à quelques studs de sa surface)
local function noteRock(player: Player, hrp: BasePart)
	if inShip(hrp.Position) then
		lastRock[player] = nil
		return
	end
	local a, pos = BeltService.NearestAsteroid(hrp.Position, 150)
	if a and pos then
		local s = a.part.Size
		if (hrp.Position - pos).Magnitude - math.max(s.X, s.Y, s.Z) / 2 <= 8 then
			lastRock[player] = { a = a, pos = pos }
		end
	end
end

-- Remettre le joueur tombé sur sa dernière roche (ou la plus proche de là où elle était)
local function backOnRock(player: Player, character: Model): boolean
	local last = lastRock[player]
	if not last then
		return false
	end
	local a, pos = nil, nil
	if BeltService.Alive(last.a) then
		a, pos = last.a, BeltService.Position(last.a, workspace:GetServerTimeNow())
	else
		a, pos = BeltService.NearestAsteroid(last.pos, 400)
	end
	if not a or not pos then
		return false
	end
	character:SetPrimaryPartCFrame(CFrame.new(pos + Vector3.new(0, a.part.Size.Y / 2 + 4, 0)))
	return true
end

local function watchFalls()
	Players.RespawnTime = Config.Map.RespawnTime
	while true do
		task.wait(0.2)
		for _, player in ipairs(Players:GetPlayers()) do
			local hrp = root(player)
			local d = DataService.Get(player)
			local character = player.Character
			if hrp and hrp.Position.Y >= Config.Map.FallY then
				noteRock(player, hrp)
			end
			if hrp and d and character and hrp.Position.Y < Config.Map.FallY then
				hrp.AssemblyLinearVelocity = Vector3.zero
				local grace = BeltService.Grace[player]
				if grace and os.clock() < grace then
					-- Sa roche a cassé ou disparu sous lui : on le sauve, il garde ses œufs
					BeltService.Grace[player] = nil
					character:SetPrimaryPartCFrame(CFrame.new(0, 4, Config.Map.FrontZ - 6))
					notice(player, "{Lifebuoy} SAVED!", "info")
				elseif backOnRock(player, character) then
					-- 5 déc. : il garde son œuf ; seul le temps de la chute est perdu
					Tracking.Death(player, "Fall", d.cargo[1])
					notice(player, "{Lifebuoy} SAVED!", "info")
				elseif not character:GetAttribute("VoidDead") then
					local lost = #d.cargo
					Tracking.Death(player, "Void", d.cargo[1])
					d.cargo = {}
					sync(player)
					-- mort : le client montre la chute (VoidDead), puis réapparition à la base
					character:SetAttribute("VoidDead", true)
					local hum = character:FindFirstChildOfClass("Humanoid")
					hrp.Anchored = true
					if hum then
						hum.Health = 0
					end
					notice(player, if lost > 0
						then "{Warning} EGG LOST!"
						else "{Warning} YOU FELL!", "bad")
				end
			end
		end
	end
end

-- Points de service du pont (stands de Ship.Shops, tools/build-shops.lua) : STORE ouvre la boutique
-- Robux, ITEMS l'atelier des foreuses, SELL la vente des créatures (7 déc. : plus de machine à fusion)
local function bindShopPoint(point: BasePart)
	local pp = point:FindFirstChildOfClass("ProximityPrompt")
	if not pp then
		return
	end
	-- STORE, ITEMS et SELL s'ouvrent en marchant sur le tapis du stand (ShipShops.client) : pas d'invite
	if point.Name == "StorePoint" or point.Name == "ShopPoint" or point.Name == "SellPoint" then
		pp.Enabled = false
	end
	pp.Triggered:Connect(function(p)
		if point.Name == "StorePoint" then
			Remotes.OpenShop:FireClient(p, "Store")
		elseif point.Name == "ShopPoint" then
			Remotes.OpenShop:FireClient(p)
		elseif point.Name == "SellPoint" then
			-- comptoir de vente des créatures (CreaturesUI.client, mode vente)
			Remotes.OpenShop:FireClient(p, "Sell")
		end
	end)
end

function GameService.Start()
	Remotes.Drill.OnServerEvent:Connect(onDrill)
	-- Guide : le client dit quelle étape il a finie ; on garde la plus avancée (jamais de retour en arrière)
	-- ("tip", clé) : un tutoriel au bon moment a été montré ; ("skip") : le joueur passe le guide
	Remotes.Guide.OnServerEvent:Connect(function(player: Player, step: any, key: any)
		local d = DataService.Get(player)
		if not d then
			return
		end
		if step == "tip" then
			local known = type(key) == "string"
				and (Config.Guide.Tips[key] or string.match(key, "^drill%d%d?$") or string.match(key, "^tunnel%d%d?$") or string.match(key, "^suit%d%d?$"))
			if known and not d.tips[key] then
				d.tips[key] = true
				player:SetAttribute("Tip_" .. key, true)
				Tracking.Event(player, "Tip_" .. key)
			end
			return
		end
		if step == "skip" then
			if (d.guide or 0) < Config.Guide.Steps then
				Tracking.Event(player, ("GuideSkipped_%d"):format(d.guide or 0))
				d.guide = Config.Guide.Steps
				player:SetAttribute("GuideStep", d.guide)
			end
			return
		end
		if type(step) ~= "number" or step ~= step then
			return
		end
		step = math.clamp(math.floor(step), 0, Config.Guide.Steps)
		if step > (d.guide or 0) then
			for s = (d.guide or 0) + 1, step do
				Tracking.Onboarding(player, s + 1, Config.Guide.Names[s] or ("Step " .. s))
				Tracking.Event(player, ("GuideSeconds_%d"):format(s), math.clamp(os.time() - (d.firstJoin or os.time()), 0, 3600))
			end
			d.guide = step
			player:SetAttribute("GuideStep", step)
			-- première créature née : le cadeau (de quoi payer la soufflerie tout de suite), une seule fois
			if step >= 4 and not d.guideGift and ((d.stats.hatched or 0) >= 1 or (d.tunnel or 0) >= 1) then
				d.guideGift = true
				GameService.GuideGift(player)
			end
			-- tutoriel fini pour de bon (pas passé) : la récompense
			if step >= Config.Guide.Steps and not d.guideRewarded and (d.tunnel or 0) >= 1 and (d.drill or 1) >= Config.Guide.Drill then
				d.guideRewarded = true
				GameService.GuideDone(player)
			end
		end
	end)
	Remotes.JetState.OnServerEvent:Connect(onJetState)
	Remotes.BuyUpgrade.OnServerEvent:Connect(buyUpgrade)
	Remotes.BuyDrill.OnServerEvent:Connect(buyDrill)

	for _, point in ipairs(WorldBuilder.ShopPoints) do
		bindShopPoint(point)
	end

	DataService.Loaded:Connect(function(player: Player)
		local ls = Instance.new("Folder")
		ls.Name = "leaderstats"
		local credits = Instance.new("StringValue")
		credits.Name = "Credits"
		credits.Parent = ls
		ls.Parent = player
		local d = DataService.Get(player)
		if d and (d.firstJoin or 0) == 0 then
			d.firstJoin = os.time()
		end
		-- Guide : nouveau joueur = depuis le début ; ancien joueur qui a déjà des créatures = déjà fait
		if d and (d.guide or -1) < 0 then
			d.guide = if next(d.index) ~= nil then Config.Guide.Steps else 0
			if d.guide == 0 then
				Tracking.Onboarding(player, 1, "Join")
			end
		end
		sync(player)
		equipDrill(player)
		equipJetpack(player)
	end)
	Players.PlayerAdded:Connect(function(player)
		-- nouveau palier de jetpack : nouveau modèle sur le dos, et l'anneau qu'il permet d'atteindre
		local tierShown = nil :: number?
		player:GetAttributeChangedSignal("JetTier"):Connect(function()
			local tier = player:GetAttribute("JetTier") :: number?
			if tierShown and tier and tier > tierShown then
				equipJetpack(player)
				local t = Config.Jetpack.Tiers[tier]
				Tracking.Funnel(player, "JetpackTiers", tier, t.Name)
				notice(player, "{Jetpack} NEW JETPACK!", "good")
			end
			tierShown = tier
		end)
		player.CharacterAdded:Connect(function(character)
			-- Attend le torse (R15 ou R6) avant d'y souder la foreuse
			character:WaitForChild("HumanoidRootPart", 10)
			task.wait()
			sync(player)
			equipDrill(player)
			equipJetpack(player)
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastDrill[player] = nil
		lastNotice[player] = nil
		lastJet[player] = nil
	end)
	task.spawn(watchFalls)
	-- Studio seulement : mettre le jetpack d'un joueur à un niveau (tests des paliers)
	if game:GetService("RunService"):IsStudio() then
		local bf = Instance.new("BindableFunction")
		bf.Name = "JetDebug"
		bf.OnInvoke = function(player: Player, level: number)
			local d = DataService.Get(player)
			if not d then
				return "pas de données"
			end
			d.jetXP = Config.JetpackXPTotal(level)
			sync(player)
			return ("niveau %d, palier %s, carburant %.2f s, vitesse %.1f"):format(level, tostring(player:GetAttribute("JetTier")), Config.JetpackFuel(level), Config.AirSpeed(level))
		end
		bf.Parent = game:GetService("ServerStorage")
	end
end

return GameService
