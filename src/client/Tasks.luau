-- Список справа вверху: ключи и только те дела, которые уже начаты. Одни названия и счёт: куда идти и зачем, игрок поймёт сам.
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Lang = require(game:GetService("ReplicatedFirst"):WaitForChild("Lang")) :: any
local UI = require(script.Parent.UI)
local T = Lang.t

local Tasks = {}
local plr = Players.LocalPlayer
local State: any
local STAY = 6 -- сколько секунд сделанное дело стоит с галочкой
local finished: { [string]: number } = {}
local burrows = false -- норы попадают в список, когда рядом с игроком зашевелилась земля

function Tasks.list(): { UI.Row }
	if not plr:GetAttribute("InRun") then
		return {}
	end
	local get = function(k: string): any
		return State:GetAttribute(k)
	end
	local done = {}
	for _, k in string.split(get("Done") or "", ",") do
		done[k] = true
	end
	local keys, total = get("Keys") or 0, get("KeysTotal") or 0
	local out: { UI.Row } = {}
	if get("GateOpen") then
		table.insert(out, { id = "Main", icon = "Gate", text = T("The gate is open"), hot = true })
	else
		table.insert(out, { id = "Main", icon = "Key", text = T("Keys: {n}", { n = `{keys} / {total}` }) })
	end
	local function errand(id: string, icon: string, active: boolean, text: string)
		local at = finished[id]
		if done[id] and at and os.clock() - at < STAY or active and not done[id] then
			table.insert(out, { id = id, icon = icon, text = text, done = done[id] })
		end
	end
	local scraps = get("Scraps") or 0
	errand("Flowers", "Flower", get("Flowers") == true, T("Flowers"))
	errand("Portrait", "Frame", scraps > 0, T("Scraps: {n} / {total}", { n = scraps, total = Config.Errands.Pieces }))
	local open = get("Burrows") or 0
	if burrows and open > 0 then
		table.insert(out, { id = "Burrows", icon = "Burrow", text = T("Burrows: {n}", { n = open }) })
	end
	return out
end

local function draw()
	UI.tasks(Tasks.list())
end
function Tasks.burrow()
	burrows = true
	draw()
end

function Tasks.start(state: any)
	State = state
	local known = state:GetAttribute("Done") or ""
	state.AttributeChanged:Connect(function(k: string)
		if k == "Done" then
			local now = state:GetAttribute("Done") or ""
			for _, id in string.split(now, ",") do
				if id ~= "" and not table.find(string.split(known, ","), id) then
					finished[id] = os.clock()
					task.delay(STAY + 0.1, draw)
				end
			end
			if now == "" then -- новая ночь
				table.clear(finished)
				burrows = false
			end
			known = now
		end
		draw()
	end)
	plr:GetAttributeChangedSignal("InRun"):Connect(draw)
	draw()
end

return Tasks
