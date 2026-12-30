-- lune run tests/load.luau — загрузка ночи: не начинается, пока карта меняется, и не держит дольше, чем ждёт сервер.
-- Можно дать путь к скрипту, вынутому из файла игры. Берёт настоящую функцию prepare из клиента и гоняет её на поддельных часах.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local src = fs.readFile(require("@lune/process").args[1] or "src/client/init.client.luau")
local function cut(a, b)
	local i = assert(string.find(src, a, 1, true), a)
	return string.sub(src, i, assert(string.find(src, b, i, true), b) - 1)
end
local code = "local prepId, warm, view = 0, nil, nil\n" .. cut("local function settle(", "local function inRun()") .. cut("local WARM = {", "local handlers:")
	.. "\nreturn { prepare = prepare, warm = function() return warm end, bump = function() prepId += 1 warm = nil end }"
local bad = 0
local function check(ok, what) if not ok then bad += 1 print("  ОШИБКА:", what) end end

local function world(o) -- o: swap — когда встают модели, queue — до какой секунды качаются картинки, fps, spikes — до какой секунды кадры рвутся, first
	local now, sent = 0, nil
	local Decor = setmetatable({}, { __index = function(_, k) return k == "busy" and now < o.swap end })
	local function step(dt) coroutine.yield(dt) end
	local frame = function()
		local dt = 1 / o.fps
		if now < o.spikes and math.floor(now * o.fps) % 5 == 0 then dt = 0.2 end
		step(dt)
		return dt
	end
	local nop = setmetatable({}, { __index = function() return function() end end })
	local env = {
		os = { clock = function() return now end }, task = { wait = function(t) step(math.max(t or 0, 1 / o.fps)) end },
		RunService = { RenderStepped = { Wait = frame } }, Decor = Decor,
		ContentProvider = setmetatable({}, { __index = function() return now < o.queue and 3 or 0 end }),
		HubView = nop, Journal = nop, UI = nop, Sounds = nop, Act = { FireServer = function(_, w) if w == "Ready" then sent = now end end },
		T = function() return "" end, Lang = { of = function() return "" end },
		unhide = function() end, refresh = function() end, workspace = { CurrentCamera = {} }, Enum = { CameraType = {} }, ProximityPromptService = {},
		State = { GetAttribute = function(_, k) return k == "FirstRun" and o.first or k ~= "FirstRun" and 1 or nil end },
		Config = { Nights = { { Name = "", Text = "" } } }, Vector3 = { new = function() return 1 end }, CFrame = { lookAt = function() return {} end },
	}
	local m = luau.load(luau.compile(code), { environment = env, injectGlobals = true })()
	local w = {}
	function w.night(kickAt)
		sent = nil
		local t0, kicked = now, false
		local co = coroutine.create(m.prepare)
		while coroutine.status(co) ~= "dead" and now - t0 < 90 do
			local ok, dt = coroutine.resume(co)
			assert(ok, dt)
			now += dt or 0
			if kickAt and now - t0 > kickAt and not kicked then kicked = true m.bump() end
		end
		return sent and sent - t0, now, m.warm()
	end
	return w
end

for _, fps in { 60, 25 } do
	local t = world({ swap = 8, queue = 9, fps = fps, spikes = 0, first = true }).night()
	check(t and t > 8 + 4 and t < 25, `новичок, модели на 8-й секунде, {fps} кадров: начало на {t}`)
	print(`  новичок, {fps} кадров: {t} с`)
end
local w = world({ swap = 0, queue = 0, fps = 60, spikes = 0 })
local a, b = w.night(), w.night()
print(`  из сторожки: первая ночь {a} с, вторая {b} с`)
check(a and a > 7 and a < 17, `первая ночь из сторожки: {a}`)
check(b and b < 7, `вторая ночь не должна ждать долго: {b}`)
local s = world({ swap = 3, queue = 0, fps = 60, spikes = 18, first = true }).night()
check(s and s > 18, `началось, пока кадры ещё рвутся: {s}`)
for _, fps in { 60, 8 } do
	local t = world({ swap = 1e9, queue = 1e9, fps = fps, spikes = 1e9, first = true }).night()
	check(t and t < 45, `зависшая загрузка новичка, {fps} кадров: {t}`)
	t = world({ swap = 1e9, queue = 1e9, fps = fps, spikes = 1e9 }).night()
	check(t and t < 20, `зависшая загрузка из сторожки, {fps} кадров: {t}`)
end
local x = world({ swap = 1e9, queue = 0, fps = 60, spikes = 0, first = true })
local sent, _, cam = x.night(5)
check(sent == nil and cam == nil, "после отказа ждать камера или ответ остались")
print(bad == 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {bad}`)
if bad > 0 then require("@lune/process").exit(1) end
