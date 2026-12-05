-- Combinaisons (Config.Suits) : 5 déc., plus rien à acheter ni de protection en plus (Config.Cold, Config.Oxygen).
-- Il reste l'apparence : à partir du palier 3 du jetpack (attribut JetTier, GameService.Sync), un casque et un
-- plastron sur l'avatar, visibles par tous, de plus en plus beaux (Config.SuitForJetTier).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SuitModel = require(ReplicatedStorage.Shared.SuitModel) -- casque et plastron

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
	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	if not character or not head or not torso then
		return
	end
	local old = character:FindFirstChild("EquippedSuit")
	if old then
		old:Destroy()
	end
	local tier = Config.SuitForJetTier((player:GetAttribute("JetTier") or 1) :: number)
	if tier <= 1 then
		return -- au début, c'est l'avatar tel quel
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

function SuitService.Start()
	local function added(player: Player)
		-- nouveau palier de jetpack : la combinaison change peut-être
		local worn = Config.SuitForJetTier((player:GetAttribute("JetTier") or 1) :: number)
		player:GetAttributeChangedSignal("JetTier"):Connect(function()
			local now = Config.SuitForJetTier((player:GetAttribute("JetTier") or 1) :: number)
			if now ~= worn then
				worn = now
				equip(player)
			end
		end)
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
end

return SuitService
