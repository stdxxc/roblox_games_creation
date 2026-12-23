-- Точка входа сервера: раунды, ключи, двери, укрытия, калитка и связь с «мозгом» Садовника.
local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config) :: any
local Nav = require(Shared.Nav)
local Brain = require(script.MonsterBrain)
local Props = ReplicatedStorage:WaitForChild("Props")
local Map: any = workspace:WaitForChild("Map")

Players.CharacterAutoLoads = false

---------------------------------------------------------------- связь с клиентом
-- Net: сервер -> клиент (тип, данные). Act: клиент -> сервер ("LeaveHide")
local Net = Instance.new("RemoteEvent")
Net.Name = "Net"
Net.Parent = ReplicatedStorage
local Act = Instance.new("RemoteEvent")
Act.Name = "Act"
Act.Parent = ReplicatedStorage

-- общее состояние раунда лежит в атрибутах папки, клиент их просто читает
local State = Instance.new("Folder")
State.Name = "GameState"
State:SetAttribute("Phase", "Waiting") -- Waiting | Playing | Won | Lost
State:SetAttribute("Keys", 0)
State:SetAttribute("Lives", 0)
State:SetAttribute("GateOpen", false)
State.Parent = ReplicatedStorage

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
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = Enum.KeyCode.E
	p.Parent = parent
	return p
end
local function canAct(plr: Player): boolean
	return playing() and feetOf(plr) ~= nil and not plr:GetAttribute("Hidden") and not plr:GetAttribute("Caught")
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
	d.prompt.ActionText = open and "Закрыть" or "Открыть"
end
for _, m in CollectionService:GetTagged("Door") do
	local model = m :: any
	if model:IsDescendantOf(workspace) then
		local d: Door = {
			model = model,
			panel = model.Panel,
			prompt = prompt(model.PromptPart, "Открыть", "Дверь", 7),
			pos = model.PromptPart.Position,
			autoClose = 0,
		}
		d.prompt.Triggered:Connect(function(plr)
			if canAct(plr) then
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

local function targets(): { any }
	local out = {}
	for _, plr in Players:GetPlayers() do
		local feet = feetOf(plr)
		if feet and not plr:GetAttribute("Caught") and not plr:GetAttribute("Escaped") then
			local root = rootOf(plr) :: BasePart
			local v = root.AssemblyLinearVelocity
			local speed = Vector3.new(v.X, 0, v.Z).Magnitude
			table.insert(out, {
				id = plr,
				pos = feet,
				speed = speed,
				crouch = plr:GetAttribute("Crouch") == true and speed < Config.CrouchSpeed + 1.5,
				hidden = hideOf[plr] ~= nil,
				immune = os.clock() < (immuneUntil[plr] or 0),
			})
		end
	end
	return out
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
	onCatch = function(plr)
		onCatch(plr)
	end,
	onState = function(s: string)
		gardener:SetAttribute("State", s)
	end,
}, Config.Monster, Map.MonsterSpawn.Position)
gardener.CFrame = CFrame.new(brain.pos)
gardener.Parent = workspace

---------------------------------------------------------------- укрытия
type Spot = { model: any, occupant: Player?, prompt: ProximityPrompt }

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
	Net:FireClient(plr, "Unhide")
end

for _, m in CollectionService:GetTagged("HideSpot") do
	local model = m :: any
	if model:IsDescendantOf(workspace) then
		local spot: Spot = { model = model, occupant = nil, prompt = prompt(model.PromptPart, "Спрятаться", model:GetAttribute("Label"), 7) }
		spot.prompt.Triggered:Connect(function(plr)
			local root = rootOf(plr)
			if not canAct(plr) or spot.occupant or not root then
				return
			end
			spot.occupant = plr
			hideOf[plr] = spot
			spot.prompt.Enabled = false
			plr:SetAttribute("Hidden", true)
			root.Anchored = true
			root.CFrame = model.Inside.CFrame
			setVisible(plr.Character :: Model, false)
			Net:FireClient(plr, "Hide", model.View.CFrame, model:GetAttribute("Label"))
			if brain:sawRecently(plr) then
				local e = model.Exit.Position
				brain:dragOut(plr, e - Vector3.new(0, 3, 0))
			end
		end)
	end
end
Act.OnServerEvent:Connect(function(plr, what, value)
	if what == "LeaveHide" then
		if not plr:GetAttribute("Caught") then
			leaveHide(plr)
		end
	elseif what == "Crouch" then
		plr:SetAttribute("Crouch", value == true)
	elseif what == "Flash" then
		plr:SetAttribute("Flash", value == true)
	end
end)

---------------------------------------------------------------- записки
for _, n in CollectionService:GetTagged("Note") do
	if n:IsDescendantOf(workspace) then
		local id = n:GetAttribute("NoteId")
		prompt(n, "Прочитать", Config.Notes[id].Title, 7).Triggered:Connect(function(plr)
			if canAct(plr) then
				Net:FireClient(plr, "Note", id)
			end
		end)
	end
end

---------------------------------------------------------------- ключи и калитка
local keyFolder = Instance.new("Folder")
keyFolder.Name = "Keys"
keyFolder.Parent = workspace

local gatePrompt = prompt(Map.Gate.PromptPart, "Открыть замки", "Старая калитка", 10, 2.5)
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

local function placeKeys()
	keyFolder:ClearAllChildren()
	State:SetAttribute("Keys", 0)
	local zones: { [string]: { BasePart } } = {}
	for _, s in Map.KeySpots:GetChildren() do
		local z = s:GetAttribute("Zone") :: string
		zones[z] = zones[z] or {}
		table.insert(zones[z], s)
	end
	for zone, count in Config.KeysPerZone do
		local list = zones[zone] or {}
		rng:Shuffle(list)
		for i = 1, math.min(count, #list) do
			local key = (Props :: any).Key:Clone()
			key:PivotTo(list[i].CFrame * CFrame.new(0, 0.6, 0))
			key:AddTag("Key")
			key.Parent = keyFolder
			local taken = false
			prompt(key.Shaft, "Взять", "Ржавый ключ", 9).Triggered:Connect(function(plr)
				if taken or not canAct(plr) then
					return
				end
				taken = true
				local n = (State:GetAttribute("Keys") :: number) + 1
				State:SetAttribute("Keys", n)
				brain.keys = n
				Net:FireAllClients("KeyTaken", plr.DisplayName, n, Config.KeysTotal, key.Shaft.Position)
				key:Destroy()
				-- Садовник чувствует пропажу и идёт проверить место
				local feet = feetOf(plr)
				if feet and n >= 2 then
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
	if not canAct(plr) then
		return
	end
	local left = Config.KeysTotal - (State:GetAttribute("Keys") :: number)
	if left > 0 then
		Net:FireClient(plr, "Toast", `Не хватает ключей: {left}`)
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
	Net:FireAllClients("GateOpened")
end)

---------------------------------------------------------------- раунд
local roundId = 0
local startRound: () -> ()

local function spawnPlayer(plr: Player)
	if plr.Parent ~= Players then
		return
	end
	hideOf[plr] = nil
	plr:SetAttribute("Hidden", nil)
	plr:SetAttribute("Caught", nil)
	plr:SetAttribute("Crouch", false)
	immuneUntil[plr] = os.clock() + 10
	local ok, err = pcall(function()
		plr:LoadCharacterAsync()
	end)
	if not ok then
		warn("Не удалось создать персонажа:", err)
	end
end

local function freeSpot(plr: Player)
	local spot = hideOf[plr]
	if spot then
		spot.occupant = nil
		spot.prompt.Enabled = true
		hideOf[plr] = nil
	end
end

local function endRound(phase: string)
	if not playing() then
		return
	end
	State:SetAttribute("Phase", phase)
	local id = roundId
	task.delay(Config.RestartDelay, function()
		if id == roundId and #Players:GetPlayers() > 0 then
			startRound()
		end
	end)
end

function startRound()
	roundId += 1
	for _, d in doors do
		setDoor(d, false)
	end
	resetGate()
	placeKeys()
	brain.keys = 0
	brain.rage = false
	brain:reset(Map.MonsterSpawn.Position, Config.GraceTime)
	State:SetAttribute("Lives", Config.BaseLives + #Players:GetPlayers())
	State:SetAttribute("Phase", "Playing")
	for _, plr in Players:GetPlayers() do
		freeSpot(plr)
		plr:SetAttribute("Escaped", nil)
		task.spawn(spawnPlayer, plr)
	end
	Net:FireAllClients("RoundStart")
end

function onCatch(plr: Player)
	if plr:GetAttribute("Caught") or not playing() then
		return
	end
	plr:SetAttribute("Caught", true)
	if hideOf[plr] then
		leaveHide(plr, true)
	end
	local root = rootOf(plr)
	if root then
		root.Anchored = true
	end
	local lives = math.max(0, (State:GetAttribute("Lives") :: number) - 1)
	State:SetAttribute("Lives", lives)
	Net:FireClient(plr, "Caught")
	for _, other in Players:GetPlayers() do
		if other ~= plr then
			Net:FireClient(other, "Toast", `Садовник поймал: {plr.DisplayName}`)
		end
	end
	local id = roundId
	task.delay(Config.RespawnDelay, function()
		if id ~= roundId then
			return
		end
		-- уводим его подальше от места, где появится игрок
		brain:reset(Map.MonsterSpawn.Position, 5)
		if lives > 0 then
			spawnPlayer(plr)
		end
	end)
	if lives == 0 then
		task.delay(2.5, function()
			if id == roundId then
				endRound("Lost")
			end
		end)
	end
end

local function escaped(plr: Player)
	plr:SetAttribute("Escaped", true)
	local root = rootOf(plr)
	if root then
		root.Anchored = true
	end
	Net:FireClient(plr, "Escaped")
	local all = true
	for _, p in Players:GetPlayers() do
		if not p:GetAttribute("Escaped") then
			all = false
		end
	end
	if all then
		endRound("Won")
	else
		local id = roundId
		task.delay(45, function() -- остальным даётся время добежать
			if id == roundId then
				endRound("Won")
			end
		end)
	end
end

local function onPlayer(plr: Player)
	plr.CharacterAdded:Connect(function(ch)
		local hum = ch:WaitForChild("Humanoid") :: Humanoid
		hum.Died:Connect(function() -- упал под карту и т. п.: просто возвращаем
			freeSpot(plr)
			local id = roundId
			task.wait(3)
			if id == roundId and playing() and not plr:GetAttribute("Caught") then
				spawnPlayer(plr)
			end
		end)
	end)
	if playing() then
		State:SetAttribute("Lives", (State:GetAttribute("Lives") :: number) + 1)
		spawnPlayer(plr)
	elseif State:GetAttribute("Phase") == "Waiting" then
		startRound()
	end
end
Players.PlayerAdded:Connect(onPlayer)
Players.PlayerRemoving:Connect(function(plr)
	freeSpot(plr)
	immuneUntil[plr] = nil
	if #Players:GetPlayers() <= 1 then
		State:SetAttribute("Phase", "Waiting")
		roundId += 1
	end
end)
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
			if root and not plr:GetAttribute("Escaped") and not plr:GetAttribute("Caught") then
				local q = z.CFrame:PointToObjectSpace(root.Position)
				if math.abs(q.X) < z.Size.X / 2 and math.abs(q.Z) < z.Size.Z / 2 then
					escaped(plr)
				end
			end
		end
	end
end)
