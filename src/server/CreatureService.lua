-- Créatures du joueur hors éclosion : sac (rangement), cadenas et vente au Trading Post.
-- Deux endroits : la base (d.base, objets kind = "pet" posés) et le sac (d.inventory, 100 places).
-- Tout passe par Remotes.Creatures (RemoteFunction) : (action, données) -> résultat + liste à jour.
--   list                     -> { base, bag, max }
--   store(id)                base -> sac
--   send(id)                 sac -> base (première place libre)
--   lock(id)                 cadenas : ni vendue ni fusionnée
--   sell({ids})              vend, rapporte Config.PetPrice (de partout : menu déroulant Inventory.client)
--   selldupes()              garde le meilleur exemplaire de chaque espèce et stade, vend le reste
-- Le stand SELL ouvre la fenêtre en mode vente (Remotes.OpenCreatures).
-- (7 déc. : la machine à fusion et l'action fuse sont retirées du jeu ; le stade des créatures reste lu.)
-- Règle : on ne vend ni n'achète de créature contre des Robux.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local DataService = require(script.Parent.DataService)
local GameService = require(script.Parent.GameService)
local HatchService = require(script.Parent.HatchService)

local Remotes = ReplicatedStorage.Remotes
local C = Config.PetRules

local CreatureService = {}

-- Ce que le client a besoin de savoir sur une créature
local function view(item, where: string)
	return {
		id = item.id,
		ring = item.ring,
		rarity = item.rarity,
		name = Config.PetName(item),
		species = item.name,
		stage = item.stage or 1,
		size = item.size,
		mut = item.mut,
		odds = item.odds,
		weight = item.weight,
		income = item.income,
		price = Config.PetPrice(item),
		locked = item.locked == true,
		where = where,
	}
end

local function list(d)
	local base, bag = {}, {}
	for _, item in ipairs(d.base) do
		if item.kind == "pet" then
			table.insert(base, view(item, "base"))
		end
	end
	for _, item in ipairs(d.inventory) do
		table.insert(bag, view(item, "bag"))
	end
	return { base = base, bag = bag, max = C.InventoryMax }
end

-- Trouve une créature (base ou sac) : objet, endroit, index
local function find(d, id: any): (any?, string?, number?)
	if type(id) ~= "string" then
		return nil
	end
	for i, item in ipairs(d.base) do
		if item.kind == "pet" and item.id == id then
			return item, "base", i
		end
	end
	for i, item in ipairs(d.inventory) do
		if item.id == id then
			return item, "bag", i
		end
	end
	return nil
end

-- Retire une créature de là où elle est
local function take(player: Player, d, id: string): any?
	local item, where, i = find(d, id)
	if not item then
		return nil
	end
	if where == "base" then
		return HatchService.TakePet(player, id)
	end
	table.remove(d.inventory, i :: number)
	return item
end

local function sellItems(player: Player, d, ids: { any }): (number, number)
	local total, count = 0, 0
	for _, id in ipairs(ids) do
		local item = find(d, id)
		if item and not item.locked then
			local price = Config.PetPrice(item)
			if take(player, d, id) then
				total += price
				count += 1
			end
		end
	end
	if total > 0 then
		d.credits += total
		GameService.Sync(player)
	end
	return total, count
end

local ACTIONS = {}

-- INDEX : créatures déjà eues dans la base (les autres restent des silhouettes) -----------------

-- Les créatures possédées aujourd'hui (base et sac) comptent aussi (anciennes sauvegardes)
local function markSeen(d)
	d.seen = d.seen or {}
	for _, item in ipairs(d.base) do
		if item.kind == "pet" then
			d.seen[item.ring .. ":" .. item.rarity] = true
		end
	end
	for _, item in ipairs(d.inventory) do
		d.seen[item.ring .. ":" .. item.rarity] = true
	end
end

local function ringComplete(d, ring: number): boolean
	local species = Config.Creatures[ring]
	for slot = 1, #species do
		if not d.seen[ring .. ":" .. Config.CreatureRarity(ring, slot)] then
			return false
		end
	end
	return true
end

function ACTIONS.index(_player, d)
	markSeen(d)
	local seen, claimed = {}, {}
	for key in pairs(d.seen) do
		table.insert(seen, key)
	end
	for ring in pairs(d.indexClaimed or {}) do
		-- « all » : la traînée finale (toutes les créatures de tous les mondes), sous son numéro Config.FinalTrail.Id
		local n = if ring == "all" then Config.FinalTrail.Id else tonumber(ring)
		if n then
			table.insert(claimed, n)
		end
	end
	return true, nil, { seen = seen, claimed = claimed, trail = d.trail or 0 }
end

function ACTIONS.claim(player, d, ring)
	markSeen(d)
	d.indexClaimed = d.indexClaimed or {}
	-- (7 déc.) traînée finale : toutes les créatures de tous les mondes ; +20 % de chance (BoostService.LuckMult)
	if ring == Config.FinalTrail.Id then
		if d.indexClaimed.all then
			return false, "Already claimed"
		end
		for r in ipairs(Config.Rings) do
			if Config.Creatures[r] and not ringComplete(d, r) then
				return false, "Find them all!"
			end
		end
		d.indexClaimed.all = true
		d.trail = ring
		GameService.Sync(player)
		return ACTIONS.index(player, d)
	end
	if type(ring) ~= "number" or not Config.Creatures[ring] then
		return false, "Unknown ring"
	end
	if d.indexClaimed[tostring(ring)] then
		return false, "Already claimed"
	end
	if not ringComplete(d, ring) then
		return false, "Find all 6!"
	end
	d.indexClaimed[tostring(ring)] = true -- clé texte : la sauvegarde refuse les tableaux à trous
	-- (2 déc.) plus de $ : la traînée du monde, équipée tout de suite, et son bonus permanent (Config.IndexBonus,
	-- compté par BoostService à partir de d.indexClaimed)
	d.trail = ring
	GameService.Sync(player)
	return ACTIONS.index(player, d)
end

-- Choisir sa traînée parmi celles des mondes complétés ; 0 (ou celle déjà portée) = l'enlever
function ACTIONS.trail(player, d, ring)
	if type(ring) ~= "number" then
		return false, "Unknown trail"
	end
	if ring == 0 or d.trail == ring then
		d.trail = 0
	elseif
		(Config.Trails[ring] and (d.indexClaimed or {})[tostring(ring)])
		or (ring == Config.FinalTrail.Id and (d.indexClaimed or {}).all) -- traînée finale
	then
		d.trail = ring
	else
		return false, "Find all 6!"
	end
	GameService.Sync(player)
	return ACTIONS.index(player, d)
end

function ACTIONS.list(_player, _d)
	return true
end

function ACTIONS.store(player, d, id)
	local item, where = find(d, id)
	if not item or where ~= "base" then
		return false, "Not in base"
	end
	if #d.inventory >= C.InventoryMax then
		return false, "Bag full!"
	end
	local pet = HatchService.TakePet(player, id)
	if not pet then
		return false, "Not in base"
	end
	pet.x, pet.z = nil, nil
	table.insert(d.inventory, pet)
	return true
end

function ACTIONS.send(player, d, id)
	local item, where, i = find(d, id)
	if not item or where ~= "bag" then
		return false, "Not in bag"
	end
	table.remove(d.inventory, i :: number)
	if not HatchService.PlacePet(player, item) then
		table.insert(d.inventory, i :: number, item)
		return false, "Base full!"
	end
	return true
end

function ACTIONS.lock(_player, d, id)
	local item = find(d, id)
	if not item then
		return false, "Not found"
	end
	item.locked = not item.locked
	return true
end

function ACTIONS.sell(player, d, ids)
	if type(ids) ~= "table" then
		return false, "Nothing selected"
	end
	local total, count = sellItems(player, d, ids)
	if count == 0 then
		return false, "Nothing to sell"
	end
	return true, nil, { sold = count, total = total }
end

function ACTIONS.selldupes(player, d)
	-- meilleur exemplaire de chaque espèce et stade : on le garde
	local best = {}
	local all = {}
	for _, item in ipairs(d.base) do
		if item.kind == "pet" then
			table.insert(all, item)
		end
	end
	for _, item in ipairs(d.inventory) do
		table.insert(all, item)
	end
	for _, item in ipairs(all) do
		local key = ("%d:%d:%d"):format(item.ring, item.rarity, item.stage or 1)
		if not best[key] or (item.income or 0) > (best[key].income or 0) then
			best[key] = item
		end
	end
	local ids = {}
	for _, item in ipairs(all) do
		local key = ("%d:%d:%d"):format(item.ring, item.rarity, item.stage or 1)
		if best[key] ~= item and not item.locked then
			table.insert(ids, item.id)
		end
	end
	return ACTIONS.sell(player, d, ids)
end

local busy: { [Player]: boolean } = {}

local function invoke(player: Player, action: any, arg: any)
	local fn = type(action) == "string" and ACTIONS[action]
	local d = DataService.Get(player)
	if not fn or not d then
		return { ok = false, error = "Not ready" }
	end
	if busy[player] then
		return { ok = false, error = "Wait a moment" }
	end
	busy[player] = true
	d.inventory = d.inventory or {}
	local ran, ok, err, extra = pcall(fn, player, d, arg)
	busy[player] = nil
	if not ran then
		warn("[Creatures] " .. tostring(ok))
		return { ok = false, error = "Something went wrong", list = list(d) }
	end
	if not ok and err then
		GameService.Notice(player, err, "warn")
	end
	return { ok = ok == true, error = err, extra = extra, list = list(d) }
end

function CreatureService.Start()
	Remotes.Creatures.OnServerInvoke = invoke
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
	-- Studio seulement : mettre des créatures dans le sac ({ {anneau, rareté, stade, nombre, mutation} })
	if game:GetService("RunService"):IsStudio() then
		local bf = Instance.new("BindableFunction")
		bf.Name = "CreatureDebug"
		bf.OnInvoke = function(player: Player, specs)
			local d = DataService.Get(player)
			if not d then
				return "pas de partie"
			end
			d.inventory = d.inventory or {}
			for _, e in ipairs(specs) do
				for _ = 1, e[4] or 1 do
					local c = Config.CreatureFor(e[1], e[2])
					local item = {
						kind = "pet",
						id = ("%d%05d"):format(os.time(), math.random(0, 99999)),
						ring = e[1],
						rarity = e[2],
						name = c and c.Name or "?",
						stage = e[3] or 1,
						size = math.floor(math.random(80, 120)) / 100,
						weight = 1,
						mut = e[5],
					}
					item.income = Config.PetIncome(item)
					table.insert(d.inventory, item)
				end
			end
			return ("sac %d, base %d, $%s"):format(#d.inventory, #d.base, Format.Short(d.credits))
		end
		bf.Parent = game:GetService("ServerStorage")
	end
end

return CreatureService
