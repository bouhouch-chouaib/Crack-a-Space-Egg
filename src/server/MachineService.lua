-- Dépôt des roches dans la base, et améliorations de l'ancienne machine (Config.Machine).
-- 1er déc. : la machine à dérocher est retirée de la cour. Le joueur qui entre dans son enclos avec des roches
-- forées les y dépose aussitôt : chacune passe dans « ready » (à poser puis à couver, HatchService), avec le
-- tirage du Cœur chanceux (une créature de plus haut rang, parfois) qui se faisait à la machine.
-- Remotes.Machine (RemoteFunction) : ("buy", clé) -> { ok, error? } ; niveaux publiés en attributs Mach_<clé>.
-- (Les améliorations restent enregistrées ; elles changeront de place avec le nouveau cycle.)
-- 3 déc. : une petite planche INCUBATOR est posée au lancement sous le panneau de chaque base, sur ses poteaux
-- (l'autre côté de l'entrée est pris par la soufflerie) : elle ouvre la fenêtre des améliorations
-- (MachineUI.client), qui s'ouvrait depuis l'ancienne fenêtre BIGGER BASE. ShipShops.client la rend cliquable.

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

-- PANNEAU INCUBATOR ---------------------------------------------------------------------------------
local WOOD = Color3.fromRGB(166, 102, 60)
local WOOD_DARK = Color3.fromRGB(122, 74, 46)

local function plank(parent: Instance, name: string, role: string, color: Color3, size: Vector3, cf: CFrame): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Size = size
	p.CFrame = cf
	-- rôle et couleur d'origine pour les skins de base (shared/BaseSkin)
	p:SetAttribute("SkinRole", role)
	p:SetAttribute("SkinDefault", color)
	p.Parent = parent
	return p
end

-- Une planche sous celle du panneau de la base (tools/build-yard.lua), entre ses poteaux, avec un bouton orange dessiné
local function incubatorSign(base: Instance)
	local floor = base:FindFirstChild("Floor")
	local origin = base:GetAttribute("Origin")
	local F = if typeof(origin) == "CFrame" then origin elseif floor and floor:IsA("BasePart") then floor.CFrame else nil
	if not F or base:FindFirstChild("IncubatorSign") then
		return
	end
	local S = Config.Pen.Sign
	local at = F * CFrame.new(S.X, 0, S.Z)
	local sign = Instance.new("Model")
	sign.Name = "IncubatorSign"
	sign:SetAttribute("Window", "MachineUp")
	sign:SetAttribute("PadRadius", 2.5)
	local board = plank(sign, "SignBoard", "Main", WOOD, Vector3.new(7, 1.9, 0.5), at * CFrame.new(0, 1.75, 0.1))
	local sg = Instance.new("SurfaceGui")
	sg.Name = "Sign"
	sg.Face = Enum.NormalId.Back -- vers la cour
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0
	sg.Parent = board
	local button = Instance.new("Frame")
	button.Name = "Button"
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.fromScale(0.5, 0.5)
	button.Size = UDim2.fromScale(0.68, 0.78) -- entre les deux poteaux
	button.BackgroundColor3 = Color3.new(1, 1, 1)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.28, 0)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 5
	stroke.Color = Color3.fromRGB(80, 40, 14)
	stroke.Parent = button
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.fromRGB(255, 190, 80), Color3.fromRGB(240, 120, 30))
	gradient.Parent = button
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.06, 0.14)
	label.Size = UDim2.fromScale(0.88, 0.72)
	label.Text = "INCUBATOR"
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	local labelStroke = Instance.new("UIStroke")
	labelStroke.Thickness = 3.5
	labelStroke.Color = Color3.fromRGB(80, 40, 14)
	labelStroke.Parent = label
	label.Parent = button
	button.Parent = sg
	-- petite zone à droite de celle du panneau (qui achète l'agrandissement) : debout dessus, E (ou le bouton de
	-- l'écran) ouvre la fenêtre (ShipShops.client)
	local pad = plank(sign, "Pad", "None", WOOD, Vector3.new(4, 0.2, 4), at * CFrame.new(6.5, 0.1, 3.6))
	pad.Transparency = 1
	pad.CanCollide = false
	pad.CanQuery = false
	pad.CanTouch = false
	pad:SetAttribute("SkinRole", nil)
	sign.PrimaryPart = board
	sign.Parent = base
end

-- Ancien « Finish now » de la machine (produits Robux) : plus rien à finir, Roblox redemandera plus tard
function MachineService.FinishNow(_player: Player): boolean
	return false
end

function MachineService.Start()
	local bases = workspace:FindFirstChild("Ship") and workspace.Ship:FindFirstChild("Bases")
	for _, base in ipairs(if bases then bases:GetChildren() else {}) do
		incubatorSign(base)
	end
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
