-- Музыка: какая тема когда звучит, паузы ночью, скример в тишине. lune run tests/music.luau
local fs, luau = require("@lune/fs"), require("@lune/luau")
local bad = 0
local function check(ok, text)
	if not ok then
		bad += 1
		print("  ОШИБКА: " .. text)
	end
end
local function load(path, env)
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env, injectGlobals = true })()
end
local Config, Marks = load("src/shared/Config.luau", {}), load("src/shared/MusicPack.luau", {})
local last = 0
for name, d in Config.Sounds do
	check(d.Fallback or Marks[name], name .. ": нет ни записи, ни запасного звука")
	check(not (d.Fallback and Marks[name]), name .. ": имя занято и звуком, и темой")
end
for name, v in Marks do
	check(Config.Sounds[name] ~= nil, name .. ": тема не описана в Config")
	check(#v == 1 and v[1][2] > v[1][1] + 3, name .. ": странная разметка")
	last = math.max(last, v[1][2])
end
check(last < 415, "набор длиннее семи минут: Roblox не примет") -- запас на конец файла

local alive = {}
local function sound(name)
	local len = Marks[name][1][2] - Marks[name][1][1]
	local s = { Name = name, Volume = 1, IsPlaying = false, at = 0, len = len, loop = Config.Sounds[name].Loop }
	local ended, gone = {}, {}
	s.Ended = { Once = function(_, f) table.insert(ended, f) end }
	s.Destroying = { Once = function(_, f) table.insert(gone, f) end }
	function s:Play() self.IsPlaying = true alive[self] = true end
	function s:Destroy() alive[self] = nil self.IsPlaying = false for _, f in gone do f() end table.clear(gone) end
	function s.tick(dt)
		s.at += dt
		if not s.loop and s.at >= len and s.IsPlaying then s.IsPlaying = false for _, f in ended do f() end end
	end
	return s
end
local ready = true
local folder = { WaitForChild = function(_, n) return n end }
local Music = load("src/client/Music.luau", {
	game = { GetService = function(_, n) return n == "ReplicatedStorage" and { WaitForChild = function() return folder end } or {} end },
	script = { Parent = { Sounds = "Sounds" } },
	require = function(n) return n == "Config" and Config or { has = function(q) return ready and Marks[q] ~= nil end, make = sound } end,
})
local function run(sec, want)
	local heard, silent = {}, 0
	for _ = 1, sec * 20 do
		for s in table.clone(alive) do s.tick(0.05) end
		Music.step(0.05, want)
		local any = false
		for s in alive do
			if s.Volume > 0.01 then heard[s.Name] = (heard[s.Name] or 0) + 0.05 any = true end
		end
		if not any then silent += 0.05 end
	end
	return heard, silent
end
local function only(...)
	local n = 0
	for s in alive do n += 1 check(table.find({ ... }, s.Name), "звучит лишнее: " .. s.Name) end
	check(n == select("#", ...), `звучит тем: {n}`)
end
run(1, "") only()
run(10, "Lodge") only("Lodge")
run(200, "Lodge") only("Lodge")
run(4, "") only()
local h, quiet = run(10, "Night")
check((h.NightA or h.NightB or 0) > 4, "ночная тема должна вступать в первые секунды")
h, quiet = run(400, "Night")
check(h.NightA and h.NightB and quiet > 20 and quiet < 200, `ночные темы не чередуются с тишиной: тихо {quiet} с`)
run(1, "Pursuit")
local loud = 0
for s in alive do if s.Name == "Pursuit" then loud = s.Volume end end
check(loud >= 0.99, "погоня вступает слишком медленно")
run(5, "Pursuit") only("Pursuit")
run(2, "Night") only("Pursuit") -- тема держится ещё немного
run(8, "Night") only()
run(8, "Hunt") only("Hunt")
run(1, "Pursuit") run(5, "Pursuit") only("Pursuit")
run(5, "") only() -- скример
run(6, "Escape") only("Escape")
Music.sting("Dawn") run(3, "Escape") only("Dawn")
Music.sting("Lost") only("Lost")
run(25, "") only()
run(6, "Lodge") only("Lodge")
run(3, "") ready = false
run(20, "Lodge") Music.sting("Dawn") only() -- набор не пришёл: тишина без ошибок
-- загрузка набора: начинается сама при подключении Sounds, после отказа повторяется
local function fetch(fails)
	local now, asks, queue = 0, {}, {}
	local function resume(co) local ok, d = coroutine.resume(co) assert(ok, d) if coroutine.status(co) ~= "dead" then table.insert(queue, { now + d, co }) end end
	local shared = { WaitForChild = function(_, n) return n end }
	local S = load("src/client/Sounds.luau", {
		game = { GetService = function(_, n)
			return n == "ContentProvider" and { PreloadAsync = function(_, list, f)
				table.insert(asks, list[1].SoundId)
				coroutine.yield(5)
				f(nil, #asks > fails and "Success" or "Failure")
			end } or { WaitForChild = function() return shared end, Shared = shared }
		end },
		Enum = { AssetFetchStatus = { Success = "Success" } }, Instance = { new = function() return {} end }, warn = function() end,
		task = { spawn = function(f) resume(coroutine.create(f)) end, wait = function(d) coroutine.yield(d or 0.03) end },
		require = function(n) return n == "Config" and Config or n == "MusicPack" and Marks or {} end,
	})
	return S, asks, function(till)
		while queue[1] and queue[1][1] <= till do local q = table.remove(queue, 1) now = q[1] resume(q[2]) end
	end
end
local S1, asks1, go1 = fetch(0)
check(asks1[1] == Config.MusicPack and S1.musicPending() and not S1.has("Lodge"), "музыка не качается с самого начала")
go1(6) check(S1.has("Lodge") and not S1.musicPending() and #asks1 == 1, "музыка пришла, а не играет")
local S2, asks2, go2 = fetch(2)
go2(6) check(not S2.musicPending() and not S2.has("Lodge"), "после отказа загрузочный экран ждёт зря")
go2(60) check(S2.has("Lodge") and #asks2 == 3, "после отказа не попробовали ещё раз")
print("Музыка")
print(bad == 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {bad}`)
if bad > 0 then require("@lune/process").exit(1) end
