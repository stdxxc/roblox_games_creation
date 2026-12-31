-- lune run tests/server.luau — забеги целиком без Studio: сторожка, соло, пати, поимки, выходы игроков.
-- Настоящий код сервера и «мозга» работает на маленькой подделке Roblox с собственными часами.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local V3, CF = roblox.Vector3, roblox.CFrame

---------------------------------------------------------------- часы и задачи
local now, queue, order = 100, {}, 0
local function at(t, f)
	order += 1
	table.insert(queue, { t = t, n = order, f = f })
end
local function resume(co, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		error(debug.traceback(co, tostring(err)), 0)
	end
end
local function thread(f, ...)
	local co = type(f) == "thread" and f or coroutine.create(f)
	resume(co, ...)
	return co
end
local task_ = {
	spawn = thread,
	defer = function(f, ...)
		local a = { ... }
		at(now, function() thread(f, table.unpack(a)) end)
	end,
	delay = function(s, f, ...)
		local a = { ... }
		at(now + s, function() thread(f, table.unpack(a)) end)
	end,
	wait = function(s)
		local co, from = coroutine.running(), now
		at(now + math.max(s or 0, 0.01), function() resume(co, now - from) end)
		return coroutine.yield()
	end,
}

---------------------------------------------------------------- подделка Instance
local function signal()
	local s = { list = {} }
	function s:Connect(f) table.insert(self.list, f) return { Disconnect = function() end } end
	function s:Fire(...) for _, f in table.clone(self.list) do thread(f, ...) end end
	return s
end
local tags = {}
local Inst = {}
local EVENTS = { Triggered = true, OnServerEvent = true, Died = true, CharacterAdded = true, PlayerAdded = true, PlayerRemoving = true, Heartbeat = true }
local function new(class, name, parent, props)
	local o = setmetatable({ _c = {}, _a = {}, _p = { Name = name or class, ClassName = class, Enabled = true }, _e = {} }, Inst)
	for k, v in props or {} do o[k] = v end
	if parent then o.Parent = parent end
	return o
end
local M = {}
Inst.__index = function(o, k)
	if M[k] then return M[k] end
	if EVENTS[k] then
		o._e[k] = o._e[k] or signal()
		return o._e[k]
	end
	if o._p[k] ~= nil then return o._p[k] end
	if k == "Position" and o._p.CFrame then return o._p.CFrame.Position end
	return M.FindFirstChild(o, k)
end
Inst.__newindex = function(o, k, v)
	if k == "Parent" then
		local old = o._p.Parent
		if old then table.remove(old._c, table.find(old._c, o)) end
		if v then table.insert(v._c, o) end
	elseif k == "Position" then
		k, v = "CFrame", CF.new(v)
	end
	o._p[k] = v
end
function M:GetChildren() return table.clone(self._c) end
function M:GetDescendants()
	local out = {}
	for _, c in self._c do
		table.insert(out, c)
		for _, d in c:GetDescendants() do table.insert(out, d) end
	end
	return out
end
function M:FindFirstChild(n, deep) for _, c in deep and self:GetDescendants() or self._c do if c._p.Name == n then return c end end return nil end
function M:FindFirstChildOfClass(n) for _, c in self._c do if c._p.ClassName == n then return c end end return nil end
M.WaitForChild = M.FindFirstChild
function M:IsA(n) return self._p.ClassName == n or (n == "BasePart" and self._p.ClassName == "Part") end
function M:FindFirstAncestorOfClass(n) local p = self._p.Parent while p do if p._p.ClassName == n then return p end p = p._p.Parent end return nil end
function M:FindFirstAncestor(n) local p = self._p.Parent while p do if p._p.Name == n then return p end p = p._p.Parent end return nil end
function M:IsDescendantOf(q) local p = self._p.Parent while p do if p == q then return true end p = p._p.Parent end return false end
function M:GetAttribute(k) return self._a[k] end
function M:SetAttribute(k, v) self._a[k] = v end
function M:AddTag(t) tags[t] = tags[t] or {} table.insert(tags[t], self) end
function M:Destroy() self.Parent = nil end
function M:ClearAllChildren() for _, c in self:GetChildren() do c:Destroy() end end
function M:PivotTo(cf) for _, c in self._c do c.CFrame = cf end self._p.CFrame = cf end
function M:GetPivot() return self._p.CFrame end
function M:Clone()
	local o = new(self._p.ClassName, self._p.Name)
	for _, c in self._c do new(c._p.ClassName, c._p.Name, o, { CFrame = CF.new() }) end
	return o
end

---------------------------------------------------------------- маленькая карта с настоящими точками
local function load(path, env)
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env or { Vector3 = V3, CFrame = CF }, injectGlobals = true })()
end
local json = serde.decode("json", fs.readFile("build/map.json"))
local workspace_ = new("Workspace")
function M:GetServerTimeNow() return 1e9 + now end
local Map, Hub, Storage = new("Folder", "Map", workspace_), new("Folder", "Hub", workspace_), new("ReplicatedStorage")
local function P(name, parent, x, y, z) return new("Part", name, parent, { CFrame = CF.new(x, y, z), Transparency = 0, CanCollide = true, Size = V3.new(8, 8, 8) }) end
local spots, beds = new("Folder", "KeySpots", Map), new("Folder", "GardenSpots", Map)
for _, s in json.spots do P("Spot", spots, s.x, s.y, s.z):SetAttribute("Zone", s.zone) end
for _, g in json.garden do P("Spot", beds, g[1], g[2], g[3]) end
P("Spawn", Map, 0, 1.1, 19) P("MonsterSpawn", Map, 0, 0, 100)
local gate = new("Model", "Gate", Map)
P("PromptPart", gate, 0, 4, 173) P("GateBlock", gate, 0, 4, 174) P("EscapeZone", gate, 0, 4, 200) P("Lock", new("Folder", "Locks", gate), 0, 4, 173)
P("Spawn", Hub, 0, 1, -1414.5)
local padsF = new("Folder", "Pads", Hub)
for i, q in { { "Solo", 1, 17, -1 }, { "Solo", 1, 19, 8.5 }, { "Duo", 2, 10, 13.6 }, { "Duo", 2, -10, 13.6 }, { "Party", 4, -18.6, 8.2 }, { "Custom", 6, -17.6, -3.4 } } do
	local m = new("Model", q[1] .. i, padsF)
	m:SetAttribute("Kind", q[1]) m:SetAttribute("Max", q[2]) m:SetAttribute("Radius", q[2] > 2 and 4.5 or 3.4)
	P("Spot", m, q[3], 1, -1400 + q[4])
end
local h = json.hides[1]
local hide = new("Model", "Hide", Map)
for _, n in { "PromptPart", "Exit", "Inside", "View" } do P(n, hide, h[1], h[2] + 3, h[3]) end
hide:SetAttribute("Kind", "Closet")
hide:AddTag("HideSpot")
local shared = new("Folder", "Shared", Storage)
local modules = { Config = load("src/shared/Config.luau"), Nav = load("src/shared/Nav.luau"), Rules = load("src/shared/Rules.luau"), Acts = load("src/shared/Acts.luau"), NavData = load("src/shared/NavData.luau"), Sight = false, MonsterBrain = load("src/server/MonsterBrain.luau") }
local Config = modules.Config
local place = require("@lune/process").args[1]
local from = place or "src"
modules.Places = load(from .. "/shared/Places.luau")
modules.Errands, modules.Progress = false, false
for n in modules do new("ModuleScript", n, shared) end
-- предметы побочных дел: настоящая папка из assets
local function copy(real, parent)
	local isPart = real:IsA("BasePart")
	local o = new(real.ClassName, real.Name, parent, isPart and { CFrame = real.CFrame, Size = real.Size, Transparency = real.Transparency } or nil)
	for k, v in real:GetAttributes() do o:SetAttribute(k, v) end
	for _, t in real:GetTags() do o:AddTag(t) end
	for _, c in real:GetChildren() do copy(c, o) end
	return o
end
local Extras
for _, r in roblox.deserializeModel(fs.readFile("assets/Extras.rbxmx")) do Extras = copy(r, workspace_) end
P("Shaft", new("Model", "Key", new("Folder", "Props", Storage)), 0, 0, 0)

---------------------------------------------------------------- игроки и службы
local Players = new("Players")
local heard = {} -- что сервер сказал каждому
function M:GetPlayers() return self:GetChildren() end
function M:GetPlayerByUserId(id) for _, p in self:GetChildren() do if p.UserId == id then return p end end return nil end
function M:GetJoinData() return { TeleportData = self._p.Teleport } end
function M:LoadCharacterAsync()
	local ch = new("Model", self.Name)
	new("Part", "HumanoidRootPart", ch, { CFrame = self.RespawnLocation.CFrame + V3.new(0, 3, 0), Size = V3.new(2, 2, 1), AssemblyLinearVelocity = V3.new(), Transparency = 1, Anchored = false })
	new("Humanoid", "Humanoid", ch, { Health = 100, HipHeight = 2 })
	self._p.Character = ch
	self.CharacterAdded:Fire(ch)
end
function M:FireClient(plr, what, ...) table.insert(heard[plr], { what, ... }) end
local friends = false
function M:IsFriendsWithAsync() task_.wait(0.3) return friends end
local RunService = new("RunService")
local studio = true
function M:IsStudio() return studio end
local teleports = {}
local Teleport = new("TeleportService")
function M:TeleportAsync(_, list, opt) table.insert(teleports, { list = list, data = opt.data }) end
function M:SetTeleportData(d) rawset(self, "data", d) end
local Physics = { RegisterCollisionGroup = function() end, CollisionGroupSetCollidable = function() end }
local Collection = { GetTagged = function(_, t) return table.clone(tags[t] or {}) end }
local wall = false -- «стена» между игроком и всем остальным
function M:Raycast(from, d) return wall and { Position = from + d * 0.5 } or nil end
-- модель Садовника: первая попытка срывается, вторая отдаёт сетку с костями в 3 раза крупнее нужного
local loads, scaled, kitLoads = 0, 0, 0
local Insert = { LoadAsset = function(_, id)
	if id == modules.Config.KitModel then -- набор карты: тоже со второй попытки, одна модель лежит внутри другой
		kitLoads += 1
		if kitLoads == 1 then error("HTTP 500") end
		local got = new("Model", "Kit")
		new("Decal", "Decal", new("MeshPart", "B", new("MeshPart", "A", new("Model", "Inner", got))))
		new("MeshPart", "C", got)
		return got
	end
	loads += 1
	assert(id == modules.Config.GardenerModel, "загружается не та модель")
	if loads == 1 then error("HTTP 500") end
	local got = new("Model", "Gardener")
	local mesh = new("MeshPart", "Gardener", got)
	local pelvis = new("Bone", "Pelvis", new("Bone", "Root", mesh), { WorldPosition = V3.new(0, 12, 0.09) })
	new("Bone", "ArmL", pelvis, { WorldPosition = V3.new(-2.58, 19.2, 0.36) })
	return got
end }
function M:ScaleTo(k) scaled = k end
M.FindFirstChildWhichIsA = function(self, class) for _, d in self:GetDescendants() do if d.ClassName == class then return d end end return nil end
local events = {} -- что ушло в аналитику
local Stats = {}
for _, m in { "LogOnboardingFunnelStepEvent", "LogFunnelStepEvent", "LogCustomEvent" } do
	Stats[m] = function(_, plr, ...) table.insert(events, { m = m, plr = plr, ... }) end
end
-- хранилище дневника и значки
local journals, awarded, dataDown = {}, {}, false
local function journal()
	if dataDown then error("хранилище не отвечает") end
	return {
		GetAsync = function(_, k) task_.wait(0.2) return journals[k] and serde.decode("json", journals[k]) end,
		UpdateAsync = function(_, k, f) task_.wait(0.2) journals[k] = serde.encode("json", f(journals[k] and serde.decode("json", journals[k]))) end,
	}
end
local services = { DataStoreService = { GetDataStore = journal }, BadgeService = { AwardBadgeAsync = function(_, id, badge) table.insert(awarded, `{id}:{badge}`) end }, AnalyticsService = Stats, InsertService = Insert, Players = Players, ReplicatedStorage = Storage, RunService = RunService, TeleportService = Teleport, PhysicsService = Physics, CollectionService = Collection }
local game_ = { GetService = function(_, n) return services[n] end, PrivateServerId = "", PrivateServerOwnerId = 0, PlaceId = 1, BindToClose = function() end }
local RandomNew = { new = function()
	return {
		NextNumber = function(_, a, b) return a and a + math.random() * (b - a) or math.random() end,
		NextInteger = function(_, a, b) return math.random(a, b) end,
		Shuffle = function(_, l) for i = #l, 2, -1 do local j = math.random(i) l[i], l[j] = l[j], l[i] end end,
	}
end }
local any_ = setmetatable({}, { __index = function(s) return s end })
modules.Sight = load("src/shared/Sight.luau", { game = game_, workspace = workspace_, Vector3 = V3, RaycastParams = { new = function() return {} end }, Enum = any_, task = task_ })
local clock = setmetatable({ clock = function() return now end }, { __index = os })
local warned = 0
modules.Lobby = load("src/server/Lobby.luau", { game = game_, workspace = workspace_, Vector3 = V3, CFrame = CF, task = task_ })
modules.Analytics = load("src/server/Analytics.luau", { game = game_, os = clock, task = task_, print = function() end, warn = function() warned += 1 end })
-- lune run tests/server.luau папка — проверить серверные скрипты, слитые для плейса (там ещё Save и Invites)
local invitedBy = {} -- игрок -> номер того, кто позвал
modules.Save = { load = function() return false, nil end, finished = function() end, leave = function() end }
modules.Invites = { read = function(p) return invitedBy[p.Name], nil, false end }
if place then
	modules.Config = load(place .. "/shared/Config.luau")
	Config = modules.Config
	modules.Analytics = load(place .. "/server/Analytics.luau", { game = game_, os = clock, task = task_, print = function() end, warn = function() warned += 1 end })
end
local function need(m) return modules[type(m) == "string" and m or m.Name] end
local extraEnv = {
	Vector3 = V3, CFrame = CF, Color3 = roblox.Color3, game = game_, workspace = workspace_, task = task_, os = clock, Enum = any_, require = need, warn = function() warned += 1 end,
	Instance = { new = function(c) return new(c, c, nil, { CFrame = c == "Part" and CF.new() or nil }) end }, script = { Parent = shared },
}
modules.Progress = load(from .. "/server/Progress.luau", extraEnv)
modules.Errands = load(from .. "/server/Errands.luau", extraEnv)
load(place and place .. "/server/init.luau" or "src/server/init.server.luau", {
	Vector3 = V3, CFrame = CF, game = game_, workspace = workspace_, task = task_, os = clock, Random = RandomNew, Enum = any_,
	Instance = { new = function(c) return new(c, c, nil, { CFrame = c == "Part" and CF.new() or nil }) end },
	RaycastParams = { new = function() return {} end },
	script = { MonsterBrain = "MonsterBrain", Analytics = "Analytics", Lobby = "Lobby", Save = "Save", Invites = "Invites", Errands = "Errands", Progress = "Progress" },
	warn = function(...) error("warn: " .. table.concat({ ... }, " ")) end,
	require = function(m) return modules[type(m) == "string" and m or m.Name] end,
})
local State, Act = Storage:FindFirstChild("GameState"), Storage:FindFirstChild("Act")

---------------------------------------------------------------- управление
local function run(sec, stop)
	local till = now + sec
	while now < till do
		now += 0.05
		table.sort(queue, function(a, b) return a.t == b.t and a.n < b.n or a.t < b.t end)
		while queue[1] and queue[1].t <= now do
			table.remove(queue, 1).f()
			table.sort(queue, function(a, b) return a.t == b.t and a.n < b.n or a.t < b.t end)
		end
		RunService.Heartbeat:Fire(0.05)
		if stop and stop() then return true end
	end
	return false
end
local ids = 0
local function join(name, data)
	ids += 1
	local p = new("Player", name, nil, { UserId = ids, DisplayName = name, Teleport = data })
	heard[p] = {}
	p.Parent = Players
	Players.PlayerAdded:Fire(p)
	Act.OnServerEvent:Fire(p, "Loaded")
	return p
end
local function leave(p) -- как в Roblox: событие приходит раньше, чем игрок пропадает из списка
	Players.PlayerRemoving:Fire(p)
	p.Parent = nil
end
local function act(p, ...) Act.OnServerEvent:Fire(p, ...) end
local function S(k) return State:GetAttribute(k) end
local function root(p) return p.Character:FindFirstChild("HumanoidRootPart") end
local function where(p) return root(p).Position.Z < -1000 and "сторожка" or "сад" end
local function said(p, what)
	for _, m in heard[p] do if m[1] == what then return m end end
	return nil
end
local fails = 0
local function check(ok, msg)
	if not ok then
		fails += 1
		print("  ОШИБКА: " .. msg)
	end
end
local function pad(name) return padsF:FindFirstChild(name) end
local function stand(p, name) root(p).CFrame = CF.new(pad(name).Spot.Position + V3.new(0, 3, 0)) run(0.4) end -- 3 — от пола до середины тела
local function off(p) root(p).CFrame = CF.new(0, 4, -1414) run(0.4) end
local function start(who, list)
	if not who:GetAttribute("Pad") then -- одному — круг соло, отряду — своя пати
		for _, p in list do stand(p, #list == 1 and "Solo1" or "Custom6") end
	end
	act(who, "Start")
	check(S("Phase") == "Starting", "забег не начался: " .. S("Phase"))
	for _, p in list do
		check(said(p, "Prepare") ~= nil, p.Name .. " не получил команду прогрузиться")
		act(p, "Ready")
	end
	run(0.5)
	for _, p in list do check(p:GetAttribute("Pad") == nil, p.Name .. " остался записан в круг") end
	check(S("Phase") == "Playing", "после загрузки всех забег не пошёл")
	for _, p in list do check(where(p) == "сад", p.Name .. " не в саду") end
end
local gardener = workspace_:FindFirstChild("GardenerRoot")
local function getCaught(p) -- подойти к Садовнику и дождаться поимки
	return run(90, function()
		if root(p) and not p:GetAttribute("Caught") then
			root(p).CFrame = gardener.CFrame * CF.new(0, 3, -2)
		end
		return p:GetAttribute("Caught") == true
	end)
end
local function takeKeys(p)
	for _, k in workspace_.Keys:GetChildren() do k.Shaft.ProximityPrompt.Triggered:Fire(p) end
end
local function away(p) root(p).CFrame = CF.new(500, 4, 500) end
local function goFree(p)
	Map.Gate.PromptPart.ProximityPrompt.Triggered:Fire(p)
	root(p).CFrame = CF.new(0, 4, 200)
	run(0.2)
end

---------------------------------------------------------------- проверки
print("Забег: соло")
local a = join("Аня")
check(a.DevTouchMovementMode ~= nil, "сервер не отдал управление на телефоне нашему джойстику")
check(where(a) == "сторожка" and S("Phase") == "Hub", "новый игрок не в сторожке")
act(a, "Night", 0)
start(a, { a })
check(S("KeysTotal") == 6 and S("Lives") == 5, "ночь 0: неверные ключи или возрождения")
check(not getCaught(a), "ночь 0: Садовник поймал игрока")
Map.Gate.PromptPart.ProximityPrompt.Triggered:Fire(a)
check(not S("GateOpen"), "калитка открылась без ключей")
wall = true
takeKeys(a)
check(S("Keys") == 0, "ключ взят сквозь стену")
wall = false
takeKeys(a)
check(S("Keys") == 6, "ключи не засчитались")
goFree(a)
check(S("Phase") == "Won", "побег не засчитан")
run(Config.ReturnDelay + 1)
check(S("Phase") == "Hub" and where(a) == "сторожка" and not a:GetAttribute("InRun"), "после победы не вернулся в сторожку")

act(a, "Night", 1)
start(a, { a })
local lives = S("Lives")
check(getCaught(a) and S("Lives") == lives - 1, "поимка не сняла возрождение")
run(Config.RespawnDelay + 0.5)
check(not a:GetAttribute("Caught") and where(a) == "сад", "не возродился в саду")
-- прячется у него на глазах: вытаскивает, и клиент узнаёт откуда
local seen = run(90, function()
	root(a).CFrame = gardener.CFrame * CF.new(0, 3, -9)
	return gardener:GetAttribute("State") == "Chase"
end)
check(seen, "не заметил игрока прямо перед собой")
heard[a] = {}
root(a).CFrame = hide.Exit.CFrame
hide.PromptPart.ProximityPrompt.Triggered:Fire(a)
check(a:GetAttribute("Hidden") and said(a, "Hide"), "не спрятался")
check(run(90, function() return a:GetAttribute("Caught") == true end), "не вытащил из укрытия")
local got = said(a, "Caught")
check(got and got[4] and got[4].kind == "Closet" and (got[4].at.Position - hide.Inside.Position + V3.new(0, 3, 0)).Magnitude < 0.01, "клиент не узнал, из какого укрытия вытащили")
check(not said(a, "Unhide"), "камера вышла из укрытия до сцены")
check(gardener:GetAttribute("Grab") == true, "остальные не увидят, что он кого-то тащит")
run(Config.RespawnDelay + 0.2)
check(a:GetAttribute("Caught"), "возродился, не дождавшись конца сцены")
run(1.2)
check(not a:GetAttribute("Caught") and not a:GetAttribute("Hidden") and where(a) == "сад" and not gardener:GetAttribute("Grab"), "не возродился после сцены")
act(a, "Quit")
run(0.2)
check(S("Phase") == "Hub" and where(a) == "сторожка", "выход в сторожку не сработал")

act(a, "Night", 5)
start(a, { a })
check(S("Lives") == 0 and getCaught(a) and a:GetAttribute("Out"), "ночь 5: должна быть одна попытка")
run(4)
check(S("Phase") == "Lost", "поражение не засчитано")
run(Config.ReturnDelay + 1)
check(S("Phase") == "Hub" and not a:GetAttribute("Out") and where(a) == "сторожка", "после поражения не вернулся")

print("Забег: пати")
local b, c = join("Боря"), join("Вика")
local function count(name) return pad(name):GetAttribute("Count") end
local function told(p, t) for _, m in heard[p] do if m[1] == "Toast" and string.find(m[2], t, 1, true) then return true end end return false end
stand(a, "Solo1") stand(b, "Solo1")
check(a:GetAttribute("Pad") == "Solo1" and b:GetAttribute("Pad") == nil and count("Solo1") == 1 and told(b, "full"), "в круг соло встали двое")
run(2)
local said1 = #heard[b]
run(2)
check(#heard[b] == said1, "отказ повторяется без конца")
off(a) run(0.5)
check(count("Solo1") == 0 and b:GetAttribute("Pad") == nil, "вышел из круга, а записан; или второго пустили без шага наружу")
off(b) stand(b, "Solo1")
check(b:GetAttribute("Pad") == "Solo1", "освободившийся круг не пускает")
act(b, "Leave") run(0.5)
local gap = root(b).Position - pad("Solo1").Spot.Position
check(b:GetAttribute("Pad") == nil and V3.new(gap.X, 0, gap.Z).Magnitude > 4, "кнопка «Выйти» не вывела из круга")
stand(a, "Duo3") act(a, "Start") run(0.3)
check(S("Phase") == "Hub", "круг на двоих начал с одним")
stand(b, "Duo3") stand(c, "Duo3")
check(count("Duo3") == 2 and c:GetAttribute("Pad") == nil and pad("Duo3"):GetAttribute("Leader") == a.UserId, "круг на двоих: не те люди или главный")
check(pad("Duo3"):GetAttribute("Ends") > 1e9 + now + 40, "отсчёт не начался")
off(a)
check(pad("Duo3"):GetAttribute("Leader") == b.UserId and pad("Duo3"):GetAttribute("Ends") == 0, "ушёл главный: нет нового или отсчёт идёт с одним")
off(b) off(c)
stand(a, "Custom6") act(a, "Size", 99)
check(pad("Custom6"):GetAttribute("Max") == 6, "своя пати больше предела")
act(a, "Size", 0 / 0) act(a, "Size", "много") act(a, "Size", 1)
check(pad("Custom6"):GetAttribute("Max") == 2, "размер своей пати не меняется")
act(a, "Friends", true)
stand(b, "Custom6") run(1)
check(b:GetAttribute("Pad") == nil and told(b, "friends of"), "чужого пустили в пати для друзей")
friends = true off(b) stand(b, "Custom6") run(1) -- ответ Roblox приходит не сразу
check(b:GetAttribute("Pad") == "Custom6", "друга не пустили")
stand(c, "Custom6")
check(c:GetAttribute("Pad") == nil, "вошёл лишний")
act(b, "Size", 6) act(b, "Friends", false)
check(pad("Custom6"):GetAttribute("Max") == 2 and pad("Custom6"):GetAttribute("Friends") == true, "настройки меняет не главный")
act(a, "Size", 3) act(a, "Friends", false) off(c) stand(c, "Custom6")
check(count("Custom6") == 3 and pad("Custom6"):GetAttribute("Leader") == a.UserId, "пати из трёх не собралась")
act(a, "Night", 4) act(b, "Night", 0) run(0.3)
check(pad("Custom6"):GetAttribute("Night") == 4, "ночь круга — не ночь главного")
act(b, "Start") run(0.3)
check(S("Phase") == "Hub", "забег начал не главный")
start(a, { a, b, c })
check(S("Night") == 4 and S("Mode") == "Party", "ночь взята не у главного")
check(S("KeysTotal") == 12 and S("Lives") == 3, `пати из 3 на ночи 4: ключей {S("KeysTotal")}, возрождений {S("Lives")}`)
act(a, "Night", 0)
check(S("Night") == 4, "ночь поменялась посреди забега")
away(a) away(b) away(c)
for i, p in { b, c, b } do
	check(getCaught(p) and S("Lives") == 3 - i, "запас возрождений не общий")
	run(Config.RespawnDelay + 0.5)
	away(p)
end
check(getCaught(b) and b:GetAttribute("Out"), "без запаса игрок должен выбыть")
run(4)
check(S("Phase") == "Playing", "забег кончился, хотя двое ещё в саду")
local d = join("Гена")
check(where(d) == "сторожка", "опоздавший не в сторожке")
stand(d, "Solo1") act(d, "Start")
check(S("Phase") == "Playing" and #teleports == 0 and said(d, "Toast") ~= nil, "Studio: нет ответа «сад занят»")
studio = false
run(2)
act(d, "Night", 2) act(d, "Start") run(0.3)
check(d:GetAttribute("Pad") == nil, "уезжает, а числится в круге")
check(#teleports == 1 and teleports[1].data.night == 2 and teleports[1].list[1] == d, "нет переезда на отдельный сервер")
studio = true
away(a) away(c)
takeKeys(a)
check(S("Keys") == 12, "ключи отряда не общие")
goFree(a)
check(a:GetAttribute("Escaped") and S("Phase") == "Playing", "побег одного не должен закончить забег")
run(Config.LastChance + 1)
check(S("Phase") == "Won", "время на побег остальных не ограничено")
run(Config.ReturnDelay + 1)
for _, p in { a, b, c } do check(where(p) == "сторожка" and not p:GetAttribute("InRun"), p.Name .. " не вернулся") end

print("Побочные дела")
do
	local Items = workspace_.Items
	local function ask(o) return (o:FindFirstChild("PromptPart") or o):FindFirstChild("ProximityPrompt") end
	local function use(p, o) ask(o).Triggered:Fire(p) end
	local function onMap(kind) local n = 0 for _, m in Items:GetChildren() do if m.Name == kind then n += 1 end end return n end
	local function pick(p, kind, n)
		for _, m in Items:GetChildren() do
			if n > 0 and m.Name == kind then n -= 1 m:GetChildren()[1].ProximityPrompt.Triggered:Fire(p) end
		end
	end
	local function have(p, id) return table.find(string.split(p:GetAttribute("Marks") or "", ","), id) ~= nil end
	local function got(p, id) return table.find(string.split(p:GetAttribute("Found") or "", ","), tostring(id)) ~= nil end
	local function open() local n = 0 for _, m in Extras.Burrows:GetChildren() do if ask(m).Enabled then n += 1 check(m.Hole.Transparency == 0, "нора открыта, а дыры не видно") end end return n end
	local function paper(id) for _, n in Extras.Notes:GetChildren() do if n:GetAttribute("NoteId") == id then return n end end return nil end
	local function untilHunts(p) away(p) run(40, function() return gardener:GetAttribute("State") == "Patrol" end) end
	local p = join("Тимур")
	run(1)

	stand(p, "Solo2") act(p, "Night", 0) start(p, { p }) -- спокойная ночь: дела есть, нор и бутылок нет
	check(open() == 0 and onMap("Bottle") == 0 and onMap("Flash") == 0 and onMap("Scrap") == 4, "ночь 0: лишние норы или предметы")
	check(S("KeysHouse") + S("KeysYard") + S("KeysMaze") == 6, "счётчики мест не сходятся с числом ключей")
	use(p, Extras.Bell) use(p, Extras.Scarecrow) use(p, Extras.Well)
	run(3)
	check(not have(p, "Bell"), "ночь 0: отвлекли того, кто и не охотится")
	check((p:GetAttribute("Flashes") or 0) == 0 and not got(p, 20), "ночь 0: колодец дал вспышку или позднюю записку")
	run(Config.Moths[0] + 2, function() return said(p, "Moths") ~= nil end)
	local fly = said(p, "Moths")
	check(fly ~= nil and #fly[2] > 1, "мотыльки не прилетели")
	act(p, "Quit") run(0.3)
	check(#Items:GetChildren() == 0 and p:GetAttribute("Bottles") == nil, "после выхода остались предметы")

	stand(p, "Solo2") act(p, "Night", 2) start(p, { p })
	local lives = S("Lives")
	for id, n in Config.Notes do
		local q = paper(id)
		if q then
			local there = 2 >= (n.Night or 0)
			check(ask(q).Enabled == there and (q.Transparency == 0) == there, `записка {id}: не та ночь`)
		end
	end
	use(p, paper(16))
	check(not got(p, 16), "прочитал записку, которой этой ночью нет")
	heard[p] = {}
	for _, id in { 6, 7, 8, 9, 10, 11, 12 } do use(p, paper(id)) end
	check(got(p, 6) and got(p, 12) and said(p, "Note") and not have(p, "Reader"), "записка не попала в дневник")
	use(p, paper(6))
	check(not have(p, "Reader"), "одна записка засчитана дважды")
	use(p, paper(14))
	check(have(p, "Reader") and said(p, "Mark") ~= nil, "восемь записок, а достижения нет")

	check(not ask(Extras.Grave).Enabled, "цветов нет, а положить можно")
	use(p, Extras.Grave) check(S("Lives") == lives, "возрождение за пустые руки")
	use(p, Extras.Flowers) use(p, Extras.Grave) use(p, Extras.Grave)
	check(S("Lives") == lives + 1 and have(p, "Flowers"), "цветы на могиле: награда не та")

	check(not ask(Extras.Frame).Enabled, "портрет собирают без обрывков")
	local function shown() -- какие куски картины видны
		local out = {}
		for _, q in Extras.Frame:GetDescendants() do if string.find(q.Name, "^Scrap%d$") and q.Transparency == 0 then table.insert(out, string.sub(q.Name, 6)) end end
		table.sort(out)
		return table.concat(out)
	end
	check(shown() == "", "рама в начале ночи не пустая")
	pick(p, "Scrap", 1)
	use(p, Extras.Frame)
	check(shown() == "1" and not ask(Extras.Frame).Enabled and not have(p, "Portrait"), "один обрывок не встал в раму")
	pick(p, "Scrap", 2)
	use(p, Extras.Frame)
	check(shown() == "134" and not have(p, "Portrait"), "Садовник должен появляться на портрете последним: " .. shown())
	pick(p, "Scrap", 1)
	check(S("Scraps") == 4 and ask(Extras.Frame).Enabled, "обрывки не засчитались")
	use(p, Extras.Frame)
	check(shown() == "1234" and not ask(Extras.Frame).Enabled, "портрет собран не весь: " .. shown())
	check(#string.split(S("Marked"), ";") == S("KeysTotal") and got(p, 19) and have(p, "Portrait"), "портрет не отметил ключи или не дал записку")
	workspace_.Keys:GetChildren()[1].Shaft.ProximityPrompt.Triggered:Fire(p)
	check(#string.split(S("Marked"), ";") == S("KeysTotal") - 1, "взятый ключ остался отмечен")

	use(p, Extras.Scarecrow)
	check(S("Point") ~= nil and not ask(Extras.Scarecrow).Enabled, "пугало никуда не показывает")
	run(21) check(S("Point") == nil, "пугало так и осталось показывать")

	check(onMap("Bottle") == Config.Items.Bottles and onMap("Flash") == Config.Items.Flashes, "не то число бутылок или вспышек")
	pick(p, "Bottle", 5)
	check(p:GetAttribute("Bottles") == Config.Items.MaxBottles and onMap("Bottle") == Config.Items.Bottles - Config.Items.MaxBottles, "унёс больше бутылок, чем можно")
	act(p, "Throw", "вбок") act(p, "Throw", V3.new(0 / 0, 0, 0)) act(p, "Throw", V3.new(1e9, 0, 0)) act(p, "Throw")
	check(p:GetAttribute("Bottles") == Config.Items.MaxBottles, "бросок по испорченной команде")
	untilHunts(p)
	root(p).CFrame = CF.new(0, 4, 30)
	local near
	for _ = 1, 3 do -- бросаем, когда он рядом, но не гонится
		near = run(120, function()
			local d = gardener.CFrame.Position
			root(p).CFrame = CF.new(d + V3.new(0, 60, 0)) -- над ним: не видит
			return gardener:GetAttribute("State") == "Patrol"
		end)
		act(p, "Throw", V3.new(0, 0, 1)) run(3.5)
	end
	check(p:GetAttribute("Bottles") == 0 and said(p, "Bottle") ~= nil, "бутылка не бросается")
	check(near and have(p, "Bottle"), "бутылка его не отвлекает")

	untilHunts(p)
	use(p, Extras.Bell) run(2)
	check(have(p, "Bell") and gardener:GetAttribute("State") == "Investigate", "колокол его не зовёт")
	check(not ask(Extras.Bell).Enabled, "в колокол можно звонить без остановки")
	run(Config.Errands.Rest + 1) check(ask(Extras.Bell).Enabled, "колокол больше не звонит")

	local n = open()
	check(n == S("Burrows") and n == modules.Rules.monster(Config, 2).Burrows, `нор открыто {n}`)
	for _, m in Extras.Burrows:GetChildren() do if ask(m).Enabled and S("Burrows") > n - 4 then use(p, m) end end
	check(open() == n - 4 and have(p, "Burrows"), "норы не засыпаются")

	use(p, Extras.Well) -- вспышка из колодца
	check(p:GetAttribute("Flashes") == 1, "в колодце нет вспышки")
	pick(p, "Flash", 1) check(p:GetAttribute("Flashes") == 1, "унёс две вспышки")
	lives = S("Lives")
	local used = run(120, function()
		root(p).CFrame = gardener.CFrame * CF.new(0, 3, -2)
		return p:GetAttribute("Flashes") == 0
	end)
	check(used and not p:GetAttribute("Caught") and S("Lives") == lives and have(p, "Flash") and said(p, "Flashed"), "вспышка не спасла")
	local spot = gardener.CFrame.Position
	run(3) check((gardener.CFrame.Position - spot).Magnitude < 1 and not p:GetAttribute("Caught"), "ослеплённый идёт или хватает")
	check(getCaught(p), "после вспышки он больше не ловит")
	run(Config.RespawnDelay + 1.5)

	use(p, Extras.MusicBox)
	check(have(p, "Errands"), "все дела сделаны, а достижения нет")
	takeKeys(p) goFree(p)
	check(have(p, "Out1") and not have(p, "Out3") and not have(p, "Clean"), "достижения за побег не те")
	run(Config.ReturnDelay + 1)
	local saved = serde.decode("json", journals["j" .. p.UserId])
	check(table.find(saved.marks, "Flash") and table.find(saved.notes, "19"), "дневник не сохранился")
	leave(p) run(1)
	-- вернулся: дневник на месте; хранилище помнит и то, чего нет на этом сервере
	journals["j" .. p.UserId] = serde.encode("json", { notes = { "1" }, marks = { "Out5", "Flash" } })
	local ids, flash, first = {}, 0, Config.Marks[1].Badge
	for _, m in Config.Marks do
		check(m.Badge == 0 or (m.Badge % 1 == 0 and m.Badge < 2 ^ 53 and not ids[m.Badge]), `номер значка {m.Id} не годится`)
		ids[m.Badge] = true
		if m.Id == "Flash" then flash = m.Badge end
	end
	check(flash ~= 0 and table.find(awarded, `{p.UserId}:{first}`) and table.find(awarded, `{p.UserId}:{flash}`), "значки первого забега не выданы")
	table.clear(awarded)
	Config.Marks[1].Badge = 77
	p.Parent = Players Players.PlayerAdded:Fire(p) run(1)
	check(have(p, "Out5") and got(p, 1), "дневник не загрузился")
	act(p, "Loaded")
	stand(p, "Solo2") act(p, "Night", 3) start(p, { p }) away(p)
	use(p, paper(13))
	takeKeys(p) goFree(p)
	check(have(p, "Clean") and have(p, "Fast") and have(p, "Out3"), "побег без поимок не отмечен")
	run(0.1)
	-- полученное раньше выдаётся при входе, новое — сразу; каждый значок ровно один раз и ничего лишнего
	local due = 0
	for _, m in Config.Marks do
		if m.Badge ~= 0 and have(p, m.Id) then
			due += 1
			check(table.find(awarded, `{p.UserId}:{m.Badge}`), "значок не выдан: " .. m.Id)
		end
	end
	check(have(p, "Out1") and have(p, "Flash") and due == #awarded, `значков выдано {#awarded}, а положено {due}`)
	run(Config.ReturnDelay + 1)
	saved = serde.decode("json", journals["j" .. p.UserId])
	check(table.find(saved.notes, "1") and table.find(saved.notes, "13") and table.find(saved.marks, "Out5"), "запись стёрла прежний дневник")
	leave(p) run(1)
	-- хранилище лежит: играть можно, чужого не затираем
	dataDown = true
	local q = join("Уля") run(10)
	stand(q, "Solo2") act(q, "Night", 5) start(q, { q })
	check(open() == modules.Rules.monster(Config, 5).Burrows, "ночь 5: не то число нор")
	use(q, Extras.Flowers) use(q, Extras.Grave)
	check(S("Lives") == 0 and q:GetAttribute("Flashes") == 1, "ночь 5: за цветы должна быть вспышка")
	act(q, "Quit") run(10)
	dataDown = false
	leave(q) run(1)
	check(journals["j" .. q.UserId] == nil, "записал дневник, не прочитав старый")
	warned = 0
	Config.Marks[1].Badge = first
end

print("Забег: выходы игроков")
start(a, { a, b, c })
leave(a)
run(0.2)
check(S("Phase") == "Playing", "уход главного сорвал забег")
act(b, "Quit") act(c, "Quit")
run(0.2)
check(S("Phase") == "Hub", "забег не закрылся, когда все вышли")
start(b, { b, c })
leave(b) leave(c)
run(0.2)
check(S("Phase") == "Hub", "пустой забег не закрылся")
-- отсчёт в круге на двоих начинает забег сам, если место одно, а желающих двое
local w1, w2 = join("Лена"), join("Миша")
run(0.3) stand(w1, "Party5") stand(w2, "Party5")
act(w1, "Night", 2)
run(Config.Lobby.Wait + 0.5)
check(S("Phase") == "Starting" and S("Night") == 2 and w2:GetAttribute("InRun"), "отсчёт кончился, а забег не начался")
leave(w1) leave(w2)
run(0.3)
check(S("Phase") == "Hub" and count("Party5") == 0, "ушедшие числятся в круге")
stand(d, "Solo2") act(d, "Start")
run(19)
check(S("Phase") == "Starting", "не ждёт загрузки")
run(2)
check(S("Phase") == "Playing", "зависший игрок держит забег вечно")
leave(d)

if place then
	print("Приглашения")
	local m1 = join("Хозяин")
	invitedBy["Гость"] = m1.UserId
	stand(m1, "Duo3")
	local m2 = join("Гость")
	run(4)
	check(m2:GetAttribute("Pad") == "Duo3" and told(m1, "is in your circle"), "друга не поставили в круг к хозяину")
	off(m1) off(m2) run(0.5)
	check(m2:GetAttribute("Pad") == nil and count("Duo3") == 0, "друг вышел, а его вернули в круг")
	invitedBy["Второй"] = m1.UserId
	local m3 = join("Второй")
	run(10)
	check(m3:GetAttribute("Pad") == nil and told(m1, "is here") and told(m3, "is here"), "друзьям не сказали встать вместе")
	stand(m1, "Party5") run(0.5)
	check(m3:GetAttribute("Pad") == "Party5" and m2:GetAttribute("Pad") == nil, "хозяин встал в круг, а друг остался снаружи")
	leave(m1) leave(m2) leave(m3)
	run(1)
end

print("Забег: отдельный сервер")
game_.PrivateServerId = "x"
local e = join("Даша", { night = 2, mode = "Party", count = 2 })
run(3)
check(S("Phase") == "Hub", "начал, не дождавшись напарника")
local f = join("Егор", { night = 2, mode = "Party", count = 2 })
run(1)
check(S("Phase") == "Starting" and S("Night") == 2, "не начал, когда все приехали")
act(e, "Ready") act(f, "Ready")
run(0.5)
check(S("Phase") == "Playing" and S("Mode") == "Party", "забег на отдельном сервере не пошёл")
leave(e) leave(f)
run(1)
leave(join("Мусор", { night = "плохо", mode = {}, count = 0 / 0, played = { [tostring(ids + 1)] = "много" } }))
run(46)
local mapKit = Storage:FindFirstChild("Kit")
assert(mapKit and kitLoads == 2 and #mapKit:GetChildren() == 3 and #mapKit:GetDescendants() == 3 and mapKit:GetAttribute("Count") == 3, "набор карты не разложен")
local rig = Storage:FindFirstChild("GardenerRig")
check(loads == 2 and rig ~= nil and rig:FindFirstChild("Mesh") ~= nil, "модель Садовника не дошла до игроков со второй попытки")
check(rig ~= nil and rig:GetAttribute("Bones") == 3 and math.abs(scaled - 1 / 3) < 0.01, "у модели Садовника не тот размер или число костей")
game_.PrivateServerId = ""

print("Аналитика")
studio = false
-- события игрока одной строкой; what: "Onboarding", "Time played", "Run" или имя события
local function log(p, what)
	local out = {}
	for _, q in events do
		if q.plr == p then
			if q.m == "LogOnboardingFunnelStepEvent" and what == "Onboarding" then
				table.insert(out, q[1])
			elseif q.m == "LogFunnelStepEvent" and q[1] == what then
				table.insert(out, q[3])
			elseif q.m == "LogCustomEvent" and q[1] == what then
				local f = q[3] or {}
				table.insert(out, table.concat({ f.CustomField01, f.CustomField02, f.CustomField03 }, "/"))
			end
		end
	end
	return table.concat(out, " ")
end
local function same(got, want, msg) check(got == want, `{msg}: «{got}» вместо «{want}»`) end
local g = join("Женя")
stand(g, "Duo3") off(g) stand(g, "Solo1")
check(log(g, "Circle entered") == "Duo", "первый круг не записан или записан дважды")
check(warned == 0, "аналитика сбоит")
local count = #events
act(g, "Loaded")
check(#events == count, "повторный Loaded записан дважды")
act(g, "Night", 1)
start(g, { g })
takeKeys(g)
goFree(g)
same(log(g, "Onboarding"), "1 2 3 4 5 6 7 8 9", "воронка новичка")
same(log(g, "Run"), "1 2 3 4 5 6", "воронка забега")
run(Config.ReturnDelay + 1)
act(g, "Night", 5)
start(g, { g })
away(g)
local runs = {}
for _, q in events do
	if q.plr == g and q[1] == "Run" and q[3] == 1 then table.insert(runs, q) end
end
check(#runs == 2 and runs[1][2] ~= runs[2][2], "у двух забегов один номер")
check(runs[1][5].CustomField01 == "Night 1" and runs[2][5].CustomField01 == "Night 5" and runs[2][5].CustomField03 == "Players 1", "у забега не те поля")
run(70)
getCaught(g)
same(log(g, "Caught"), "Night 5/Solo/Catch 1", "поимка")
local timeline = string.split(log(g, "Time played"), " ")
for i, s in timeline do check(tonumber(s) == i, "шаги времени идут не по порядку") end
check(#timeline >= 3, "время в игре не записывается")
leave(g)
local last = events[#events]
check(last[1] == "Left game" and last[3].CustomField01 == "No respawns left" and last[3].CustomField03 == "Was caught", "уход записан неверно")
run(1)

local h1, h2 = join("Зоя"), join("Илья")
start(h1, { h1 })
away(h1)
run(40)
stand(h2, "Solo1") act(h2, "Start")
local t = teleports[#teleports].data.played[tostring(h2.UserId)]
check(t >= 40, "время не переезжает вместе с игроком")
leave(h2)
same(log(h2, "Left game"), "", "переезд засчитан как уход")
leave(h1)
same(log(h1, "Left game"), "Garden/0-1 min/Never caught", "уход из сада")
run(1)
game_.PrivateServerId = "x"
local k = join("Ким", { night = 1, mode = "Solo", count = 1, played = { [tostring(ids + 1)] = 100 } })
run(25)
same(log(k, "Time played"), "1 4", "после переезда время пошло заново")
leave(k)
same(log(k, "Left game"), "Gatehouse/1-3 min/Never caught", "время до переезда потеряно")
game_.PrivateServerId = ""
local z = new("Player", "Лёва", nil, { UserId = 999, DisplayName = "Лёва" })
heard[z] = {}
z.Parent = Players
Players.PlayerAdded:Fire(z)
run(5)
leave(z)
same(log(z, "Left game"), "Loading screen/0-1 min/Never caught", "уход с экрана загрузки")
run(1)
for _, q in events do
	for _, v in q do
		if type(v) == "table" and v ~= q.plr then
			for _, s in v do check(type(s) == "string", "поле аналитики должно быть строкой") end
		end
	end
end
studio = true
count = #events
leave(join("Марк"))
check(#events == count, "из Studio события уходить не должны")
studio = false
Stats.LogOnboardingFunnelStepEvent = function() error("сбой") end
local n = join("Нина")
check(where(n) == "сторожка" and warned > 0, "сбой аналитики ломает игру")
print(fails == 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {fails}`)
if fails > 0 then require("@lune/process").exit(1) end
