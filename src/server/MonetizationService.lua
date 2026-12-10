-- Achats Robux (produits de développeur). Un seul ProcessReceipt pour tout le jeu :
-- chaque produit connu dans Config est relié ici à ce qu'il donne.
-- Foreuses (Config.Drills[i].ProductId), « Hatch now » (Config.Hatch.Skip[rareté]), potions,
-- paquets d'argent et offre du moment (Config.Shop). Les passes sont lus par BoostService.
-- Règle : jamais d'œufs ni de créatures contre des Robux.
-- 7 déc. : chaque achat ajoute son prix à d.stats.robux (classement MOST ROBUX SPENT, LeaderboardService).
-- Boosts de serveur (Config.Shop.ServerBoosts) : x2 pour tout le serveur pendant 10 min (BoostService.AddServer).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local GameService = require(script.Parent.GameService)
local HatchService = require(script.Parent.HatchService)
local MachineService = require(script.Parent.MachineService)
local BoostService = require(script.Parent.BoostService)
local GearService = require(script.Parent.GearService)

local MonetizationService = {}

-- ProductId -> fonction qui donne l'achat au joueur (renvoie true si c'est fait)
local HANDLERS: { [number]: (Player) -> boolean } = {}

-- Récompense d'une pub (canal AdReward) : boost gratuit au lieu de l'achat normal (RewardService)
MonetizationService.AdReward = nil :: ((Player) -> boolean)?

local function processReceipt(receipt): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local handler = HANDLERS[receipt.ProductId]
	local okChannel, fromAd = pcall(function()
		return receipt.ProductPurchaseChannel == Enum.ProductPurchaseChannel.AdReward
	end)
	if okChannel and fromAd then
		handler = MonetizationService.AdReward
	end
	-- Joueur parti ou partie pas encore chargée : Roblox redemandera plus tard
	local d = player and DataService.Get(player)
	if not player or not handler or not d then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- Achat déjà donné (Roblox le représente tant qu'on ne l'a pas confirmé) : on ne le donne pas deux fois
	d.receipts = d.receipts or {}
	local id = tostring(receipt.PurchaseId)
	if not table.find(d.receipts, id) then
		local ok, granted = pcall(handler, player)
		if not ok or not granted then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		table.insert(d.receipts, id)
		-- Robux vraiment payés (0 pour une récompense de pub) : classement des plus gros acheteurs
		local spent = tonumber(receipt.CurrencySpent) or 0
		if spent > 0 then
			d.stats.robux = (d.stats.robux or 0) + spent
		end
		while #d.receipts > Config.Session.Receipts do
			table.remove(d.receipts, 1)
		end
	end
	-- On sauvegarde tout de suite : un achat Robux ne doit jamais se perdre. Tant que la sauvegarde n'est
	-- pas écrite, on ne confirme pas : si le serveur tombe, Roblox représentera l'achat à la prochaine partie.
	local okSave, saved = pcall(DataService.Save, player)
	if not (okSave and saved) and not DataService.Sandbox(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function MonetizationService.Start()
	-- (3 déc. : foreuses et combinaisons ne se vendent plus en Robux)
	-- 10 déc. : les anciens passes sauf x2 Money et x2 Jetpack XP, achetés une fois et gardés dans la sauvegarde
	for _, pass in ipairs(Config.Shop.Passes) do
		if pass.ProductId then
			HANDLERS[pass.ProductId] = function(player)
				return BoostService.Unlock(player, pass.Key)
			end
		end
	end
	if Config.Gear.Shield.ProductId ~= 0 then
		HANDLERS[Config.Gear.Shield.ProductId] = GearService.GrantShield
	end
	-- Faire éclore tout de suite : du temps gagné, pas un œuf ni une créature. Un seul produit depuis le 1er déc.
	-- (Config.Hatch.SkipAll) ; les anciens produits par rareté finissent aussi une roche s'ils arrivent encore.
	for _, s in ipairs(Config.Hatch.Skip) do
		if s.ProductId ~= 0 then
			HANDLERS[s.ProductId] = function(player)
				return HatchService.SkipEgg(player)
			end
		end
	end
	if Config.Hatch.SkipAll.ProductId ~= 0 then
		HANDLERS[Config.Hatch.SkipAll.ProductId] = function(player)
			return HatchService.SkipEgg(player)
		end
	end
	-- (anciens « Finish now » de la machine à dérocher : plus rien à finir, Roblox redemandera plus tard)
	for _, s in ipairs(Config.Derock.Skip) do
		if s.ProductId ~= 0 then
			HANDLERS[s.ProductId] = function(player)
				return MachineService.FinishNow(player)
			end
		end
	end
	-- « 2X » de la fenêtre Welcome Back : l'argent gagné hors ligne une 2e fois
	if Config.Offline.Double.Id ~= 0 then
		HANDLERS[Config.Offline.Double.Id] = HatchService.DoubleOffline
	end
	local shop = Config.Shop
	local minutes = shop.PotionMinutes
	-- Potions : 15 min de bonus
	for _, potion in ipairs(shop.Potions) do
		if potion.Id ~= 0 then
			HANDLERS[potion.Id] = function(player)
				return BoostService.Add(player, potion.Key, minutes)
			end
		end
	end
	-- Paquets d'argent : montant selon l'anneau le plus loin débloqué
	local function giveMoney(player: Player, base: number): boolean
		local d = DataService.Get(player)
		if not d then
			return false
		end
		local amount = Config.MoneyPackAmount(base, d.ring)
		d.credits += amount
		GameService.Sync(player)
		return true
	end
	for _, pack in ipairs(shop.MoneyPacks) do
		if pack.Id ~= 0 then
			HANDLERS[pack.Id] = function(player)
				return giveMoney(player, pack.Base)
			end
		end
	end
	-- Boosts de serveur : x2 pour tout le monde, 10 min (le temps s'ajoute si le boost est déjà actif)
	for _, boost in ipairs(shop.ServerBoosts.List) do
		if boost.Id ~= 0 then
			HANDLERS[boost.Id] = function(player)
				return BoostService.AddServer(boost.Key, shop.ServerBoosts.Minutes, player)
			end
		end
	end
	-- Offre du moment : gros paquet d'argent + potions x2 Luck et x2 Money
	if shop.Featured.Id ~= 0 then
		HANDLERS[shop.Featured.Id] = function(player)
			if not giveMoney(player, shop.Featured.PackBase) then
				return false
			end
			local d = DataService.Get(player)
			if d then
				d.starterBought = true
				player:SetAttribute("StarterBought", true)
			end
			BoostService.Add(player, "Luck", minutes)
			BoostService.Add(player, "Money", minutes)
			return true
		end
	end
	MarketplaceService.ProcessReceipt = processReceipt
	-- Studio seulement : faire passer un reçu fictif par le vrai traitement (test des livraisons)
	if game:GetService("RunService"):IsStudio() then
		local bf = Instance.new("BindableFunction")
		bf.Name = "ReceiptDebug"
		bf.OnInvoke = function(player: Player, productId: number)
			return processReceipt({ PlayerId = player.UserId, ProductId = productId, PurchaseId = "debug" .. os.clock() })
		end
		bf.Parent = game:GetService("ServerStorage")
	end
end

return MonetizationService
