-- Skins de base (Config.BaseSkins, shared/BaseSkin) : purement esthétiques.
-- 3 déc. : on ne les choisit plus (ni anneau à atteindre, ni passe Robux) : le skin d'une base suit le niveau de
-- son enclos (Config.PenSkin), c'est PenService qui le change à chaque agrandissement. Ici il ne reste que la
-- préparation au lancement : noter la couleur d'origine de chaque pièce et montrer le skin de départ.
-- Publié : Skin sur la base (lu par PenUI.client pour l'arc-en-ciel).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local BaseSkin = require(ReplicatedStorage.Shared.BaseSkin)
local WorldBuilder = require(script.Parent.WorldBuilder)

local BaseSkinService = {}

function BaseSkinService.Start()
	local default = Config.PenSkin(1)
	for _, base in ipairs(WorldBuilder.Bases) do
		BaseSkin.Prepare(base)
		-- une base qui a déjà un propriétaire a déjà son skin (PenService) ; les autres montrent celui de départ
		local skin = base:GetAttribute("Skin")
		if type(skin) ~= "string" then
			skin = default
			base:SetAttribute("Skin", skin)
		end
		BaseSkin.Apply(base, skin)
	end
end

return BaseSkinService
