-- Traînées des mondes (Config.Trails, 2 déc.) : un joueur qui a trouvé les 6 créatures d'un monde (Index) gagne
-- sa traînée, un ruban de lumière aux couleurs du monde qui le suit quand il court ou vole. Tous les joueurs la
-- voient : l'attribut Trail du joueur (numéro du monde, 0 = aucune) est publié par le serveur (GameService).
-- Le ruban est tendu entre deux points dans le dos du personnage ; il s'élargit et s'allonge d'un monde à
-- l'autre (Config.Trail), et un filet blanc court au milieu à partir du monde CoreFrom.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local T = Config.Trail
local FOLDER = "WorldTrail"

local function ribbon(parent: Instance, half: number, life: number, color: ColorSequence, from: number): Trail
	local a0 = Instance.new("Attachment")
	a0.Name = "Top"
	a0.Position = Vector3.new(0, half, 0.55)
	a0.Parent = parent
	local a1 = Instance.new("Attachment")
	a1.Name = "Bottom"
	a1.Position = Vector3.new(0, -half, 0.55)
	a1.Parent = parent
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = color
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, from), NumberSequenceKeypoint.new(0.7, 0.6), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.15) })
	trail.Lifetime = life
	trail.MinLength = 0.1
	trail.LightEmission = 0.6
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Parent = parent
	return trail
end

local function apply(player: Player)
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		return
	end
	local old = hrp:FindFirstChild(FOLDER)
	if old then
		old:Destroy()
	end
	local ring = player:GetAttribute("Trail")
	local def = if type(ring) == "number" then Config.TrailDef(ring) else nil
	if not def or type(ring) ~= "number" then
		return
	end
	-- tout tient dans un point d'attache du personnage : le détruire enlève la traînée d'un coup
	local holder = Instance.new("Attachment")
	holder.Name = FOLDER
	holder.Parent = hrp
	local width = T.Width + T.WidthPerRing * (ring - 1)
	local life = T.Life + T.LifePerRing * (ring - 1)
	-- la traînée finale (Config.FinalTrail) est en arc-en-ciel
	ribbon(holder, width / 2, life, def.Colors or ColorSequence.new(def.From, def.To), 0.15)
	if ring >= T.CoreFrom then
		ribbon(holder, width * 0.14, life * 0.8, ColorSequence.new(Color3.new(1, 1, 1), def.From), 0)
	end
end

local function watch(player: Player)
	player:GetAttributeChangedSignal("Trail"):Connect(function()
		apply(player)
	end)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		apply(player)
	end)
	apply(player)
end

Players.PlayerAdded:Connect(watch)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(watch, p)
end
