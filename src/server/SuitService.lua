-- Combinaisons (Config.Suits) : on tient plus longtemps hors du couloir et on a plus d'oxygène (ColdService lit d.suit).
-- Achetées une par une, en $ ou en Robux (MonetizationService).
-- Porter une combinaison (à partir de la deuxième) met un casque et un plastron sur l'avatar, visibles par tous.
-- Remotes.BuySuit (RemoteEvent) : achète la combinaison suivante. Publié sur le joueur : Suit (palier, GameService.Sync).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local GameService = require(script.Parent.GameService)
local Tracking = require(script.Parent.Tracking)
local SuitModel = require(ReplicatedStorage.Shared.SuitModel) -- casque et plastron (aussi montrés dans l'atelier)

local Remotes = ReplicatedStorage.Remotes
local SuitService = {}

-- Le casque couvre la tête : les chapeaux et cheveux dépasseraient, on les cache
local function hideHeadwear(character: Model)
	for _, accessory in ipairs(character:GetChildren()) do
		if accessory:IsA("Accessory") then
			local handle = accessory:FindFirstChild("Handle") :: BasePart?
			local weld = handle and handle:FindFirstChild("AccessoryWeld") :: Weld?
			if handle and weld and (weld.Part0 and weld.Part0.Name == "Head" or weld.Part1 and weld.Part1.Name == "Head") then
				handle.Transparency = 1
			end
		end
	end
end

local function equip(player: Player)
	local d = DataService.Get(player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	if not d or not character or not head or not torso then
		return
	end
	local old = character:FindFirstChild("EquippedSuit")
	if old then
		old:Destroy()
	end
	local tier = math.clamp(d.suit or 1, 1, #Config.Suits)
	if tier <= 1 then
		return -- la combinaison de départ, c'est l'avatar tel quel
	end
	local model = Instance.new("Model")
	model.Name = "EquippedSuit"
	local s = Config.Suits[tier]
	SuitModel.Helmet(model, head, s, tier)
	SuitModel.Plate(model, torso, s, tier)
	model.Parent = character
	hideHeadwear(character)
end

-- Personnage neuf : on attend son apparence (taille de la tête, accessoires), sans jamais bloquer longtemps
local function onCharacter(player: Player, character: Model)
	local started = os.clock()
	while character.Parent and not player:HasAppearanceLoaded() and os.clock() - started < 4 do
		task.wait(0.1)
	end
	character:WaitForChild("Head", 5)
	if character.Parent then
		equip(player)
	end
	character.ChildAdded:Connect(function(child)
		if child:IsA("Accessory") then
			task.delay(0.3, function()
				if character:FindFirstChild("EquippedSuit") then
					hideHeadwear(character)
				end
			end)
		end
	end)
end

local function buy(player: Player)
	local d = DataService.Get(player)
	if not d then
		return
	end
	local tier = (d.suit or 1) + 1
	local nextSuit = Config.Suits[tier]
	if not nextSuit then
		return
	end
	if d.credits < nextSuit.Cost then
		GameService.Notice(player, "Not enough $", "warn")
		return
	end
	d.credits -= nextSuit.Cost
	d.suit = tier
	Tracking.Funnel(player, "Suits", tier, nextSuit.Name)
	GameService.Sync(player)
	equip(player)
end

-- Combinaison achetée en Robux (MonetizationService). On ne redescend jamais.
function SuitService.Grant(player: Player, tier: number): boolean
	local d = DataService.Get(player)
	if not d or not Config.Suits[tier] then
		return false
	end
	if tier > (d.suit or 1) then
		d.suit = tier
		Tracking.Funnel(player, "Suits", tier, Config.Suits[tier].Name)
		GameService.Sync(player)
		equip(player)
	end
	return true
end

function SuitService.Start()
	Remotes.BuySuit.OnServerEvent:Connect(buy)
	local function added(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(added)
	for _, player in ipairs(Players:GetPlayers()) do
		added(player)
	end
	-- la partie arrive souvent après le personnage
	DataService.Loaded:Connect(equip)
end

return SuitService
