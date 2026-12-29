-- Точка входа сервера: сторожка, забеги, ключи, двери, укрытия, калитка и связь с «мозгом» Садовника.
local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config) :: any
local Nav = require(Shared.Nav)
local Acts = require(Shared.Acts)
local Rules = require(Shared.Rules)
local Sight = require(Shared.Sight)
local Brain = require(script.MonsterBrain)
local Analytics = require(script.Analytics)
local Props = ReplicatedStorage:WaitForChild("Props")
local Map: any = workspace:WaitForChild("Map")
local Hub: any = workspace:WaitForChild("Hub")

Players.CharacterAutoLoads = false

---------------------------------------------------------------- связь с клиентом
-- Тексты сервер шлёт по-английски, клиент переводит их у себя (src/Lang.luau).
-- Net: сервер -> клиент (тип, данные). Act: клиент -> сервер (что сделать, значение)
local Net = Instance.new("RemoteEvent")
Net.Name = "Net"
Net.Parent = ReplicatedStorage
local Act = Instance.new("RemoteEvent")
Act.Name = "Act"
Act.Parent = ReplicatedStorage

-- общее состояние лежит в атрибутах папки, клиент их просто читает
local State = Instance.new("Folder")
State.Name = "GameState"
State:SetAttribute("Phase", "Hub") -- Hub | Starting | Playing | Won | Lost
State:SetAttribute("Keys", 0)
State:SetAttribute("KeysTotal", 0)
State:SetAttribute("Lives", 0) -- общий запас возрождений
State:SetAttribute("GateOpen", false)
State:SetAttribute("Night", Config.DefaultNight) -- ночь идущего забега
State:SetAttribute("Mode", "Solo") -- режим идущего забега
State:SetAttribute("Leader", 0) -- UserId того, кто собрал отряд в сторожке
State.Parent = ReplicatedStorage
-- Атрибуты игрока: Night, Mode — его выбор в сторожке; InRun — участвует в забеге;
-- Caught — пойман и ждёт; Out — возрождений не осталось; Escaped — сбежал; Hidden, Crouch, Flash.

local function rootOf(plr: Player): BasePart?
	local ch = plr.Character
	return ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
end
local function feetOf(plr: Player): Vector3?
	local root = rootOf(plr)
	local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		return nil
	end
	return root.Position - Vector3.new(0, root.Size.Y / 2 + hum.HipHeight, 0)
end
local function playing(): boolean
	return State:GetAttribute("Phase") == "Playing"
end
local function prompt(parent: Instance, action: string, object: string, dist: number, hold: number?): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.MaxActivationDistance = dist
	p.HoldDuration = hold or 0
	p.RequiresLineOfSight = false -- вместо этого своя проверка, см. Sight
	if not parent:IsDescendantOf(Hub) then
		p:SetAttribute("Dist", dist)
		p:AddTag(Sight.TAG)
	end
	p.KeyboardKeyCode = Enum.KeyCode.E
	p.Parent = parent
	return p
end
-- сообщение всем, кто в забеге
local function tellRun(...: any)
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InRun") then
			Net:FireClient(p, ...)
		end
	end
end
-- отряд прошёл очередной шаг забега: засчитываем всем, кто ещё в игре
local function trackRun(step: number)
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InRun") and not p:GetAttribute("Out") then
			Analytics.run(p, step)
		end
	end
end
-- где игрок сейчас: для аналитики уходов
local function whereabouts(plr: Player): string
	return not plr:GetAttribute("Loaded") and "Loading screen"
		or not plr:GetAttribute("InRun") and "Gatehouse"
		or State:GetAttribute("Phase") == "Starting" and "Garden loading"
		or plr:GetAttribute("Escaped") and "After escape"
		or plr:GetAttribute("Out") and "No respawns left"
		or plr:GetAttribute("Caught") and "Just caught"
		or "Garden"
end
local function canAct(plr: Player): boolean
	return playing() and plr:GetAttribute("InRun") == true and feetOf(plr) ~= nil and not plr:GetAttribute("Hidden") and not plr:GetAttribute("Caught")
end

local function canReach(plr: Player, p: ProximityPrompt): boolean
	local root = rootOf(plr)
	return root ~= nil and Sight.reaches(p, root.Position + Vector3.new(0, 1.5, 0), 1)
end

---------------------------------------------------------------- двери
type Door = { model: Model, panel: BasePart, prompt: ProximityPrompt, pos: Vector3, autoClose: number }
local doors: { Door } = {}
local function setDoor(d: Door, open: boolean)
	if d.model:GetAttribute("Open") == open then
		return
	end
	d.model:SetAttribute("Open", open) -- клиент проигрывает поворот и скрип
	d.panel.CanCollide = not open
	d.panel.CanQuery = not open
	d.prompt.ActionText = open and "Close" or "Open"
end
for _, m in CollectionService:GetTagged("Door") do
	local model = m :: any
	if model:IsDescendantOf(workspace) then
		local d: Door = {
			model = model,
			panel = model.Panel,
			prompt = prompt(model.PromptPart, "Open", "Door", 7),
			pos = model.PromptPart.Position,
			autoClose = 0,
		}
		d.prompt.Triggered:Connect(function(plr)
			if canAct(plr) and canReach(plr, d.prompt) then
				d.autoClose = 0
				setDoor(d, not model:GetAttribute("Open"))
			end
		end)
		table.insert(doors, d)
	end
end

---------------------------------------------------------------- Садовник
local nav = Nav.new(require(Shared.NavData))
local rng = Random.new()
local gardener = Instance.new("Part")
gardener.Name = "GardenerRoot"
gardener.Size = Vector3.new(1, 1, 1)
gardener.Transparency = 1
gardener.Anchored = true
gardener.CanCollide = false
gardener.CanQuery = false
gardener.CanTouch = false
gardener:SetAttribute("State", "Idle")

-- новая модель со скелетом: загружаем по номеру и отдаём клиентам; не вышло — у них остаётся фигура из деталей
task.spawn(function()
	if Config.GardenerModel == 0 then
		return
	end
	local why: any = nil
	for try = 1, 3 do
		local ok, got = pcall(function()
			return game:GetService("InsertService"):LoadAsset(Config.GardenerModel)
		end)
		if ok then
			local mesh = got:FindFirstChildWhichIsA("MeshPart", true)
			local pelvis, arm = mesh and mesh:FindFirstChild("Pelvis", true), mesh and mesh:FindFirstChild("ArmL", true)
			if mesh and pelvis and arm and pelvis:IsA("Bone") and arm:IsA("Bone") then
				local rig = Instance.new("Model")
				rig.Name = "GardenerRig"
				mesh.Name = "Mesh"
				mesh.Anchored, mesh.CanCollide, mesh.CanQuery, mesh.CanTouch = true, false, false, false
				mesh.Parent = rig
				local count = 0
				for _, b in mesh:GetDescendants() do
					count += b:IsA("Bone") and 1 or 0
				end
				rig:SetAttribute("Bones", count) -- клиент ждёт, пока придут все
				rig:ScaleTo(2.5495 / (arm.WorldPosition - pelvis.WorldPosition).Magnitude) -- от таза до плеча, в стадах
				rig.Parent = ReplicatedStorage
				got:Destroy()
				return
			end
			why = "в модели нет сетки или костей" -- в лог
			got:Destroy()
			break
		end
		why = got
		task.wait(try * 2)
	end
	warn("Новая модель Садовника не загрузилась, остаётся прежняя:", why)
end)

-- набор моделей для карты: расставляют его клиенты (Decor)
task.spawn(function()
	if Config.KitModel == 0 then
		return
	end
	local why: any = nil
	for try = 1, 3 do
		local ok, got = pcall(function()
			return game:GetService("InsertService"):LoadAsset(Config.KitModel)
		end)
		if ok then
			local kit = Instance.new("Folder")
			kit.Name = "Kit"
			local meshes = {}
			for _, p in got:GetDescendants() do
				if p:IsA("MeshPart") then
					table.insert(meshes, p)
				end
			end
			for _, p in meshes do
				p.Parent = kit
			end
			for _, p in meshes do
				p:ClearAllChildren()
				p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
			end
			kit:SetAttribute("Count", #meshes) -- клиент ждёт, пока придут все
			kit.Parent = ReplicatedStorage
			got:Destroy()
			return
		end
		why = got
		task.wait(try * 2)
	end
	ReplicatedStorage:SetAttribute("NoKit", true) -- клиенты не ждут
	warn("Набор моделей для карты не загрузился, карта остаётся прежней:", why)
end)

local hideOf: { [Player]: any } = {}
local immuneUntil: { [Player]: number } = {}
local onCatch: (Player) -> ()

-- стекло, перила и невидимые стены не должны закрывать обзор. CanQuery = false у деталей
-- с коллизией не действует, поэтому используем группу столкновений.
PhysicsService:RegisterCollisionGroup("SeeThrough")
PhysicsService:RegisterCollisionGroup("Sight")
PhysicsService:CollisionGroupSetCollidable("SeeThrough", "Sight", false)
for _, d in Map:GetDescendants() do
	if d:IsA("BasePart") and d.CanCollide and d.Transparency >= 0.6 and d.Name ~= "Ramp" then
		d.CollisionGroup = "SeeThrough"
	end
end
local sight = RaycastParams.new()
sight.CollisionGroup = "Sight"
sight.FilterType = Enum.RaycastFilterType.Include
sight.FilterDescendantsInstances = { Map }
local touch = RaycastParams.new() -- а дотянуться сквозь них нельзя
touch.FilterType = Enum.RaycastFilterType.Include
touch.FilterDescendantsInstances = { Map }
touch.RespectCanCollide = true

local function targets(): { any }
	local out = {}
	for _, plr in Players:GetPlayers() do
		local feet = feetOf(plr)
		if feet and plr:GetAttribute("InRun") and not plr:GetAttribute("Caught") and not plr:GetAttribute("Escaped") then
			local root = rootOf(plr) :: BasePart
			local v = root.AssemblyLinearVelocity
			local speed = Vector3.new(v.X, 0, v.Z).Magnitude
			table.insert(out, {
				id = plr,
				pos = feet,
				speed = speed,
				vel = Vector3.new(v.X, 0, v.Z),
				crouch = plr:GetAttribute("Crouch") == true and speed < Config.CrouchSpeed + 1.5,
				hidden = hideOf[plr] ~= nil,
				immune = os.clock() < (immuneUntil[plr] or 0),
			})
		end
	end
	return out
end

local hidePoints: { any } = {} -- заполняется ниже, вместе с укрытиями
local keyFolder = Instance.new("Folder")
keyFolder.Name = "Keys"
keyFolder.Parent = workspace
local garden: { Vector3 } = {}
for _, g in Map.GardenSpots:GetChildren() do
	table.insert(garden, g.Position)
end

local brain = Brain.new({
	nav = nav,
	rng = function()
		return rng:NextNumber()
	end,
	targets = targets,
	canSee = function(from: Vector3, to: Vector3)
		return workspace:Raycast(from, to - from, sight) == nil
	end,
	canTouch = function(from: Vector3, to: Vector3)
		return workspace:Raycast(from, to - from, touch) == nil
	end,
	onCatch = function(plr)
		onCatch(plr)
	end,
	onState = function(s: string)
		gardener:SetAttribute("State", s)
	end,
	hides = function()
		return hidePoints
	end,
	keySpots = function()
		local out = {}
		for _, k in keyFolder:GetChildren() do
			table.insert(out, (k :: Model):GetPivot().Position - Vector3.new(0, 3, 0))
		end
		return out
	end,
	garden = garden,
	acts = Acts,
	posts = require(Shared.NavData).posts,
}, Config.Monster, Map.MonsterSpawn.Position)
gardener.CFrame = CFrame.new(brain.pos)
gardener.Parent = workspace

---------------------------------------------------------------- укрытия
type Spot = { model: any, occupant: Player?, prompt: ProximityPrompt, pos: Vector3, face: Vector3? }

local function setVisible(ch: Model, visible: boolean)
	for _, d in ch:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			local any = d :: any
			if visible then
				local t = d:GetAttribute("HideT")
				if t ~= nil then
					any.Transparency = t
					d:SetAttribute("HideT", nil)
				end
			elseif d:GetAttribute("HideT") == nil then
				d:SetAttribute("HideT", any.Transparency)
				any.Transparency = 1
			end
		end
	end
end

local function leaveHide(plr: Player, dragged: boolean?)
	local spot = hideOf[plr]
	if not spot then
		return
	end
	hideOf[plr] = nil
	spot.occupant = nil
	spot.prompt.Enabled = true
	plr:SetAttribute("Hidden", nil)
	local root = rootOf(plr)
	if root and plr.Character then
		setVisible(plr.Character, true)
		local exit = spot.model.Exit.CFrame
		root.CFrame = exit + Vector3.new(0, 0.3, 0)
		if not dragged then
			root.Anchored = false
		end
	end
	if not dragged then
		Net:FireClient(plr, "Unhide") -- вытащенный остаётся внутри, пока у него не начнётся сцена
	end
end

for _, m in CollectionService:GetTagged("HideSpot") do
	local model = m :: any
	if model:IsDescendantOf(workspace) then
		local spot: Spot = { model = model, occupant = nil, prompt = prompt(model.PromptPart, "Hide", model:GetAttribute("Label"), 7), pos = model.Exit.Position - Vector3.new(0, 3, 0) }
		spot.face = model.PromptPart.Position
		table.insert(hidePoints, spot)
		spot.prompt.Triggered:Connect(function(plr)
			local root = rootOf(plr)
			if not canAct(plr) or spot.occupant or not root or not canReach(plr, spot.prompt) then
				return
			end
			spot.occupant = plr
			hideOf[plr] = spot
			spot.prompt.Enabled = false
			plr:SetAttribute("Hidden", true)
			root.Anchored = true
			root.CFrame = model.Inside.CFrame
			setVisible(plr.Character :: Model, false)
			Net:FireClient(plr, "Hide", model.View.CFrame, model:GetAttribute("Kind"))
			if brain:sawRecently(plr) then
				local e = model.Exit.Position
				brain:dragOut(plr, e - Vector3.new(0, 3, 0))
			end
		end)
	end
end
---------------------------------------------------------------- записки
for _, n in CollectionService:GetTagged("Note") do
	if n:IsDescendantOf(workspace) then
		local id = n:GetAttribute("NoteId")
		local read = prompt(n, "Read", Config.Notes[id].Title.en, 7)
		read.Triggered:Connect(function(plr)
			if canAct(plr) and canReach(plr, read) then
				Net:FireClient(plr, "Note", id)
			end
		end)
	end
end

---------------------------------------------------------------- ключи и калитка
local gatePrompt = prompt(Map.Gate.PromptPart, "Unlock", "Old Gate", 10, 2.5)
local gateParts: { Instance } = {}
for _, d in Map.Gate.Locks:GetChildren() do
	table.insert(gateParts, d)
end

local function resetGate()
	State:SetAttribute("GateOpen", false)
	Map.Gate.GateBlock.CanCollide = true
	gatePrompt.Enabled = true
	for _, p in gateParts do
		(p :: BasePart).Transparency = 0
	end
end

local function placeKeys(mode: string, players: number)
	keyFolder:ClearAllChildren()
	State:SetAttribute("Keys", 0)
	local zones: { [string]: { BasePart } } = {}
	local room: { [string]: number } = {}
	for _, s in Map.KeySpots:GetChildren() do
		local z = s:GetAttribute("Zone") :: string
		zones[z] = zones[z] or {}
		table.insert(zones[z], s)
		room[z] = #zones[z]
	end
	local perZone, total = Rules.keys(Config, mode, players, room)
	State:SetAttribute("KeysTotal", total)
	for zone, count in perZone do
		local list = zones[zone] or {}
		rng:Shuffle(list)
		for i = 1, math.min(count, #list) do
			local key = (Props :: any).Key:Clone()
			key:PivotTo(list[i].CFrame * CFrame.new(0, 0.6, 0))
			key:AddTag("Key")
			key.Parent = keyFolder
			local taken = false
			local take = prompt(key.Shaft, "Take", "Rusty Key", 9)
			take.Triggered:Connect(function(plr)
				if taken or not canAct(plr) or not canReach(plr, take) then
					return
				end
				taken = true
				local n = (State:GetAttribute("Keys") :: number) + 1
				State:SetAttribute("Keys", n)
				brain.keys = Rules.anger(Config, n, total)
				tellRun("KeyTaken", plr.DisplayName, n, total, key.Shaft.Position)
				local step = Analytics.keyStep(n, total)
				if step then
					trackRun(step)
				end
				key:Destroy()
				-- Садовник чувствует пропажу и идёт проверить место
				local feet = feetOf(plr)
				if feet and brain.keys >= 2 then
					task.delay(5, function()
						if playing() then
							brain:hear(feet)
						end
					end)
				end
			end)
		end
	end
end

gatePrompt.Triggered:Connect(function(plr)
	if not canAct(plr) or not canReach(plr, gatePrompt) then
		return
	end
	local left = (State:GetAttribute("KeysTotal") :: number) - (State:GetAttribute("Keys") :: number)
	if left > 0 then
		Net:FireClient(plr, "Toast", "Keys still missing: {n}", { n = left })
		return
	end
	gatePrompt.Enabled = false
	State:SetAttribute("GateOpen", true)
	Map.Gate.GateBlock.CanCollide = false
	for _, p in gateParts do
		(p :: BasePart).Transparency = 1
	end
	brain:enrage()
	brain:hear(Vector3.new(0, 0, 168))
	tellRun("GateOpened")
	trackRun(5)
end)

---------------------------------------------------------------- забег
local runId = 0
local ready: { [Player]: boolean } = {}
local mapSpawn, hubSpawn = Map.Spawn :: SpawnLocation, Hub.Spawn :: SpawnLocation

local function inRun(): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InRun") then
			table.insert(out, p)
		end
	end
	return out
end

local function freeSpot(plr: Player)
	local spot = hideOf[plr]
	if spot then
		spot.occupant = nil
		spot.prompt.Enabled = true
		hideOf[plr] = nil
	end
end

local function spawnAt(plr: Player, where: SpawnLocation)
	if plr.Parent ~= Players then
		return
	end
	freeSpot(plr)
	plr:SetAttribute("Hidden", nil)
	plr:SetAttribute("Caught", nil)
	plr:SetAttribute("Crouch", false)
	immuneUntil[plr] = os.clock() + 10
	plr.RespawnLocation = where
	local ok, err = pcall(function()
		plr:LoadCharacterAsync()
	end)
	if not ok then
		warn("Не удалось создать персонажа:", err)
	end
end

-- кто сейчас в сторожке записан в отряд
local function party(): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("Mode") == "Party" and not p:GetAttribute("InRun") then
			table.insert(out, p)
		end
	end
	return out
end
-- главный — тот, кто собрал отряд; ушёл — передаём следующему
local function syncLeader()
	local list = party()
	local lead = State:GetAttribute("Leader")
	for _, p in list do
		if p.UserId == lead then
			return
		end
	end
	State:SetAttribute("Leader", list[1] and list[1].UserId or 0)
end

local function toHub(plr: Player)
	for _, a in { "InRun", "Escaped", "Out" } do
		plr:SetAttribute(a, nil)
	end
	syncLeader() -- если главный вышел посреди забега, отряду нужен новый
	spawnAt(plr, hubSpawn)
end

local function sleepGardener()
	brain:reset(Map.MonsterSpawn.Position, 1e6)
	gardener.CFrame = CFrame.new(brain.pos)
end

local function closeRun()
	runId += 1
	keyFolder:ClearAllChildren()
	sleepGardener()
	State:SetAttribute("Phase", "Hub")
	for _, p in inRun() do
		task.spawn(toHub, p)
	end
end

local function endRun(phase: string)
	if not playing() then
		return
	end
	State:SetAttribute("Phase", phase)
	local id = runId
	task.delay(Config.ReturnDelay, function()
		if id == runId then
			closeRun()
		end
	end)
end

-- забег кончается, когда в саду больше некому бежать
local function checkEnd()
	local phase = State:GetAttribute("Phase")
	local list = inRun()
	if #list == 0 then
		if phase ~= "Hub" then
			closeRun()
		end
		return
	end
	if phase ~= "Playing" then
		return
	end
	local anyEscaped = false
	for _, p in list do
		if p:GetAttribute("Escaped") then
			anyEscaped = true
		elseif not p:GetAttribute("Out") then
			return
		end
	end
	endRun(anyEscaped and "Won" or "Lost")
end

local function startRun(list: { Player }, night: number, mode: string)
	if State:GetAttribute("Phase") ~= "Hub" or #list == 0 then
		return
	end
	runId += 1
	local id = runId
	State:SetAttribute("Night", night)
	State:SetAttribute("Mode", mode)
	State:SetAttribute("Phase", "Starting")
	table.clear(ready)
	for _, d in doors do
		d.autoClose = 0
		setDoor(d, false)
	end
	resetGate()
	placeKeys(mode, #list)
	State:SetAttribute("Lives", Rules.respawns(Config, night, mode, #list))
	brain.cfg = Rules.monster(Config, night)
	brain.keys = 0
	brain.rage = false
	-- в мирную ночь он сразу у грядок
	sleepGardener()
	local from = brain.cfg.Peaceful and garden[1] or Map.MonsterSpawn.Position
	brain:reset(from, 1e6)
	gardener.CFrame = CFrame.new(from)
	for _, p in list do
		p:SetAttribute("InRun", true)
		local root = rootOf(p)
		if root then
			root.Anchored = true
		end
		Net:FireClient(p, "Prepare")
		Analytics.leftHub(p)
	end
	-- ждём, пока карта прогрузится у всех; того, кто завис, ждём не вечно
	local t0 = os.clock()
	while os.clock() - t0 < 20 and id == runId do
		local waiting = false
		for _, p in inRun() do
			waiting = waiting or not ready[p]
		end
		if not waiting then
			break
		end
		task.wait(0.1)
	end
	if id ~= runId then
		return
	end
	State:SetAttribute("Phase", "Playing")
	brain:reset(from, Config.Nights[night].Grace)
	local size = #inRun()
	for _, p in inRun() do
		Analytics.startRun(p, night, mode, size)
		task.spawn(spawnAt, p, mapSpawn)
	end
	checkEnd()
end

function onCatch(plr: Player)
	local hid: any, longer = nil, 0 -- откуда вытаскивает; это дольше, чем просто схватить
	if plr:GetAttribute("Caught") or not playing() then
		return
	end
	plr:SetAttribute("Caught", true)
	Analytics.caught(plr)
	if hideOf[plr] then
		local spot = hideOf[plr] :: any
		hid = { kind = spot.model:GetAttribute("Kind"), at = spot.model.Inside.CFrame * CFrame.new(0, -3, 0) }
		longer = 1
		gardener:SetAttribute("Grab", true)
		task.delay(1.8, function()
			gardener:SetAttribute("Grab", nil)
		end)
		leaveHide(plr, true)
	end
	local root = rootOf(plr)
	if root then
		root.Anchored = true
	end
	local lives = State:GetAttribute("Lives") :: number
	local out = lives <= 0
	if out then
		plr:SetAttribute("Out", true)
	else
		State:SetAttribute("Lives", lives - 1)
	end
	Net:FireClient(plr, "Caught", out, math.max(0, lives - 1), hid)
	for _, other in inRun() do
		if other ~= plr then
			Net:FireClient(other, "Toast", out and "{name} stays in the garden" or "The Gardener caught {name}", { name = plr.DisplayName })
		end
	end
	local id = runId
	task.delay(Config.RespawnDelay + longer, function()
		if id ~= runId then
			return
		end
		-- уводим его подальше от места, где появится игрок
		brain:reset(Map.MonsterSpawn.Position, 5)
		if not out and plr:GetAttribute("InRun") then
			spawnAt(plr, mapSpawn)
		end
	end)
	if out then
		task.delay(2.5 + longer, function()
			if id == runId then
				checkEnd()
			end
		end)
	end
end

local function escaped(plr: Player)
	plr:SetAttribute("Escaped", true)
	Analytics.run(plr, 6)
	local root = rootOf(plr)
	if root then
		root.Anchored = true
	end
	Net:FireClient(plr, "Escaped")
	checkEnd()
	if playing() then
		tellRun("Toast", "{name} made it out. {n} seconds left.", { name = plr.DisplayName, n = Config.LastChance })
		local id = runId
		task.delay(Config.LastChance, function()
			if id == runId then
				endRun("Won")
			end
		end)
	end
end

---------------------------------------------------------------- сторожка: выбор ночи, отряд, выход в сад
local function isLeader(plr: Player): boolean
	return State:GetAttribute("Leader") == plr.UserId
end

-- Сад в этом сервере один. Если он занят, желающие уезжают на отдельный сервер и начинают там.
local departing: { [Player]: boolean } = {}
local function depart(list: { Player }, night: number, mode: string)
	if RunService:IsStudio() then
		Net:FireClient(list[1], "Toast", "The garden is taken. Wait until the run ends.")
		return
	end
	local played = {}
	for _, p in list do
		departing[p] = true
		played[tostring(p.UserId)] = Analytics.played(p)
		Analytics.leftHub(p)
		Net:FireClient(p, "Toast", "This garden is taken. Finding you another…", {}, 12)
	end
	local opt = Instance.new("TeleportOptions")
	opt.ShouldReserveServer = true
	opt:SetTeleportData({ night = night, mode = mode, count = #list, played = played })
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(game.PlaceId, list, opt)
	end)
	if not ok then
		warn("Переход не удался:", err)
	end
	task.delay(ok and 25 or 0, function()
		for _, p in list do
			if departing[p] then
				departing[p] = nil
				if p.Parent == Players then
					Net:FireClient(p, "Toast", "That didn't work. Please try again.")
				end
			end
		end
	end)
end

local lastStart: { [Player]: number } = {}
local function goOut(plr: Player)
	if plr:GetAttribute("InRun") or departing[plr] or not plr:GetAttribute("Loaded") or os.clock() - (lastStart[plr] or 0) < 1.5 then
		return
	end
	lastStart[plr] = os.clock()
	local mode, list = "Solo", { plr }
	if plr:GetAttribute("Mode") == "Party" then
		if not isLeader(plr) then
			Net:FireClient(plr, "Toast", "Only the party leader can open the door.")
			return
		end
		mode, list = "Party", {}
		for _, p in party() do
			if not p:GetAttribute("Loaded") then
				Net:FireClient(plr, "Toast", "{name} is still loading", { name = p.DisplayName })
				return
			end
			table.insert(list, p)
		end
	end
	local night = plr:GetAttribute("Night") :: number
	if State:GetAttribute("Phase") == "Hub" then
		startRun(list, night, mode)
	else
		depart(list, night, mode)
	end
end

prompt(Hub.Door, "Go Outside", "Door", 9).Triggered:Connect(goOut)
prompt(Hub.Journal, "Open", "Garden Journal", 8).Triggered:Connect(function(plr)
	if not plr:GetAttribute("InRun") then
		Net:FireClient(plr, "Journal")
		Analytics.journal(plr)
	end
end)

Act.OnServerEvent:Connect(function(plr, what, value)
	if what == "LeaveHide" then
		if not plr:GetAttribute("Caught") then
			leaveHide(plr)
		end
	elseif what == "Crouch" then
		plr:SetAttribute("Crouch", value == true)
	elseif what == "Flash" then
		plr:SetAttribute("Flash", value == true)
	elseif what == "Loaded" then
		if not plr:GetAttribute("Loaded") then
			plr:SetAttribute("Loaded", true)
			Analytics.loaded(plr)
		end
	elseif what == "Ready" then
		ready[plr] = true
	elseif what == "Quit" then -- вернуться в сторожку посреди забега
		if plr:GetAttribute("InRun") and State:GetAttribute("Phase") ~= "Starting" then
			toHub(plr)
			checkEnd()
		end
	elseif plr:GetAttribute("InRun") then
		return
	elseif what == "Night" then
		plr:SetAttribute("Night", Rules.night(value))
	elseif what == "Mode" and value == "Solo" then
		plr:SetAttribute("Mode", "Solo")
		syncLeader()
	elseif what == "Mode" and value == "Party" and plr:GetAttribute("Mode") ~= "Party" then
		if #party() >= Config.Party.Max then
			Net:FireClient(plr, "Toast", "The party is full.")
			return
		end
		plr:SetAttribute("Mode", "Party")
		syncLeader()
	elseif what == "Start" then
		goOut(plr)
	end
end)

---------------------------------------------------------------- игроки
-- На отдельный сервер приезжают с уже выбранной ночью: начинаем, как только соберутся все.
local arrival: { night: number, mode: string, count: number }? = nil
local function arrive(plr: Player)
	if game.PrivateServerId == "" or game.PrivateServerOwnerId ~= 0 then
		return
	end
	local data = plr:GetJoinData().TeleportData :: any
	if type(data) ~= "table" then
		return
	end
	local night = Rules.night(data.night)
	local mode = data.mode == "Party" and "Party" or "Solo"
	plr:SetAttribute("Night", night)
	plr:SetAttribute("Mode", mode)
	if arrival then
		return
	end
	local count = type(data.count) == "number" and math.clamp(data.count, 1, Config.Party.Max) or 1
	arrival = { night = night, mode = mode, count = count }
	task.spawn(function()
		local t0 = os.clock()
		local list = {}
		while os.clock() - t0 < 45 do
			list = {}
			for _, p in Players:GetPlayers() do
				if p:GetAttribute("Loaded") and not p:GetAttribute("InRun") then
					table.insert(list, p)
				end
			end
			if #list >= count then
				break
			end
			task.wait(0.5)
		end
		startRun(list, night, mode)
	end)
end

-- сколько секунд игрок провёл на сервере, с которого приехал
local function playedBefore(plr: Player): number
	if game.PrivateServerId == "" or game.PrivateServerOwnerId ~= 0 then
		return 0
	end
	local data = plr:GetJoinData().TeleportData :: any
	local t = type(data) == "table" and type(data.played) == "table" and data.played[tostring(plr.UserId)]
	return type(t) == "number" and t == t and math.clamp(t, 0, 86400) or 0
end

local function onPlayer(plr: Player)
	Analytics.join(plr, playedBefore(plr))
	plr:SetAttribute("Mode", "Solo")
	plr:SetAttribute("Night", Rules.night(Config.DefaultNight))
	arrive(plr)
	syncLeader()
	plr.CharacterAdded:Connect(function(ch)
		local hum = ch:WaitForChild("Humanoid") :: Humanoid
		hum.Died:Connect(function() -- упал под карту и т. п.: просто возвращаем
			freeSpot(plr)
			local id = runId
			task.wait(3)
			if plr:GetAttribute("Caught") or plr:GetAttribute("Escaped") or plr:GetAttribute("Out") then
				return
			end
			if not plr:GetAttribute("InRun") then
				spawnAt(plr, hubSpawn)
			elseif id == runId and playing() then
				spawnAt(plr, mapSpawn)
			end
		end)
	end)
	spawnAt(plr, hubSpawn)
end
Players.PlayerAdded:Connect(onPlayer)
Players.PlayerRemoving:Connect(function(plr)
	Analytics.leave(plr, whereabouts(plr), departing[plr] == true)
	freeSpot(plr)
	immuneUntil[plr], ready[plr], departing[plr], lastStart[plr] = nil, nil, nil, nil
	plr:SetAttribute("InRun", nil)
	plr:SetAttribute("Mode", "Solo")
	syncLeader()
	checkEnd()
end)
sleepGardener()
for _, plr in Players:GetPlayers() do
	task.spawn(onPlayer, plr)
end

---------------------------------------------------------------- главный цикл
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	if not playing() then
		return
	end
	acc += dt
	if acc < 1 / 20 then
		return
	end
	local step = math.min(acc, 0.2)
	acc = 0
	brain:update(step)
	gardener.CFrame = CFrame.lookAt(brain.pos, brain.pos + brain.look)
	if gardener:GetAttribute("Pose") ~= brain.pose then
		gardener:SetAttribute("Pose", brain.pose)
	end

	-- открывает двери на своём пути и иногда прикрывает за собой
	if brain.state ~= "Idle" then
		for _, d in doors do
			local v = d.pos - brain.pos
			if math.abs(v.Y - 4.4) < 4 and Vector3.new(v.X, 0, v.Z).Magnitude < 5 then
				if not d.model:GetAttribute("Open") then
					setDoor(d, true)
					d.autoClose = os.clock() + rng:NextNumber(3, 9)
				end
			elseif d.autoClose > 0 and os.clock() > d.autoClose then
				d.autoClose = 0
				if rng:NextNumber() < 0.6 then
					setDoor(d, false)
				end
			end
		end
	end

	if State:GetAttribute("GateOpen") then
		local z: BasePart = Map.Gate.EscapeZone
		for _, plr in Players:GetPlayers() do
			local root = rootOf(plr)
			if root and plr:GetAttribute("InRun") and not plr:GetAttribute("Escaped") and not plr:GetAttribute("Caught") then
				local q = z.CFrame:PointToObjectSpace(root.Position)
				if math.abs(q.X) < z.Size.X / 2 and math.abs(q.Z) < z.Size.Z / 2 then
					escaped(plr)
				end
			end
		end
	end
end)
