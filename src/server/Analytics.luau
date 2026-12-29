-- Аналитика: где новички уходят и как идут забеги. Графики — в Creator Hub, см. раздел «Аналитика» в README.
-- Roblox принимает события только из опубликованной игры; в Studio они печатаются в Output.
local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Analytics = {}

-- Шаги идут строго друг за другом: пропущенный шаг Roblox засчитывает сам, поэтому необязательное сюда не ставим.
-- Номера уже опубликованных шагов не менять, иначе старые и новые данные смешаются.
local ONBOARDING = { "Joined", "Loaded", "Left gatehouse", "Entered garden", "First key", "Half the keys", "All keys", "Gate opened", "Escaped" }
local RUN = { "Entered garden", "First key", "Half the keys", "All keys", "Gate opened", "Escaped" }
local RUN_OFFSET = #ONBOARDING - #RUN -- первый забег продолжает воронку новичка
-- сколько секунд игрок уже с нами
local TIMES = { { 0, "Joined" }, { 30, "30 sec" }, { 60, "1 min" }, { 120, "2 min" }, { 180, "3 min" }, { 300, "5 min" }, { 600, "10 min" } }

type Visit = { from: number, caught: number, circle: boolean, runs: number, run: { id: string, at: number, fields: { [string]: string } }? }
local visits: { [Player]: Visit } = {}

local function fields(a: string?, b: string?, c: string?): { [string]: string }
	return { CustomField01 = a, CustomField02 = b, CustomField03 = c } :: any
end
-- сбой аналитики не должен ломать игру
local function send(method: string, plr: Player, ...: any)
	if RunService:IsStudio() then
		local out = { "[Analytics]", string.sub(method, 4), plr.DisplayName }
		for _, v in { ... } do
			if type(v) == "table" then
				for _, k in { "CustomField01", "CustomField02", "CustomField03" } do
					table.insert(out, v[k])
				end
			else
				table.insert(out, tostring(v))
			end
		end
		print(table.concat(out, " | "))
		return
	end
	local ok, err = pcall((AnalyticsService :: any)[method], AnalyticsService, plr, ...)
	if not ok then
		warn("Аналитика:", err)
	end
end
local function onboarding(plr: Player, step: number)
	send("LogOnboardingFunnelStepEvent", plr, step, ONBOARDING[step])
end

-- сколько секунд игрок в игре, вместе с прошлым сервером
function Analytics.played(plr: Player): number
	local v = visits[plr]
	return v and math.floor(os.clock() - v.from) or 0
end

-- before: сколько секунд игрок уже провёл на сервере, с которого его перевезли
function Analytics.join(plr: Player, before: number)
	local v: Visit = { from = os.clock() - before, caught = 0, circle = false, runs = 0, run = nil }
	visits[plr] = v
	onboarding(plr, 1)
	for step, q in TIMES do
		if step == 1 or q[1] > before then
			task.delay(math.max(0, (q[1] :: number) - before), function()
				if visits[plr] == v and plr.Parent == Players then
					-- номер сессии один на всех: Roblox учитывает каждый шаг игрока только в первый раз
					send("LogFunnelStepEvent", plr, "Time played", "first", step, q[2])
				end
			end)
		end
	end
end
function Analytics.loaded(plr: Player)
	onboarding(plr, 2)
end
-- первый круг, в который встал: на какой секунде и какой
function Analytics.circle(plr: Player, kind: string)
	local v = visits[plr]
	if v and not v.circle then
		v.circle = true
		send("LogCustomEvent", plr, "Circle entered", Analytics.played(plr), fields(kind))
	end
end
function Analytics.leftHub(plr: Player)
	onboarding(plr, 3)
end

-- step: номер шага из RUN
function Analytics.run(plr: Player, step: number)
	local v = visits[plr]
	if v and v.run then
		onboarding(plr, step + RUN_OFFSET)
		send("LogFunnelStepEvent", plr, "Run", v.run.id, step, RUN[step], v.run.fields)
	end
end
function Analytics.startRun(plr: Player, night: number, mode: string, size: number)
	local v = visits[plr]
	if v then
		v.runs += 1
		v.run = { id = `{plr.UserId}-{os.time()}-{v.runs}`, at = os.clock(), fields = fields(`Night {night}`, mode, `Players {size}`) }
		Analytics.run(plr, 1)
	end
end
-- какой шаг забега закрывает n-й ключ из total
function Analytics.keyStep(n: number, total: number): number?
	return n >= total and 4 or n == math.ceil(total / 2) and 3 or n == 1 and 2 or nil
end
-- значение — на какой секунде забега поймали
function Analytics.caught(plr: Player)
	local v = visits[plr]
	if v and v.run then
		v.caught += 1
		local f = v.run.fields
		send("LogCustomEvent", plr, "Caught", math.floor(os.clock() - v.run.at), fields(f.CustomField01, f.CustomField02, v.caught < 5 and `Catch {v.caught}` or "Catch 5+"))
	end
end

-- where: что игрок делал в момент ухода. moving: не ушёл, а переезжает на другой сервер
function Analytics.leave(plr: Player, where: string, moving: boolean)
	local v = visits[plr]
	if v and not moving then
		local t = Analytics.played(plr)
		local span = t < 60 and "0-1 min" or t < 180 and "1-3 min" or t < 600 and "3-10 min" or "10+ min"
		send("LogCustomEvent", plr, "Left game", t, fields(where, span, v.caught == 0 and "Never caught" or "Was caught"))
	end
	visits[plr] = nil
end

return Analytics
