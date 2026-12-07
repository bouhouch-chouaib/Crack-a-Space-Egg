-- Réglages du joueur (7 déc., demande de Chouaib) : volume de la musique et des effets, cacher les créatures
-- des autres, toutes les créatures à la même taille. Gardés dans la sauvegarde (d.settings) et publiés en
-- attributs du joueur (Setting_<clé>) ; le client les lit et les change (client/Settings, SettingsUI.client).
-- Remotes.SaveSettings (RemoteEvent, créé ici s'il manque) : (clé, valeur).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataService = require(script.Parent.DataService)

local SettingsService = {}

-- clé -> type attendu et bornes
local KEYS = {
	Music = "number",
	Sfx = "number",
	HideOthers = "boolean",
	NormalSize = "boolean",
}

local function publish(player: Player, d)
	for key in pairs(KEYS) do
		local v = d.settings[key]
		if v ~= nil then
			player:SetAttribute("Setting_" .. key, v)
		end
	end
end

function SettingsService.Start()
	local Remotes = ReplicatedStorage:WaitForChild("Remotes")
	local remote = Remotes:FindFirstChild("SaveSettings")
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = "SaveSettings"
		remote.Parent = Remotes
	end
	DataService.Loaded:Connect(function(player: Player, d)
		d.settings = d.settings or {}
		publish(player, d)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		local d = DataService.Get(player)
		if d then
			d.settings = d.settings or {}
			publish(player, d)
		end
	end
	;(remote :: RemoteEvent).OnServerEvent:Connect(function(player: Player, key: any, value: any)
		local kind = KEYS[key]
		local d = DataService.Get(player)
		if not kind or typeof(value) ~= kind or not d then
			return
		end
		if kind == "number" then
			if value ~= value then
				return
			end
			value = math.clamp(math.floor(value * 100 + 0.5) / 100, 0, 1)
		end
		d.settings = d.settings or {}
		d.settings[key] = value
		player:SetAttribute("Setting_" .. key, value)
	end)
end

return SettingsService
