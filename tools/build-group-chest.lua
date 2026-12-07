-- Outil de Studio (mode édition) : construit le coffre du groupe (Workspace.Ship.GroupChest), 7 déc.
-- Dans la cour, à la place du stand STORE, à droite de la boîte aux lettres, tourné vers la cour (-Z).
-- Devant lui, un cercle violet « JOIN GROUP » : y marcher ouvre la fenêtre du groupe (ShipShops.client,
-- attribut Shop = "Group", GroupChest.client). La pièce « Mat », invisible, est la zone où l'on marche ;
-- « Circle » est le disque qu'on voit. Relançable : il remplace l'ancien.

local STUDS = "rbxassetid://99589690361139"
local ICON = "rbxassetid://102151511950781" -- étoile (Icons.Ids.Star)
local POS = Vector3.new(-78, 0, 53) -- pied du coffre ; le cercle est 8 studs devant (côté -Z)

local WOOD = Color3.fromRGB(165, 100, 50)
local WOOD_DARK = Color3.fromRGB(110, 62, 30)
local GOLD = Color3.fromRGB(255, 200, 60)
local NAVY = Color3.fromRGB(34, 40, 72)
local VIOLET = Color3.fromRGB(170, 90, 255)
local LIGHT_VIOLET = Color3.fromRGB(215, 175, 255)

return function(): Model
	local old = workspace.Ship:FindFirstChild("GroupChest")
	if old then
		old:Destroy()
	end
	local base = CFrame.lookAt(POS, POS - Vector3.zAxis) -- avant du coffre = -Z local, vers la cour
	local m = Instance.new("Model")
	m.Name = "GroupChest"
	m:SetAttribute("Shop", "Group")
	local function p(name: string, props: { [string]: any }, studs: boolean?): BasePart
		local part = Instance.new(props.ClassName or "Part")
		props.ClassName = nil
		part.Name = name
		part.Anchored = true
		part.Material = Enum.Material.SmoothPlastic
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		for k, v in pairs(props) do
			(part :: any)[k] = v
		end
		part.Parent = m
		if studs then
			for _, face in ipairs(Enum.NormalId:GetEnumItems()) do
				local t = Instance.new("Texture")
				t.Name = "Studs"
				t.Texture = STUDS
				t.Face = face
				t.StudsPerTileU = 2
				t.StudsPerTileV = 2
				t.ZIndex = 2
				t.Parent = part
			end
		end
		return part
	end
	local function at(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x, y, z)
	end
	local up = CFrame.Angles(0, 0, math.pi / 2) -- cylindre couché -> disque posé à plat
	-- socle
	p("Platform", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 9, 9), CFrame = at(0, 0.25, 0) * up, Color = NAVY }, true)
	p("Trim", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 9.5, 9.5), CFrame = at(0, 0.1, 0) * up, Color = VIOLET })
	-- coffre : caisse en bois, couvercle bombé, bandes et serrure dorées
	p("Body", { Size = Vector3.new(6, 3.4, 4), CFrame = at(0, 2.2, 0), Color = WOOD }, true)
	p("Lid", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(6, 4, 4), CFrame = at(0, 3.9, 0), Color = WOOD_DARK }, true)
	for _, x in ipairs({ -2.1, 2.1 }) do
		p("Band", { Size = Vector3.new(0.6, 3.5, 4.15), CFrame = at(x, 2.2, 0), Color = GOLD }, true)
		p("LidBand", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 4.15, 4.15), CFrame = at(x, 3.9, 0), Color = GOLD })
	end
	p("Lock", { Size = Vector3.new(1.1, 1.4, 0.4), CFrame = at(0, 3.4, -2.1), Color = GOLD }, true)
	p("Keyhole", { Size = Vector3.new(0.3, 0.5, 0.1), CFrame = at(0, 3.3, -2.32), Color = NAVY })
	local glow = p("Glow", { Size = Vector3.one, CFrame = at(0, 4.5, -1), Transparency = 1, CanCollide = false, CanQuery = false })
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 12
	light.Brightness = 1.5
	light.Parent = glow
	-- cercle JOIN GROUP devant le coffre
	local circleAt = at(0, 0.07, -8.5)
	p("Circle", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 8, 8), CFrame = circleAt * up, Color = VIOLET, Transparency = 0.1, CanCollide = false }, true)
	p("CircleRim", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 8.6, 8.6), CFrame = circleAt * CFrame.new(0, -0.02, 0) * up, Color = LIGHT_VIOLET, CanCollide = false })
	local mat = p("Mat", { Size = Vector3.new(7, 0.12, 7), CFrame = circleAt * CFrame.new(0, 0.12, 0), Transparency = 1, CanCollide = false })
	-- texte écrit au sol, lisible en arrivant de la cour
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Top
	sg.LightInfluence = 0
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.Parent = mat
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.9, 0.5)
	label.Rotation = 270 -- se lit depuis la cour (devant le cercle)
	label.Text = "JOIN\nGROUP"
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = sg
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = Color3.fromRGB(60, 20, 110)
	stroke.Parent = label
	-- enseigne qui flotte au-dessus du coffre
	local holo = p("Holo", { Size = Vector3.one, CFrame = at(0, 13, 0), Transparency = 1, CanCollide = false, CanQuery = false })
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(12, 6.5)
	bb.LightInfluence = 0
	bb.MaxDistance = 300
	bb.Parent = holo
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.AnchorPoint = Vector2.new(0.5, 0)
	img.Position = UDim2.fromScale(0.5, 0)
	img.Size = UDim2.fromScale(0.5, 0.55)
	img.ScaleType = Enum.ScaleType.Fit
	img.Image = ICON
	img.Parent = bb
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromScale(0, 0.55)
	text.Size = UDim2.fromScale(1, 0.45)
	text.Text = "FREE REWARD!"
	text.TextScaled = true
	text.Font = Enum.Font.GothamBlack
	text.TextColor3 = LIGHT_VIOLET
	text.Parent = bb
	local stroke2 = Instance.new("UIStroke")
	stroke2.Thickness = 3
	stroke2.Color = Color3.fromRGB(22, 22, 32)
	stroke2.Parent = text
	m.PrimaryPart = m:FindFirstChild("Platform") :: BasePart
	m.Parent = workspace.Ship
	return m
end
