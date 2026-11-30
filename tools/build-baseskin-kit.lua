-- Range les décors des skins de base (faits dans Blender : tools/blender/base_skin_kit.py, importés en un lot
-- « Work_BS_Lot1 » dans Workspace) en modèles prêts à cloner dans ReplicatedStorage.Assets.BaseSkinKit.<Skin> :
-- pièce Body (texture au pixel, picots peints) et Glow (néon), pivot au pied, l'avant du modèle vers +Z.
-- shared/BaseSkin les pose aux deux coins de l'entrée de chaque base.
-- Dans Studio : require(ServerStorage.BuildBaseSkinKit).Build() ; à relancer après chaque nouvel import.
-- Le lot importé est supprimé à la fin (Build(true) le garde).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = {}

function Kit.Build(keep: boolean?): string
	local work = workspace:FindFirstChild("Work_BS_Lot1")
	assert(work, "Workspace.Work_BS_Lot1 introuvable : importer d'abord le lot depuis Blender")
	local assets = ReplicatedStorage:WaitForChild("Assets")
	local old = assets:FindFirstChild("BaseSkinKit")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "BaseSkinKit"
	-- les pièces s'appellent « <Skin>__Body » et « <Skin>__Glow »
	local groups: { [string]: { BasePart } } = {}
	for _, p in ipairs(work:GetDescendants()) do
		if p:IsA("BasePart") then
			local skin = string.match(p.Name, "^(.-)__")
			if skin then
				groups[skin] = groups[skin] or {}
				table.insert(groups[skin], p)
			end
		end
	end
	local names = {}
	for skin, list in pairs(groups) do
		local m = Instance.new("Model")
		m.Name = skin
		for _, p in ipairs(list) do
			local c = p:Clone()
			c.Anchored = true
			c.CanCollide = false
			c.CanQuery = false
			c.CanTouch = false
			c.CastShadow = true
			c.Massless = true
			if string.match(p.Name, "__Glow$") then
				c.Material = Enum.Material.Neon
				c.CastShadow = false
			end
			c.Name = string.match(p.Name, "__(.+)$") or p.Name
			c.Parent = m
			if c.Name == "Body" then
				m.PrimaryPart = c
			end
		end
		-- pivot au pied, au centre de l'emprise
		local cf, size = m:GetBoundingBox()
		local bottom = cf.Position - Vector3.new(0, size.Y / 2, 0)
		if m.PrimaryPart then
			m.PrimaryPart.PivotOffset = m.PrimaryPart.CFrame:ToObjectSpace(CFrame.new(bottom))
		end
		m:PivotTo(CFrame.new(0, 0, 0))
		m.Parent = root
		table.insert(names, skin)
	end
	root.Parent = assets
	if not keep then
		work:Destroy()
	end
	table.sort(names)
	return ("BaseSkinKit : %d décors (%s)"):format(#names, table.concat(names, ", "))
end

return Kit
