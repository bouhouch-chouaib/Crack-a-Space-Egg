-- Dépôt des roches dans la base, et améliorations de l'ancienne machine (Config.Machine).
-- 1er déc. : la machine à dérocher est retirée de la cour. Le joueur qui entre dans son enclos avec des roches
-- forées les y dépose aussitôt : chacune passe dans « ready » (à poser puis à couver, HatchService), avec le
-- tirage du Cœur chanceux (une créature de plus haut rang, parfois) qui se faisait à la machine.
-- Remotes.Machine (RemoteFunction) : ("buy", clé) -> { ok, error? } ; niveaux publiés en attributs Mach_<clé>.
-- (Les améliorations restent enregistrées ; elles changeront de place avec le nouveau cycle.)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local DataService = require(script.Parent.DataService)
local Tracking = require(script.Parent.Tracking)
local GameService = require(script.Parent.GameService)
local Bases = require(script.Parent.Bases)

local Remotes = ReplicatedStorage.Remotes

local MachineService = {}

local rng = Random.new()
local ENTRANCE = 4 -- studs devant l'enclos qui comptent déjà comme « dedans » (le portail)

-- Publie les niveaux des améliorations (attributs Mach_<clé>, GameService.Sync)
function MachineService.Refresh(player: Player)
	if DataService.Get(player) then
		GameService.Sync(player)
	end
end

local function buy(player: Player, key: any)
	local d = DataService.Get(player)
	if not d then
		return { ok = false, error = "Loading your save..." }
	end
	local track = type(key) == "string" and Config.Machine.Tracks[key]
	if not track then
		return { ok = false, error = "Unknown upgrade" }
	end
	d.machine = d.machine or { Speed = 0, Luck = 0, Mutation = 0 }
	local level = d.machine[key] or 0
	if level >= Config.Machine.Max then
		return { ok = false, error = "Already maxed!" }
	end
	local cost = Config.MachineCost(key, level)
	if d.credits < cost then
		return { ok = false, error = ("You need $%s"):format(Format.Short(cost)) }
	end
	d.credits -= cost
	d.machine[key] = level + 1
	Tracking.Funnel(player, "Machine" .. key, level + 1, ("%s %d"):format(key, level + 1))
	MachineService.Refresh(player)
	return { ok = true }
end

-- Vrai si le joueur se tient dans son propre enclos
local function atHome(player: Player): boolean
	local base = Bases.Get(player)
	local floor = base and base:FindFirstChild("Floor")
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not floor or not floor:IsA("BasePart") or not hrp then
		return false
	end
	local p = floor.CFrame:PointToObjectSpace(hrp.Position)
	return math.abs(p.X) <= floor.Size.X / 2 and p.Z <= floor.Size.Z / 2 + ENTRANCE and p.Z >= -floor.Size.Z / 2 and p.Y < 14
end

-- Les roches de la soute passent dans « ready » (prêtes à poser dans la base)
local function deposit(player: Player, d)
	local levels = d.machine or {}
	for _, egg in ipairs(d.cargo) do
		local ring = if type(egg) == "table" then egg.ring or 1 else egg
		local rarity = if type(egg) == "table" and egg.rarity then egg.rarity else GameService.RollRarity(d, ring)
		-- Cœur chanceux : parfois une rareté de plus (si l'anneau en a une au-dessus)
		if Config.Eggs[ring][rarity + 1] and rng:NextNumber() < Config.MachineLuck(levels.Luck or 0) then
			rarity += 1
		end
		table.insert(d.ready, { ring = ring, rarity = rarity, rock = if type(egg) == "table" then egg.rock else nil })
	end
	d.cargo = {}
	GameService.Sync(player)
end

-- Ancien « Finish now » de la machine (produits Robux) : plus rien à finir, Roblox redemandera plus tard
function MachineService.FinishNow(_player: Player): boolean
	return false
end

function MachineService.Start()
	-- dépôt : plusieurs fois par seconde, les joueurs qui rapportent des roches et sont dans leur enclos
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.2 then
			return
		end
		acc = 0
		for _, player in ipairs(Players:GetPlayers()) do
			local d = DataService.Get(player)
			if d and #d.cargo > 0 and atHome(player) then
				deposit(player, d)
			end
		end
	end)
	Remotes.Machine.OnServerInvoke = function(player: Player, action: any, key: any)
		if action == "buy" then
			return buy(player, key)
		end
		return { ok = false, error = "Unknown action" }
	end
	DataService.Loaded:Connect(function(player: Player)
		local d = DataService.Get(player)
		if d and d.derocking then
			table.insert(d.cargo, 1, d.derocking)
			d.derocking = nil
		end
		MachineService.Refresh(player)
	end)
	-- Studio seulement : ("set", clé, niveau) ; renvoie les niveaux
	if game:GetService("RunService"):IsStudio() then
		local bf = Instance.new("BindableFunction")
		bf.Name = "MachineDebug"
		bf.OnInvoke = function(cmd: string, key: string, level: number)
			local player = Players:GetPlayers()[1]
			local d = player and DataService.Get(player)
			if not d then
				return "pas de partie"
			end
			if cmd == "set" then
				d.machine[key] = level
				MachineService.Refresh(player)
			elseif cmd == "cargo" then -- ("cargo", anneau, rareté) : un œuf dans la soute
				table.insert(d.cargo, { ring = key, rarity = level })
				GameService.Sync(player)
			end
			return ("Speed %d Luck %d Mutation %d, $%s"):format(d.machine.Speed or 0, d.machine.Luck or 0, d.machine.Mutation or 0, Format.Short(d.credits))
		end
		bf.Parent = game:GetService("ServerStorage")
	end
end

return MachineService
