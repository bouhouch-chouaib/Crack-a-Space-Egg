-- Bonus achetés en Robux : passes (définitifs) et potions (15 min, cumulables dans le temps).
-- Les autres services demandent ici leurs multiplicateurs ; rien n'est vendu qui donne des œufs
-- ou des créatures.
-- Publié sur le joueur (pour l'affichage) :
--   Pass_<Clé> = true            passe possédé (Config.Shop.Passes)
--   Boost_<Clé> = os.time() fin  potion active (Config.Shop.Potions)

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local SHOP = Config.Shop
local FX = SHOP.PassEffects

local BoostService = {}

local owned: { [Player]: { [string]: boolean } } = {}

-- PASSES ------------------------------------------------------------------------------

function BoostService.HasPass(player: Player, key: string): boolean
	local o = owned[player]
	return o ~= nil and o[key] == true
end

local function setPass(player: Player, key: string)
	owned[player] = owned[player] or {}
	owned[player][key] = true
	player:SetAttribute("Pass_" .. key, true)
	if key == "BaseSlots" then
		player:SetAttribute("BaseSlots", BoostService.BaseSlots(player))
	end
end

local function loadPasses(player: Player)
	owned[player] = owned[player] or {}
	for _, pass in ipairs(SHOP.Passes) do
		if pass.Id ~= 0 then
			-- mode testeur : tous les passes comptent comme achetés
			local ok, has = true, Config.Testers.Everyone
			if not has then
				ok, has = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.Id)
			end
			if ok and has then
				setPass(player, pass.Key)
			end
		end
	end
end

-- POTIONS -----------------------------------------------------------------------------

local function boostEnd(player: Player, key: string): number
	local d = DataService.Get(player)
	return if d and d.boosts then (d.boosts[key] or 0) else 0
end

function BoostService.Active(player: Player, key: string): boolean
	return boostEnd(player, key) > os.time()
end

-- Ajoute des minutes à une potion (si elle est déjà active, le temps s'ajoute à la fin)
function BoostService.Add(player: Player, key: string, minutes: number): boolean
	local d = DataService.Get(player)
	if not d then
		return false
	end
	d.boosts = d.boosts or {}
	local from = math.max(os.time(), d.boosts[key] or 0)
	d.boosts[key] = from + minutes * 60
	player:SetAttribute("Boost_" .. key, d.boosts[key])
	return true
end

local function publishBoosts(player: Player)
	local d = DataService.Get(player)
	if not d or not d.boosts then
		return
	end
	local now = os.time()
	for key, t in pairs(d.boosts) do
		if t > now then
			player:SetAttribute("Boost_" .. key, t)
		else
			d.boosts[key] = nil
			player:SetAttribute("Boost_" .. key, nil)
		end
	end
end

-- MULTIPLICATEURS ---------------------------------------------------------------------

-- Revenus des créatures. permanent = true : sans la potion (revenu hors ligne, HatchService)
function BoostService.IncomeMult(player: Player, permanent: boolean?): number
	local m = 1
	if BoostService.HasPass(player, "Money2x") then
		m *= FX.Money2x
	end
	if BoostService.HasPass(player, "VIP") then
		m *= FX.VIP
	end
	if not permanent and BoostService.Active(player, "Money") then
		m *= 2
	end
	-- reliques trouvées : +5 % chacune, pour toujours (Config.Relics)
	local d = DataService.Get(player)
	-- mondes complétés dans l'Index : leurs bonus d'argent (Config.IndexBonus)
	return m * Config.RelicMult(d and d.relicsFound, "Money") * (1 + Config.IndexBonusTotal(d and d.indexClaimed, "Money"))
end

-- Chance des œufs rares (multiplie celle de la foreuse, Config.DrillLuck), à partir de la sauvegarde du joueur
function BoostService.LuckMult(d): number
	local t = d and d.boosts and d.boosts.Luck
	local m = if t and t > os.time() then 2 else 1
	-- mondes complétés dans l'Index : leurs bonus de chance (Config.IndexBonus)
	local index = Config.IndexBonusTotal(d and d.indexClaimed, "Luck")
	-- membre du groupe Roblox du jeu : +10 % (RewardService)
	local group = if d and d.inGroup then Config.Rewards.GroupLuck else 0
	return m * (1 + index + group)
end

-- XP du jetpack (soufflerie et vol)
function BoostService.JetXPMult(player: Player): number
	local m = 1
	if BoostService.HasPass(player, "JetXP2x") then
		m *= FX.JetXP2x
	end
	if BoostService.Active(player, "JetXP") then
		m *= 2
	end
	-- reliques trouvées : +5 % chacune, pour toujours (Config.Relics)
	local d = DataService.Get(player)
	return m * Config.RelicMult(d and d.relicsFound, "XP") * (1 + Config.IndexBonusTotal(d and d.indexClaimed, "JetXP"))
end

-- Durée d'éclosion
function BoostService.HatchTimeMult(player: Player): number
	return if BoostService.HasPass(player, "FastHatch") then FX.FastHatch else 1
end

-- Emplacements de la base
function BoostService.BaseSlots(player: Player): number
	-- places de départ + niveau de l'enclos (PenService) + passe
	local d = DataService.Get(player)
	return Config.Hatch.Slots + Config.PenLevel(d and d.pen).Slots + (if BoostService.HasPass(player, "BaseSlots") then FX.BaseSlots else 0)
end

function BoostService.Start()
	Players.PlayerAdded:Connect(function(player)
		task.spawn(loadPasses, player)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(loadPasses, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
	end)
	DataService.Loaded:Connect(function(player: Player)
		publishBoosts(player)
	end)
	-- achat d'un passe pendant la partie
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		for _, pass in ipairs(SHOP.Passes) do
			if pass.Id == passId then
				setPass(player, pass.Key)
			end
		end
	end)
	-- Studio seulement : point d'accès de test (donner une potion ou un passe, lire l'état)
	if RunService:IsStudio() then
		local bf = Instance.new("BindableFunction")
		bf.Name = "BoostDebug"
		bf.OnInvoke = function(cmd: string, player: Player, key: string?)
			if cmd == "potion" and key then
				BoostService.Add(player, key, Config.Shop.PotionMinutes)
			elseif cmd == "pass" and key then
				setPass(player, key)
			end
			return ("income x%.2f luck x%.2f jetXP x%.2f hatch x%.1f slots %d"):format(
				BoostService.IncomeMult(player), BoostService.LuckMult(DataService.Get(player)),
				BoostService.JetXPMult(player), BoostService.HatchTimeMult(player), BoostService.BaseSlots(player))
		end
		bf.Parent = ServerStorage
	end
	-- les potions expirent : on retire l'attribut
	task.spawn(function()
		while true do
			task.wait(5)
			for _, player in ipairs(Players:GetPlayers()) do
				publishBoosts(player)
			end
		end
	end)
end

return BoostService
