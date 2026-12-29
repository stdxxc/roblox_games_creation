-- Круги в сторожке. Встал в круг — записался, вышел — отписался; кто вошёл первым, тот выбирает ночь.
-- Здесь только запись и отсчёт. Сам забег или переезд на другой сервер начинает o.go из Server.
-- Всё, что видно игрокам, лежит в атрибутах круга: Leader, Count, Max, Night, Friends, Ends; у игрока — Pad.
local Players = game:GetService("Players")

local Lobby = {}
type Pad = { model: any, spot: CFrame, kind: string, radius: number, max: number, friends: boolean, ends: number?, list: { Player } }
type Options = {
	hub: any, config: any,
	feet: (Player) -> Vector3?, -- где стоит игрок; nil — без персонажа
	free: (Player) -> boolean, -- в сторожке и может записаться
	tell: (Player, string, { [string]: any }?) -> (),
	entered: (Player, string) -> (),
	go: ({ Player }, number, string) -> (),
}
local o: Options
local pads: { Pad } = {}
local at: { [Player]: Pad } = {}
local shut: { [Player]: Pad } = {} -- сюда его не пустили или он сам вышел кнопкой: ждём, пока сойдёт с круга
local known: { [string]: boolean } = {} -- дружат ли двое: Roblox отвечает не сразу
local EDGE = 0.7 -- выйти чуть дальше, чем войти: на границе не мигает

local function inside(pad: Pad, pos: Vector3, extra: number): boolean
	local d = pos - pad.spot.Position
	return math.abs(d.Y) < 6 and Vector3.new(d.X, 0, d.Z).Magnitude < pad.radius + extra
end

local function publish(pad: Pad)
	local lead = pad.list[1]
	local m = pad.model
	m:SetAttribute("Leader", lead and lead.UserId or 0)
	m:SetAttribute("Count", #pad.list)
	m:SetAttribute("Max", pad.max)
	m:SetAttribute("Friends", pad.friends)
	m:SetAttribute("Night", lead and lead:GetAttribute("Night") or nil)
	m:SetAttribute("Ends", pad.ends or 0)
end

local function remove(plr: Player)
	local pad = at[plr]
	if not pad then
		return
	end
	at[plr] = nil
	plr:SetAttribute("Pad", nil)
	table.remove(pad.list, table.find(pad.list, plr) :: number)
	if #pad.list < 2 then
		pad.ends = nil
	end
	if #pad.list == 0 then
		pad.max, pad.friends = pad.model:GetAttribute("Room"), false
	end
	publish(pad)
end

local function add(plr: Player, pad: Pad)
	remove(plr)
	at[plr], shut[plr] = pad, nil
	table.insert(pad.list, plr)
	plr:SetAttribute("Pad", pad.model.Name)
	if (pad.kind == "Duo" or pad.kind == "Party") and #pad.list >= 2 then
		local now = workspace:GetServerTimeNow()
		pad.ends = pad.ends and math.max(pad.ends, now + o.config.Lobby.Last) or now + o.config.Lobby.Wait
	end
	publish(pad)
	o.entered(plr, pad.kind)
end

-- nil — ещё не знаем
local function friend(plr: Player, lead: Player): boolean?
	local key = `{plr.UserId} {lead.UserId}`
	if known[key] == nil and not shut[plr] then
		shut[plr] = at[lead] -- пока ждём ответа, не спрашиваем снова
		task.spawn(function()
			local ok, yes = pcall(function()
				return (plr :: any):IsFriendsWithAsync(lead.UserId)
			end)
			known[key] = ok and yes == true
			shut[plr] = nil
		end)
	end
	return known[key]
end

local function try(plr: Player, pad: Pad)
	local lead = pad.list[1]
	if #pad.list >= pad.max then
		shut[plr] = pad
		o.tell(plr, "This circle is full. Try another one.")
		return
	end
	if lead and pad.friends then
		local ok = friend(plr, lead)
		if ok == nil then
			return
		elseif not ok then
			shut[plr] = pad
			known[`{plr.UserId} {lead.UserId}`] = nil -- подружатся — спросим заново
			o.tell(plr, "Only friends of {name} can join this party.", { name = lead.DisplayName })
			return
		end
	end
	add(plr, pad)
end

local function start(pad: Pad)
	local list = table.clone(pad.list)
	if #list < (pad.kind == "Solo" and 1 or 2) then
		return
	end
	pad.ends = nil
	o.go(list, list[1]:GetAttribute("Night") :: number, pad.kind == "Solo" and "Solo" or "Party")
	for _, p in list do -- кто уехал или убежал в сад, в круге уже не стоит
		if not o.free(p) then
			remove(p)
		end
	end
	if #pad.list >= 2 and pad.kind ~= "Custom" then -- не вышло: ждём ещё раз
		pad.ends = workspace:GetServerTimeNow() + o.config.Lobby.Wait
	end
	publish(pad)
end

function Lobby.step()
	for _, plr in Players:GetPlayers() do
		local pos = o.free(plr) and o.feet(plr) or nil
		local pad = at[plr]
		if pad and not (pos and inside(pad, pos, EDGE)) then
			remove(plr)
			pad = nil :: any
		end
		if pos and not pad then
			local near: Pad? = nil
			for _, q in pads do
				if inside(q, pos, 0) then
					near = q
				end
			end
			if not near then
				if shut[plr] and not inside(shut[plr], pos, EDGE) then
					shut[plr] = nil
				end
			elseif shut[plr] ~= near then
				shut[plr] = nil
				try(plr, near)
			end
		end
	end
	for _, pad in pads do
		if #pad.list > 0 then
			publish(pad) -- главный мог поменять ночь
			if pad.ends and workspace:GetServerTimeNow() >= pad.ends then
				start(pad)
			end
		end
	end
end

local function place(plr: Player, cf: CFrame)
	local ch = plr.Character
	if ch then
		ch:PivotTo(cf)
	end
end

-- кнопки панели. true — сообщение было для круга
function Lobby.act(plr: Player, what: any, value: any): boolean
	if what ~= "Leave" and what ~= "Start" and what ~= "Size" and what ~= "Friends" then
		return false
	end
	local pad = at[plr]
	if not pad then
		return true
	end
	if what == "Leave" then
		remove(plr)
		shut[plr] = pad
		place(plr, pad.spot * CFrame.new(0, 3, -pad.radius - 2.5))
	elseif pad.list[1] ~= plr then
		return true
	elseif what == "Start" then
		start(pad)
	elseif pad.kind == "Custom" then
		if what == "Friends" then
			pad.friends = value == true
		elseif type(value) == "number" and value == value then
			pad.max = math.clamp(math.floor(value), math.max(o.config.Lobby.CustomMin, #pad.list), o.config.Party.Max)
		end
		publish(pad)
	end
	return true
end

-- ставит игрока в круг к другу, если там есть место. Работает и для круга «только друзья»: его позвали
function Lobby.join(plr: Player, host: Player): boolean
	local pad = at[host]
	if not pad or at[plr] == pad or not o.free(plr) or #pad.list >= pad.max then
		return at[plr] ~= nil and at[plr] == pad
	end
	local a = #pad.list * 2.1
	place(plr, pad.spot * CFrame.new(math.sin(a) * pad.radius * 0.45, 3, math.cos(a) * pad.radius * 0.45))
	add(plr, pad)
	return true
end

function Lobby.gone(plr: Player)
	remove(plr)
	shut[plr] = nil
end

function Lobby.start(options: Options)
	o = options
	for _, m in o.hub.Pads:GetChildren() do
		local max = m:GetAttribute("Max") :: number
		m:SetAttribute("Room", max)
		local pad: Pad = { model = m, spot = m.Spot.CFrame, kind = m:GetAttribute("Kind"), radius = m:GetAttribute("Radius"), max = max, friends = false, ends = nil, list = {} }
		table.insert(pads, pad)
		publish(pad)
	end
	task.spawn(function()
		while true do
			task.wait(0.15)
			Lobby.step()
		end
	end)
end

return Lobby
