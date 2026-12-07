-- Étoile du propriétaire au-dessus de l'entrée de chaque base (7 déc., demande de Chouaib) : la tête de son
-- avatar Roblox dans un cadre en forme d'étoile, son nom au-dessus (7 déc.), et juste dessous l'argent qu'il gagne par seconde (attribut
-- Income du joueur, mis à jour à chaque changement). Tous les joueurs voient la même chose sur toutes les bases ;
-- une base libre n'a pas d'étoile. Images : UIKit.Art.StarFill (fond, teinté ici) et StarFrame (contour sombre et
-- bord doré), dessinées par un script Python (tools/ui-icons/star_fill.png, star_frame.png).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Format = require(ReplicatedStorage.Shared:WaitForChild("Format"))
local PenBuilder = require(ReplicatedStorage.Shared:WaitForChild("PenBuilder"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local new = UIKit.new
local bases = workspace:WaitForChild("Ship"):WaitForChild("Bases")

-- Position dans le repère de la base : au-dessus de l'entrée, au milieu de l'avant de l'enclos (l'avant ne
-- bouge pas quand l'enclos grandit : il s'allonge vers le fond)
local HEIGHT = 22 -- studs au-dessus du sol : au-dessus des noms des créatures, même géantes
local SIZE = Vector2.new(9, 12) -- studs : étoile de 9 x 9, argent par seconde dessous
local LIFT = 0.7 -- studs : l'argent par seconde remonte un peu sous la pointe basse de l'étoile
local NAME_H = 2 -- studs : nom du joueur au-dessus de l'étoile (7 déc.)
local TOTAL_H = NAME_H + SIZE.Y
local FILL = Color3.fromRGB(120, 70, 200) -- fond de l'étoile, derrière la tête
local GREEN = Color3.fromRGB(120, 255, 90)
-- Avancée vers celui qui regarde (studs, repère de la caméra) : l'étoile reste au même endroit à l'écran mais
-- passe devant les créatures de l'enclos et leurs noms ; un mur entre le joueur et la base la cache toujours.
-- (AlwaysOnTop n'est pas une option : ces BillboardGui ne s'affichent pas dans ce jeu.)
local TOWARD_CAMERA = 12

local function ownerOf(base: Instance): Player?
	for _, p in ipairs(Players:GetPlayers()) do
		if base.Name == "Base" .. tostring(p:GetAttribute("Base")) then
			return p
		end
	end
	return nil
end

local refreshers: { () -> () } = {}

local function makeStar(base: Instance)
	-- l'origine arrive avec le sol de la base
	local origin
	for _ = 1, 60 do
		origin = PenBuilder.Origin(base)
		if origin then
			break
		end
		task.wait(0.5)
	end
	if not origin then
		return
	end
	local front = Config.Pen.First.Y / 2
	local at = new("Attachment", {
		Name = "OwnerStar_" .. base.Name,
		WorldCFrame = origin * CFrame.new(0, HEIGHT, front),
		Parent = workspace.Terrain,
	})
	local bb = new("BillboardGui", {
		Name = "OwnerStar",
		Adornee = at,
		Size = UDim2.fromScale(SIZE.X, TOTAL_H), -- en studs dans le monde
		-- le nom ajoute NAME_H en haut : on remonte d'autant la moitié pour que l'étoile reste à sa place
		StudsOffset = Vector3.new(0, NAME_H / 2, TOWARD_CAMERA),
		LightInfluence = 0,
		MaxDistance = 260,
		Enabled = false,
		Parent = at,
	})
	-- l'étoile : fond teinté, tête de l'avatar, cadre doré par-dessus
	-- nom du joueur, au-dessus de l'étoile
	local nameLabel = UIKit.text({
		Name = "PlayerName",
		Size = UDim2.fromScale(1.4, NAME_H / TOTAL_H),
		Position = UDim2.fromScale(-0.2, 0),
		Text = "",
		Stroke = 3,
		Parent = bb,
	})
	local star = new("Frame", {
		Name = "Star",
		Position = UDim2.fromScale(0, NAME_H / TOTAL_H),
		Size = UDim2.fromScale(1, SIZE.X / TOTAL_H),
		BackgroundTransparency = 1,
		Parent = bb,
	})
	local fill = UIKit.icon("StarFill", { Size = UDim2.fromScale(1, 1), ImageColor3 = FILL, ZIndex = 1, Parent = star })
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 150)),
		Parent = fill,
	})
	-- la tête (fond transparent) tient dans le creux de l'étoile, un peu plus bas que le centre de l'image
	local head = new("ImageLabel", {
		Name = "Head",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.58),
		Size = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 2,
		Parent = star,
	})
	UIKit.icon("StarFrame", { Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = star })
	local income = UIKit.text({
		Name = "Income",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, (NAME_H + SIZE.X - LIFT) / TOTAL_H),
		Size = UDim2.fromScale(1, (SIZE.Y - SIZE.X) / TOTAL_H),
		Text = "",
		TextColor3 = GREEN,
		Stroke = 3,
		Parent = bb,
	})

	local shownUser = 0
	table.insert(refreshers, function()
		local owner = ownerOf(base)
		bb.Enabled = owner ~= nil
		if not owner then
			shownUser = 0
			return
		end
		if owner.UserId ~= shownUser then
			shownUser = owner.UserId
			nameLabel.Text = owner.DisplayName
			-- tête de l'avatar (fond transparent) ; les comptes de test de Studio ont un id négatif
			head.Image = if owner.UserId > 0
				then ("rbxthumb://type=AvatarHeadShot&id=%d&w=420&h=420"):format(owner.UserId)
				else ""
		end
		local perSecond = (owner:GetAttribute("Income") or 0) :: number
		income.Text = "$" .. Format.Short(perSecond) .. "/s"
	end)
end

local function refreshAll()
	for _, refresh in ipairs(refreshers) do
		refresh()
	end
end

-- Mises à jour : à chaque changement d'argent par seconde ou de base d'un joueur, et quand un joueur part
local function watch(p: Player)
	p.AttributeChanged:Connect(function(name)
		if name == "Income" or name == "Base" then
			refreshAll()
		end
	end)
end
for _, p in ipairs(Players:GetPlayers()) do
	watch(p)
end
Players.PlayerAdded:Connect(watch)
Players.PlayerRemoving:Connect(function()
	task.defer(refreshAll)
end)

for _, base in ipairs(bases:GetChildren()) do
	task.spawn(function()
		makeStar(base)
		refreshAll()
	end)
end
bases.ChildAdded:Connect(function(base)
	task.spawn(function()
		makeStar(base)
		refreshAll()
	end)
end)
