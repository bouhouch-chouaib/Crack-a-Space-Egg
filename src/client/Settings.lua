-- Réglages du joueur (7 déc.) : la fenêtre est dans SettingsUI.client, la sauvegarde dans SettingsService.
--   Settings.Get("Music")              valeur actuelle (Music, Sfx : 0 à 1 ; HideOthers, NormalSize : vrai / faux)
--   Settings.Set("HideOthers", true)    change, applique tout de suite, et envoie au serveur
--   Settings.Changed:Connect(fn)        fn(clé, valeur)
--   Settings.Hidden(model)              créature d'un autre joueur, cachée par le réglage
--   Settings.HeightScale(h)             facteur de taille d'une créature de hauteur h (1, ou ramenée à NormalHeight)
-- Le volume s'applique aux deux groupes de sons (Sfx.MusicGroup, Sfx.EffectsGroup).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sfx = require(script.Parent:WaitForChild("Sfx"))

local player = Players.LocalPlayer

local Settings = {}

Settings.Defaults = { Music = 1, Sfx = 1, HideOthers = false, NormalSize = false }
Settings.NormalHeight = 6 -- hauteur (studs) de toutes les créatures avec « même taille »

local changed = Instance.new("BindableEvent")
Settings.Changed = changed.Event

local values: { [string]: any } = {}
for key, v in pairs(Settings.Defaults) do
	local saved = player:GetAttribute("Setting_" .. key)
	values[key] = if typeof(saved) == typeof(v) then saved else v
end

local function apply()
	Sfx.MusicGroup.Volume = values.Music
	Sfx.EffectsGroup.Volume = values.Sfx
end
apply()

local function update(key: string, value: any)
	if values[key] == value then
		return
	end
	values[key] = value
	apply()
	changed:Fire(key, value)
end

-- valeurs sauvegardées : elles arrivent après le chargement de la partie
for key, v in pairs(Settings.Defaults) do
	player:GetAttributeChangedSignal("Setting_" .. key):Connect(function()
		local saved = player:GetAttribute("Setting_" .. key)
		if typeof(saved) == typeof(v) then
			update(key, saved)
		end
	end)
end

function Settings.Get(key: string): any
	return values[key]
end

-- envoi au serveur un peu après le dernier changement (un curseur qu'on fait glisser n'envoie qu'une fois)
local pending: { [string]: boolean } = {}
function Settings.Set(key: string, value: any)
	if Settings.Defaults[key] == nil then
		return
	end
	update(key, value)
	if pending[key] then
		return
	end
	pending[key] = true
	task.delay(0.6, function()
		pending[key] = nil
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SaveSettings", 10)
		if remote then
			(remote :: RemoteEvent):FireServer(key, values[key])
		end
	end)
end

function Settings.Hidden(m: Instance): boolean
	return values.HideOthers and m:GetAttribute("Owner") ~= player.UserId
end

function Settings.HeightScale(h: number): number
	return if values.NormalSize and h > 0 then Settings.NormalHeight / h else 1
end

return Settings
