-- Coffre du groupe (7 déc., demande de Chouaib) : à côté du stand ITEMS, un coffre avec un cercle « JOIN GROUP »
-- devant (Workspace.Ship.GroupChest, attribut Shop = "Group"). Marcher sur le cercle ouvre cette fenêtre
-- (ShipShops.client) : rejoindre le groupe Roblox du jeu donne, une seule fois, x2 Money 10 min et un œuf mystère
-- (une des 3 dernières créatures de la première zone, toujours Rainbow). Config.Rewards.GroupReward / GroupEgg.
-- Le serveur vérifie l'adhésion et donne la récompense (RewardService, action « group », la même que le bouton
-- du groupe de la fenêtre des récompenses). Sans groupe configuré (Config.Rewards.GroupId = 0 et jeu qui
-- n'appartient pas à un groupe), le bouton affiche « COMING SOON ».

local GroupService = game:GetService("GroupService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local R = Config.Rewards
local new = UIKit.new

local W_SIZE = Vector2.new(760, 500)
local GAP = 22
local PURPLE = Color3.fromRGB(205, 150, 255)
local win = UIKit.window({ name = "GroupChest", title = "{Star} JOIN THE GROUP!", color = "Purple", size = W_SIZE })
win.body.Visible = false

local function label(parent: Instance, text: string, x: number, y: number, w: number, h: number, size: number, color: Color3?): TextLabel
	local t = UIKit.text({
		Size = UDim2.fromOffset(w, h),
		Position = UDim2.fromOffset(x, y),
		Text = text,
		TextColor3 = color or Color3.new(1, 1, 1),
		ZIndex = 5,
		Stroke = 3,
		Parent = parent,
	})
	new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 10, Parent = t })
	return t
end

label(win.frame, "Join our Roblox group and get:", GAP, 96, W_SIZE.X - GAP * 2, 36, 32)

-- les deux récompenses, chacune sur sa carte
local G = R.GroupEgg
local list = Config.Creatures[G.Ring]
local names = {}
for i = math.max(1, #list - G.Last + 1), #list do
	table.insert(names, list[i].Name)
end
local CARD_W = math.floor((W_SIZE.X - GAP * 2 - 16) / 2)
local REWARDS = {
	{ art = "PotionMoney", title = ("x2 MONEY %d MIN"):format(R.GroupReward.MoneyBoost or 0), text = "Your creatures earn double", color = "Gold" },
	-- deux créatures par ligne : sur une seule, le texte rapetissait trop sur téléphone
	{ art = "Egg", title = "MYSTERY EGG", text = (table.concat(names, ", "):gsub(", ([^,]*)$", "\n%1")) .. "\nalways " .. string.upper(G.Mutation) .. "!", color = "Purple" },
}
for i, rw in ipairs(REWARDS) do
	local c = UIKit.card({ parent = win.frame, color = rw.color, name = "Reward" .. i })
	c.Size = UDim2.fromOffset(CARD_W, 236)
	c.Position = UDim2.fromOffset(GAP + (i - 1) * (CARD_W + 16), 144)
	c.ZIndex = 4
	local icon = UIKit.icon(rw.art, { Size = UDim2.fromOffset(92, 92), Position = UDim2.new(0.5, -46, 0, 10), ZIndex = 6, Parent = c })
	UIKit.float(icon, 3, 4, 1.6, i)
	label(c, rw.title, 10, 106, CARD_W - 20, 40, 34, if i == 2 then PURPLE else Color3.fromRGB(255, 225, 90))
	label(c, rw.text, 10, 148, CARD_W - 20, 80, 26)
	if i == 2 then
		UIKit.shinyStroke(c, UIKit.Rainbow, 5)
	end
end

local button, buttonText, buttonGrad = UIKit.priceButton({
	parent = win.frame,
	text = "JOIN GROUP",
	color = "Green",
	size = UDim2.fromOffset(330, 76),
	position = UDim2.new(0.5, -165, 0, 400),
})
button.Name = "Join"
buttonText.TextSize = 36
UIKit.buttonGlow(button, Color3.fromRGB(170, 255, 90))

-- état du groupe pour ce joueur : { id, inGroup, claimed } (RewardService.stateOf)
type GroupState = { id: number, inGroup: boolean, claimed: boolean }
local state: GroupState = { id = 0, inGroup = false, claimed = false }

local function call(action: string): any
	local ok, res = pcall(function()
		return Remotes:WaitForChild("Rewards"):InvokeServer(action)
	end)
	if ok and type(res) == "table" then
		if type(res.state) == "table" and type(res.state.group) == "table" then
			state = res.state.group
		end
		return res
	end
	return { ok = false }
end

local function refresh()
	local text, color = "JOIN GROUP", "Green"
	if state.claimed then
		text, color = "CLAIMED!", "Grey"
	elseif (state.id or 0) == 0 then
		text, color = "COMING SOON", "Grey"
	elseif state.inGroup then
		text = "CLAIM!"
	end
	buttonText.Text = text
	UIKit.recolor(buttonGrad, color)
end

local busy = false
button.MouseButton1Click:Connect(function()
	if busy then
		return
	end
	if state.claimed then
		UIKit.toast("{Star} Already claimed, thanks for joining!", "info")
		return
	end
	if (state.id or 0) == 0 then
		UIKit.toast("The group is coming soon!", "info")
		return
	end
	busy = true
	if not state.inGroup then
		-- fenêtre de Roblox pour rejoindre le groupe ; on vérifie ensuite côté serveur
		pcall(GroupService.PromptJoinAsync, GroupService, state.id)
	end
	local res = call("group")
	busy = false
	if res.ok then
		Sfx.Play("Reward")
		UIKit.burst(win.frame, UDim2.fromScale(0.5, 0.55), PURPLE)
		UIKit.toast("{Sparkles} Thanks for joining! Your egg is waiting at your base", "good")
	elseif res.error then
		Sfx.Play("Error")
		UIKit.toast(res.error, "warn")
	end
	refresh()
end)

UIKit.Open.Event:Connect(function(what: string)
	if what == "GroupChest" then
		win.open(function()
			refresh()
			task.spawn(function()
				call("state")
				refresh()
			end)
		end)
	end
end)
