-- Дневник игрока: какие записки он прочитал и какие достижения получил. Хранится отдельно от остального,
-- в DataStore «Journal»; списки только растут, поэтому при записи их достаточно сложить.
-- Клиент читает их из атрибутов игрока Found и Marks (через запятую). Taught — прошёл ли обучение.
local BadgeService = game:GetService("BadgeService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config")) :: any

local Progress = {}
type Set = { [string]: boolean }
type Data = { notes: Set, marks: Set, read: boolean, taught: boolean, dirty: boolean } -- read: хранилище ответило, можно записывать
local cache: { [Player]: Data } = {}
local writing = 0

local function store(): any
	return DataStoreService:GetDataStore("Journal")
end
local function list(set: Set): { string }
	local out = {}
	for k in set do
		table.insert(out, k)
	end
	table.sort(out)
	return out
end
local function add(set: Set, from: any)
	for _, k in type(from) == "table" and from or {} do
		if type(k) == "string" then
			set[k] = true
		end
	end
end
local function show(plr: Player, d: Data)
	plr:SetAttribute("Found", table.concat(list(d.notes), ","))
	plr:SetAttribute("Marks", table.concat(list(d.marks), ","))
end

local function write(plr: Player, d: Data)
	if not d.read or not d.dirty then
		return
	end
	d.dirty = false
	writing += 1
	task.spawn(function()
		for try = 1, 3 do
			local ok, err = pcall(function()
				store():UpdateAsync("j" .. plr.UserId, function(old: any)
					local notes, marks, taught = table.clone(d.notes), table.clone(d.marks), d.taught
					if type(old) == "table" then
						add(notes, old.notes)
						add(marks, old.marks)
						taught = taught or old.taught == true
					end
					return { notes = list(notes), marks = list(marks), taught = taught }
				end)
			end)
			if ok or RunService:IsStudio() then
				break
			end
			warn("Не удалось сохранить дневник:", err)
			task.wait(try * 2)
		end
		writing -= 1
	end)
end

local function award(plr: Player, id: string)
	for _, m in Config.Marks do
		if m.Id == id and m.Badge ~= 0 then
			task.spawn(function()
				local ok, err = pcall(function()
					BadgeService:AwardBadgeAsync(plr.UserId, m.Badge)
				end)
				if not ok then
					warn("Значок не выдан:", id, err)
				end
			end)
		end
	end
end

-- ждёт ответа хранилища; найденное, пока оно молчало, не теряется
function Progress.load(plr: Player)
	local d: Data = { notes = {}, marks = {}, read = false, taught = false, dirty = false }
	cache[plr] = d
	show(plr, d)
	for try = 1, 3 do
		local ok, data = pcall(function()
			return store():GetAsync("j" .. plr.UserId)
		end)
		if ok then
			if type(data) == "table" then
				add(d.notes, data.notes)
				add(d.marks, data.marks)
				d.taught = d.taught or data.taught == true
			end
			d.read = true
			break
		elseif RunService:IsStudio() then
			break -- в Studio хранилище обычно закрыто: дневник живёт до конца проверки
		end
		task.wait(try * 2)
	end
	if cache[plr] == d then
		show(plr, d)
		plr:SetAttribute("Taught", d.taught) -- пока атрибута нет, клиент ждёт
		for id in d.marks do -- значок могли завести позже, чем игрок получил достижение
			award(plr, id)
		end
	end
end

-- true — такого достижения ещё не было
function Progress.mark(plr: Player, id: string): boolean
	local d = cache[plr]
	if not d or d.marks[id] then
		return false
	end
	d.marks[id], d.dirty = true, true
	show(plr, d)
	award(plr, id)
	return true
end

-- прочитал обучение: больше само не откроется
function Progress.taught(plr: Player)
	local d = cache[plr]
	if d and not d.taught then
		d.taught, d.dirty = true, true
		plr:SetAttribute("Taught", true)
	end
end

-- прочитана записка: новая ли она, сколько прочитано всего, все ли спрятанные
function Progress.note(plr: Player, id: number): (boolean, number, boolean)
	local d = cache[plr]
	if not d then
		return false, 0, false
	end
	local fresh = not d.notes[tostring(id)]
	if fresh then
		d.notes[tostring(id)], d.dirty = true, true
		show(plr, d)
	end
	local n, secret = 0, true
	for i, note in Config.Notes do
		if d.notes[tostring(i)] then
			n += 1
		elseif note.Hidden then
			secret = false
		end
	end
	return fresh, n, secret
end

function Progress.save(plr: Player)
	local d = cache[plr]
	if d then
		write(plr, d)
	end
end
function Progress.leave(plr: Player)
	Progress.save(plr)
	cache[plr] = nil
end

task.spawn(function() -- раз в минуту: если сервер упадёт, пропадёт немного
	while true do
		task.wait(60)
		for _, p in Players:GetPlayers() do
			Progress.save(p)
		end
	end
end)
game:BindToClose(function()
	for _, p in Players:GetPlayers() do
		Progress.save(p)
	end
	local t0 = os.clock()
	task.wait(0.5)
	while writing > 0 and os.clock() - t0 < 20 do
		task.wait(0.1)
	end
end)

return Progress
