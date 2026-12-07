-- Objets (Config.Gear, vendus dans le STORE, barre de boutons GearBar.client).
-- Tapis, bottes et grappin en passes Robux (BoostService) ; bouclier en produit Robux (consommé par
-- MonsterService.Caught). (1er déc. : les battes sont retirées du jeu.)
-- Remotes.Gear (RemoteEvent), client -> serveur : ("drop") lâcher la roche portée, ("carpet", bool), ("boots", bool),
--   ("hook", Vector3), ("hookEnd")
-- Publié sur le joueur : Shields (GameService.Sync).
-- Sur le personnage : Carpet, Boots, HookTo (lus par GearBar.client et Jetpack.client).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SafeZone = require(ReplicatedStorage.Shared.SafeZone)
local GearModel = require(ReplicatedStorage.Shared.GearModel)
local DataService = require(script.Parent.DataService)
local GameService = require(script.Parent.GameService)
local BoostService = require(script.Parent.BoostService)
local CarryService = require(script.Parent.CarryService)
local MonsterService = require(script.Parent.MonsterService)
local Tracking = require(script.Parent.Tracking)

local G = Config.Gear
local Remotes = ReplicatedStorage.Remotes
local GearService = {}

local STUDS = "rbxassetid://99589690361139"
local CARPET_CHECK = 0.25

local lastHook: { [Player]: number } = {}

local function studs(p: BasePart, tile: number)
	for _, face in ipairs(Enum.NormalId:GetEnumItems()) do
		local t = Instance.new("Texture")
		t.Name = "Studs"
		t.Texture = STUDS
		t.Face = face
		t.StudsPerTileU = tile
		t.StudsPerTileV = tile
		t.ZIndex = 2
		t.Parent = p
	end
end

local function piece(parent: Instance, name: string, size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Parent = parent
	return p
end

local function weldTo(p: BasePart, bone: BasePart, offset: CFrame, name: string?)
	p.CFrame = bone.CFrame * offset
	local w = Instance.new("Weld")
	w.Name = name or "Weld"
	w.Part0 = bone
	w.Part1 = p
	w.C0 = offset
	w.Parent = p
end

-- Soude un modèle de GearModel : sa pièce racine sur l'os, toutes les autres sur la racine
local function attach(model: Model, root: BasePart, bone: BasePart, offset: CFrame, weldName: string)
	local place = bone.CFrame * offset
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and p ~= root then
			local rel = root.CFrame:ToObjectSpace(p.CFrame)
			local w = Instance.new("Weld")
			w.Part0 = root
			w.Part1 = p
			w.C0 = rel
			w.Parent = p
			p.CFrame = place * rel
			p.Anchored = false
		end
	end
	weldTo(root, bone, offset, weldName)
	root.Anchored = false
end

local function clear(character: Model, name: string)
	local old = character:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end

-- Lâcher la roche portée : elle tombe dans le vide, la soute est vidée (jamais pendant le tutoriel).
-- 7 déc. : plus rien à voler, le monstre qui le poursuivait abandonne (MonsterService.StopChase).
-- 7 déc. : dans la base, la roche passe de la soute aux mains (d.ready) ; on peut aussi lâcher celle-là (sinon,
-- base pleine, on restait coincé avec) : elle disparaît, la suivante prend sa place (HatchService.UpdateHeld).
local function dropEgg(player: Player)
	local d = DataService.Get(player)
	if not d or (d.guide or 0) < Config.Guide.Steps then
		return
	end
	if #d.cargo == 0 then
		if #d.ready > 0 then
			table.remove(d.ready, 1)
			GameService.Sync(player)
			Tracking.Event(player, "EggDropped")
		end
		return
	end
	CarryService.Drop(player)
	d.cargo = {}
	GameService.Sync(player)
	MonsterService.StopChase(player)
	Tracking.Event(player, "EggDropped")
end

-- TAPIS --------------------------------------------------------------------------------------------

local function buildCarpet(character: Model, hrp: BasePart)
	clear(character, "EquippedCarpet")
	local model = GearModel.Carpet()
	model.Name = "EquippedCarpet"
	attach(model, model:FindFirstChild("Main") :: BasePart, hrp, CFrame.new(0, G.Carpet.Below, 0), "CarpetWeld")
	model.Parent = character
end

local function setCarpet(player: Player, on: boolean)
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not hrp then
		return
	end
	if on then
		local _, dist = SafeZone.Nearest(hrp.Position)
		if not BoostService.HasPass(player, "Carpet") or dist > 0 then
			return
		end
		buildCarpet(character, hrp)
		character:SetAttribute("Carpet", true)
	else
		clear(character, "EquippedCarpet")
		character:SetAttribute("Carpet", nil)
	end
end

-- BOTTES -------------------------------------------------------------------------------------------

local function setBoots(player: Player, on: boolean)
	local character = player.Character
	if not character then
		return
	end
	clear(character, "EquippedBoots")
	character:SetAttribute("Boots", nil)
	if not on or not BoostService.HasPass(player, "Boots") then
		return
	end
	local model = Instance.new("Model")
	model.Name = "EquippedBoots"
	local c = G.Boots
	for _, side in ipairs({ "Left", "Right" }) do
		local foot = character:FindFirstChild(side .. "Foot") :: BasePart?
		local leg = character:FindFirstChild(side .. "LowerLeg") :: BasePart?
		if foot then
			local boot = piece(model, "Boot", foot.Size + Vector3.new(0.22, 0.2, 0.3), c.Color)
			studs(boot, 1)
			weldTo(boot, foot, CFrame.new())
			weldTo(piece(model, "Sole", Vector3.new(foot.Size.X + 0.32, 0.18, foot.Size.Z + 0.4), c.Sole), foot, CFrame.new(0, -foot.Size.Y / 2 - 0.08, 0))
		end
		if leg then
			local cuff = piece(model, "Cuff", Vector3.new(leg.Size.X + 0.2, leg.Size.Y * 0.4, leg.Size.Z + 0.2), c.Strap)
			studs(cuff, 1)
			weldTo(cuff, leg, CFrame.new(0, -leg.Size.Y * 0.25, 0))
		end
	end
	model.Parent = character
	character:SetAttribute("Boots", true)
end

-- GRAPPIN : le mouvement est fait par le client, le serveur publie juste où va le câble pour les autres ----
local function hook(player: Player, at: any)
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not hrp or typeof(at) ~= "Vector3" or not BoostService.HasPass(player, "Hook") then
		return
	end
	local t = os.clock()
	if t - (lastHook[player] or 0) < G.Hook.Cooldown - 0.2 or (at - hrp.Position).Magnitude > G.Hook.Range + 30 then
		return
	end
	lastHook[player] = t
	character:SetAttribute("HookTo", at)
	task.delay(G.Hook.Range / G.Hook.Speed + 1, function()
		if character.Parent and character:GetAttribute("HookTo") == at then
			character:SetAttribute("HookTo", nil)
		end
	end)
end

-- Bouclier acheté en Robux (MonetizationService) : un de plus
function GearService.GrantShield(player: Player): boolean
	local d = DataService.Get(player)
	if not d then
		return false
	end
	d.shields = (d.shields or 0) + 1
	GameService.Sync(player)
	return true
end

function GearService.Start()
	Remotes.Gear.OnServerEvent:Connect(function(player: Player, action: any, arg: any)
		if action == "drop" then
			dropEgg(player)
		elseif action == "carpet" then
			setCarpet(player, arg == true)
		elseif action == "boots" then
			setBoots(player, arg == true)
		elseif action == "hook" then
			hook(player, arg)
		elseif action == "drillOut" then
			-- foreuse gardée en main (touche 1, GearBar.client), vue par tous (Drilling.client)
			local character = player.Character
			if character then
				character:SetAttribute("DrillOut", if arg == true then true else nil)
			end
		elseif action == "hookEnd" then
			local character = player.Character
			if character then
				character:SetAttribute("HookTo", nil)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastHook[player] = nil
	end)
	-- Studio seulement : (joueur) donne un bouclier, pour le tester sans acheter
	if game:GetService("RunService"):IsStudio() then
		local bf = Instance.new("BindableFunction")
		bf.Name = "GearDebug"
		bf.OnInvoke = GearService.GrantShield
		bf.Parent = game:GetService("ServerStorage")
	end
	-- le tapis ne vole que dans le couloir et sur le vaisseau
	task.spawn(function()
		while true do
			task.wait(CARPET_CHECK)
			for _, player in ipairs(Players:GetPlayers()) do
				local character = player.Character
				local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if character and hrp and character:GetAttribute("Carpet") then
					local _, dist = SafeZone.Nearest(hrp.Position)
					if dist > 0 then
						setCarpet(player, false)
						GameService.Notice(player, "{Warning} CORRIDOR ONLY!", "warn")
					end
				end
			end
		end
	end)
end

return GearService
