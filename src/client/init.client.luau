-- Клиент: загрузка, управление, камера, фонарик, реакции на события сервера.
local ContentProvider = game:GetService("ContentProvider")
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Sight")).watch()
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local plr = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Lang = require(game:GetService("ReplicatedFirst"):WaitForChild("Lang")) :: any
local T = Lang.t
local UI = require(script:WaitForChild("UI"))
local Sounds = require(script:WaitForChild("Sounds"))
local Weather = require(script:WaitForChild("Weather"))
local Hands = require(script.Hands)
local Gardener = require(script:WaitForChild("GardenerView"))
local World = require(script:WaitForChild("World"))
local Den = require(script:WaitForChild("Den"))
local Pull = require(script:WaitForChild("Pull"))
local Hideout = require(script:WaitForChild("Hideout"))
local Journal = require(script:WaitForChild("Journal"))
local Garden = require(script:WaitForChild("Garden"))
local Music = require(script:WaitForChild("Music"))
local Tasks = require(script:WaitForChild("Tasks"))
local Touch = require(script:WaitForChild("Touch"))
local Guide = require(script:WaitForChild("Guide"))
local Prompts = require(script:WaitForChild("Prompts"))
for en, ru in require(ReplicatedStorage.Shared:WaitForChild("Words")) :: any do -- словарь заданий и дневника
	Lang.RU[en] = ru
end
local Decor = require(script:WaitForChild("Decor"))
local Steps = require(script:WaitForChild("Steps"))
local HubView = require(script:WaitForChild("HubView"))
if not game:IsLoaded() then
	game.Loaded:Wait() -- карта должна прийти целиком
end
local Net = ReplicatedStorage:WaitForChild("Net") :: RemoteEvent
local Act = ReplicatedStorage:WaitForChild("Act") :: RemoteEvent
local State = ReplicatedStorage:WaitForChild("GameState")
local map = workspace:WaitForChild("Map")
local hub = workspace:WaitForChild("Hub")
plr:SetAttribute("Boot", 0.55)

-- Reset Character в меню Roblox не убивает персонажа, а возвращает из забега в сторожку
local quit = Instance.new("BindableEvent")
quit.Event:Connect(function()
	if plr:GetAttribute("InRun") and State:GetAttribute("Phase") ~= "Starting" then
		UI.cutBlack()
		Act:FireServer("Quit")
	end
end)
task.spawn(function()
	for _ = 1, 10 do
		if pcall(function()
			StarterGui:SetCore("ResetButtonCallback", quit)
		end) then
			break
		end
		task.wait(1)
	end
end)
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false) -- на его месте список задач
end)

local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local hum: Humanoid? = nil
local sprinting, crouching = false, false
local stamina, winded = Config.StaminaMax, false
local bobT, offY = 0, 0
local lastStep = 0
local view: CFrame? = nil -- укрытие, в котором сидим: точка на полу
local leaving = false -- выбирается: камера ещё не у игрока
local yaw, pitch = 0, 0
local canLeave = false -- из укрытия уже можно выйти
local scareCam: CFrame? = nil
local scareStart = 0
local warm: CFrame? = nil -- камера, пока сад прогружается
local watching, watched = false, nil :: Player? -- за кем наблюдаем, когда сами выбыли
local prepId = 0
-- Свет ламп на новом месте движок считает не сразу, а за сколько-то кадров. Ждём их за чёрным экраном:
-- не меньше sec секунд и frames кадров, но не дольше limit.
local function settle(sec: number, frames: number, limit: number, tick: ((number) -> ())?)
	local start, n = os.clock(), 0
	while true do
		RunService.RenderStepped:Wait()
		n += 1
		local t = os.clock() - start
		if tick then
			tick(math.min(1, t / sec, n / frames))
		end
		if (t >= sec and n >= frames) or t >= limit then
			return
		end
	end
end
-- Первая загрузка: мало переждать, надо увидеть, что движок закончил: целую секунду ни одного долгого кадра.
local function calm(till: number)
	local quiet, usual = os.clock(), 1 / 60
	while os.clock() < till and os.clock() - quiet < 1 do
		local dt = RunService.RenderStepped:Wait()
		if dt > math.max(0.045, usual * 2) then
			quiet = os.clock()
		end
		usual += (dt - usual) * 0.05
	end
end
local function inRun(): boolean
	return plr:GetAttribute("InRun") == true
end

---------------------------------------------------------------- фонарик
local torch = Instance.new("Part")
torch.Name = "Torch"
torch.Size = Vector3.new(0.2, 0.2, 0.2)
torch.Transparency = 1
torch.Anchored = true
torch.CanCollide = false
torch.CanQuery = false
torch.CanTouch = false
local beam = Instance.new("SpotLight")
beam.Face = Enum.NormalId.Front
beam.Angle = 84
beam.Range = 60
beam.Brightness = 4.6
beam.Color = Color3.fromRGB(255, 244, 228)
beam.Shadows = true
beam.Parent = torch
local spill = Instance.new("SpotLight") -- мягкий широкий отсвет вокруг основного луча
spill.Face = Enum.NormalId.Front
spill.Angle = 150
spill.Range = 38
spill.Brightness = 0.3
spill.Color = beam.Color
spill.Shadows = false
spill.Parent = torch
local halo = Instance.new("PointLight") -- едва заметная подсветка вокруг, чтобы не играть вслепую
halo.Range = 18
halo.Brightness = 0.1
halo.Color = Color3.fromRGB(170, 185, 215)
halo.Parent = torch
torch.Parent = workspace
local torchOn = true
Act:FireServer("Flash", true)

-- фонарики напарников
local function mateTorch(p: Player)
	if p == plr then
		return
	end
	local function apply()
		local head = p.Character and p.Character:FindFirstChild("Head")
		if not head then
			return
		end
		local l = head:FindFirstChild("MateTorch") :: SpotLight?
		if not l then
			local n = Instance.new("SpotLight")
			n.Name = "MateTorch"
			n.Angle, n.Range, n.Brightness = 84, 55, 3.7
			n.Color = beam.Color
			n.Parent = head
			l = n
		end
		(l :: SpotLight).Enabled = p:GetAttribute("Flash") == true and p:GetAttribute("InRun") == true and not p:GetAttribute("Hidden")
	end
	p:GetAttributeChangedSignal("Flash"):Connect(apply)
	p:GetAttributeChangedSignal("Hidden"):Connect(apply)
	p:GetAttributeChangedSignal("InRun"):Connect(apply)
	p.CharacterAdded:Connect(function(ch)
		ch:WaitForChild("Head", 10)
		apply()
	end)
	apply()
end
Players.PlayerAdded:Connect(mateTorch)
for _, p in Players:GetPlayers() do
	mateTorch(p)
end

---------------------------------------------------------------- управление
local function setCrouch(on: boolean)
	if crouching ~= on then
		crouching = on
		Act:FireServer("Crouch", on)
	end
end
local Pass, Sink = Enum.ContextActionResult.Pass, Enum.ContextActionResult.Sink
ContextActionService:BindAction("Sprint", function(_, st)
	sprinting = st == Enum.UserInputState.Begin
	if sprinting then
		setCrouch(false)
	end
	return Pass
end, false, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)
ContextActionService:BindAction("Crouch", function(_, st)
	if st == Enum.UserInputState.Begin and not view then
		setCrouch(not crouching)
	end
	return Pass
end, false, Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonB)
local function switchTorch()
	torchOn = not torchOn
	Sounds.play("Unlock", nil, 0.3, 2.2, "Torch")
	Act:FireServer("Flash", torchOn)
end
ContextActionService:BindAction("Torch", function(_, st)
	if st == Enum.UserInputState.Begin then
		switchTorch()
	end
	return Pass
end, false, Enum.KeyCode.F, Enum.KeyCode.ButtonY)

---------------------------------------------------------------- укрытие
Den.kit = function()
	return Decor.pieces, Decor.fit
end
-- тело того, чьими глазами смотрим, прячем только у себя
local function ghost(p: Player?, k: number)
	for _, d in p and p.Character and p.Character:GetDescendants() or {} do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = k
		end
	end
end
local function eyes(): Vector3? -- где у игрока глаза, когда камера у него
	local root = hum and hum.RootPart
	return root and root.Position + Vector3.new(0, 1.5, 0) + (hum :: Humanoid).CameraOffset
end
-- сразу и без движения; keep — мебель остаётся открытой, сейчас начнётся сцена вытаскивания
local function unhide(keep: boolean?)
	view, canLeave, leaving = nil, false, false
	Hideout.stop(keep)
	UI.hide(false)
	ContextActionService:UnbindAction("Leave")
	ProximityPromptService.Enabled = true
	if not scareCam then
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	end
end
-- сервер выпустил: выбираемся. Бежать можно сразу, камера догонит
local function comeOut()
	local at, head = view, eyes()
	if not at or not head or scareCam or warm or (head - at.Position).Magnitude > 16 then
		unhide()
		return
	end
	view, canLeave, leaving = nil, false, true
	UI.hide(false)
	ContextActionService:UnbindAction("Leave")
	ghost(plr, 1)
	Hideout.leave()
end
-- поворот головы в укрытии: дальше стенок не посмотреть
local function look(x: number, y: number)
	local side, up, down = Hideout.limits()
	yaw = math.clamp(yaw - x, -side, side)
	pitch = math.clamp(pitch - y, -down, up)
end
local before, recent, beforeAt = CFrame.new(), CFrame.new(), 0 -- камера долю секунды назад
local function leaveHide()
	if view and canLeave then
		Journal.close()
		Act:FireServer("LeaveHide")
	end
end
local function enterHide(cf: CFrame, kind: string)
	leaving = false
	view, canLeave = cf, false
	yaw, pitch = 0, 0
	setCrouch(false)
	ProximityPromptService.Enabled = false
	workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
	-- к приходу ответа сервера тело уже стоит в укрытии: если камера успела прыгнуть за ним, берём место до прыжка
	local from = workspace.CurrentCamera.CFrame
	local gap = from.Position - cf.Position
	if Vector3.new(gap.X, 0, gap.Z).Magnitude < 1 then
		from = before
	end
	Hideout.enter(kind, cf, map, from, function(name, volume, pitch)
		Sounds.play(name, nil, volume, pitch, "Hide")
	end)
	task.delay(Hideout.length(kind), function() -- пока забирается, выйти нельзя
		if view == cf then
			canLeave = true
			UI.hide(true, touch)
			ContextActionService:BindAction("Leave", function(_, st)
				if st == Enum.UserInputState.Begin then
					leaveHide()
				end
				return Sink
			end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
		end
	end)
end

---------------------------------------------------------------- наблюдение за напарниками
local function mates(): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		if p ~= plr and p:GetAttribute("InRun") and not p:GetAttribute("Out") and not p:GetAttribute("Escaped") and p.Character and p.Character:FindFirstChild("Head") then
			table.insert(out, p)
		end
	end
	return out
end
-- вытаскивают из укрытия
local function dragged(hid: any): boolean
	if not hid or not Gardener.rigged() or not Pull.start(hid.kind, hid.at, map, function(name, volume, pitch)
		Sounds.play(name, nil, volume, pitch, name ~= "Scream" and "Pull" or nil)
	end, scareCam) then
		Hideout.stop()
		return false
	end
	task.wait(Pull.length(hid.kind))
	UI.cutBlack()
	Pull.stop()
	Gardener.stage = nil
	ghost(plr, 0)
	return true
end
local function nextMate()
	ghost(watched, 0)
	local list = mates()
	if #list == 0 then
		watched = nil -- напарник возрождается: ждём
		return
	end
	local i = watched and table.find(list, watched) or 0
	watched = list[(i or 0) % #list + 1]
	local args = { name = (watched :: Player).DisplayName }
	UI.caption((#list == 1 or touch) and T("Watching: {name}", args) or T("Watching: {name}   [E]", args))
end
local function stopWatching()
	ghost(watched, 0)
	watching, watched = false, nil
	UI.caption(nil)
	ContextActionService:UnbindAction("NextMate")
end
local function watchMates()
	if State:GetAttribute("Phase") ~= "Playing" or not inRun() or #mates() == 0 then
		return
	end
	watching = true
	nextMate()
	UI.clearCard()
	UI.black(1, 1)
	ProximityPromptService.Enabled = false
	workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
	ContextActionService:BindAction("NextMate", function(_, st)
		if st == Enum.UserInputState.Begin then
			nextMate()
		end
		return Sink
	end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
end

---------------------------------------------------------------- персонаж
local function onCharacter(ch: Model)
	hum = ch:WaitForChild("Humanoid") :: Humanoid
	stamina, winded = Config.StaminaMax, false
	setCrouch(false)
	scareCam, warm = nil, nil
	prepId += 1
	stopWatching()
	Gardener.endScare()
	Pull.stop()
	unhide()
	UI.closeNote()
	workspace.CurrentCamera.CameraSubject = hum
	local root = ch:WaitForChild("HumanoidRootPart") :: BasePart -- взгляд туда, куда смотрит точка появления
	local eye = root.Position + Vector3.new(0, 1.5, 0)
	workspace.CurrentCamera.CFrame = CFrame.lookAt(eye, eye + root.CFrame.LookVector)
	UI.clearCard()
	UI.progress(nil)
	UI.showHud(inRun())
	if plr:GetAttribute("BootDone") then
		settle(0.4, 24, 4)
		if hum == ch:FindFirstChild("Humanoid") then
			UI.black(1, 2)
		end
	end
end

---------------------------------------------------------------- события сервера
local function refresh()
	UI.lives(State:GetAttribute("Lives") :: number, State:GetAttribute("Mode") == "Party")
end
State.AttributeChanged:Connect(refresh)
refresh()

-- Перед забегом камера за чёрным экраном облетает главные места: текстуры, тени и модели
-- прогружаются сейчас, а не когда вы впервые откроете дверь.
local WARM = {
	{ Vector3.new(0, 6, 16), Vector3.new(0, 8, -20) },
	{ Vector3.new(-16, 6.5, 4), Vector3.new(-28, 4, 20) },
	{ Vector3.new(24, 6.5, 20), Vector3.new(24, 4, -20) },
	{ Vector3.new(10, 19, 10), Vector3.new(-10, 15, -14) },
	{ Vector3.new(-20, 32, 0), Vector3.new(10, 30, 0) },
	{ Vector3.new(-39, 6.5, 4), Vector3.new(-58, 4, 18) },
	{ Vector3.new(39, 6.5, 13), Vector3.new(58, 4, 8) },
	{ Vector3.new(0, 6.5, -27), Vector3.new(0, 4, -48) },
	{ Vector3.new(-38, 20, 5), Vector3.new(-60, 17, 14) },
	{ Vector3.new(-75, 6, -30), Vector3.new(-120, 6, -20) },
	{ Vector3.new(70, 7, -14), Vector3.new(102, 2, -28) },
	{ Vector3.new(108, 6, 34), Vector3.new(116, 5, 10) },
	{ Vector3.new(-70, 7, -60), Vector3.new(-132, 6, -80) },
	{ Vector3.new(60, 7, -60), Vector3.new(100, 2, -88) },
	{ Vector3.new(0, 6, 31), Vector3.new(0, 5, 80) },
	{ Vector3.new(0, 40, 40), Vector3.new(0, 0, 100) },
	{ Vector3.new(0, 6, 146), Vector3.new(0, 6, 166) },
}
local warmed = false
local function prepare()
	HubView.close()
	Journal.close()
	unhide()
	UI.closeNote()
	UI.newRun()
	refresh()
	UI.showHud(false)
	UI.cutBlack()
	local night = Config.Nights[State:GetAttribute("Night") :: number]
	UI.card(T("Night {n}. {night}", { n = State:GetAttribute("Night"), night = Lang.of(night.Name) }), Lang.of(night.Text) .. "\n\n"
		.. T("Keys: {n}", { n = State:GetAttribute("KeysTotal") }) .. "     "
		.. T(State:GetAttribute("Mode") == "Party" and "Shared respawns: {n}" or "Respawns: {n}", { n = State:GetAttribute("Lives") }))
	UI.progress(0)
	Sounds.play("Door", nil, 0.8, 0.8)
	workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
	ProximityPromptService.Enabled = false
	prepId += 1
	local id = prepId
	local start = os.clock()
	-- в первый раз ждём сами модели и картинки, а не время: свет считается заново, когда меняется карта
	local first = not warmed
	local till = start + (State:GetAttribute("FirstRun") and 40 or first and 17 or 10) -- сервер ждёт 45 и 20 секунд
	warm = CFrame.lookAt(WARM[1][1], WARM[1][2])
	while first and Decor.busy and os.clock() < till - 9 do
		if id ~= prepId then
			return
		end
		UI.progress(0.4 * (1 - math.exp((start - os.clock()) / 5)))
		task.wait(0.2)
	end
	local from = first and 0.4 or 0
	local each = math.clamp((till - 5 - os.clock()) / #WARM, 0.12, 0.4)
	for i, q in WARM do
		if id ~= prepId then -- сервер не дождался и уже выпустил нас в сад
			return
		end
		warm = CFrame.lookAt(q[1], q[2])
		UI.progress(from + i / #WARM * (0.8 - from))
		if first then
			settle(each, 14, each * 2)
		else
			task.wait(0.12)
		end
	end
	while ContentProvider.RequestQueueSize > 0 and os.clock() < till - 5 and id == prepId do
		task.wait(0.1)
	end
	if id == prepId then
		warm = CFrame.lookAt(Vector3.new(0, 6, 16), Vector3.new(0, 8, -20)) -- отсюда начнётся забег
	end
	settle(math.max(first and 3 or 1.2, 5 - (os.clock() - start)), first and 180 or 90, math.clamp(till - os.clock(), 2, 6)) -- заодно успеть прочитать титр
	if first then
		calm(till)
	end
	warmed = not Decor.busy -- модели не успели — следующая ночь подождёт их снова
	if id ~= prepId then
		return
	end
	UI.progress(1)
	Act:FireServer("Ready")
end

local handlers: { [string]: (...any) -> () } = {
	Prepare = prepare,
	Hide = enterHide,
	Unhide = comeOut,
	Toast = function(text, args, time, icon)
		if args and args.place then
			args.place = T(args.place)
		end
		UI.event(icon, T(text, args), time)
	end,
	Note = function(id)
		ProximityPromptService.Enabled = false
		Sounds.play("Rustle", nil, 0.7, 1.4, "Paper")
		UI.note(Lang.of(Config.Notes[id].Title), Lang.of(Config.Notes[id].Text), Config.Notes[id].Look, function()
			ProximityPromptService.Enabled = view == nil
		end)
	end,
	KeyTaken = function(name, n, total, pos)
		Sounds.at("Key", pos)
		Sounds.play("Key", nil, 0.4)
		if name ~= plr.DisplayName then -- о своём ключе говорит список задач
			UI.event("Key", T("{name} found a key", { name = name }))
		end
		if n >= 2 then
			task.delay(1.5, function()
				Weather.strike(true)
			end)
		end
	end,
	GateOpened = function()
		Sounds.at("Unlock", (workspace :: any).Map.Gate.PromptPart.Position, 1.5)
		Sounds.play("Alert", nil, 1)
		task.spawn(Weather.strike, true)
	end,
	Caught = function(out, left, hid)
		Journal.close()
		UI.closeNote()
		UI.showHud(false)
		local cam = workspace.CurrentCamera
		scareCam, scareStart = cam.CFrame, os.clock()
		unhide(hid ~= nil)
		cam.CameraType = Enum.CameraType.Scriptable
		if not dragged(hid) then
			Gardener.jumpscare(scareCam :: CFrame)
			Sounds.play("Scream")
			task.wait(1.25)
		end
		UI.cutBlack()
		if out then
			Music.sting("Lost")
			UI.card(T("YOU STAY IN THE GARDEN"), T("There are no respawns left."), UI.RED)
			task.wait(3)
			scareCam = nil
			Gardener.endScare()
			watchMates()
		else
			local party = State:GetAttribute("Mode") == "Party"
			UI.card(T("HE FOUND YOU"), "", UI.RED)
			UI.cardLives(left, party)
		end
	end,
	Escaped = function()
		UI.showHud(false)
		UI.black(0, 1.5)
		Music.sting("Dawn")
		UI.card(T("YOU ESCAPED"), T("The gate creaks shut behind you.\nIn the attic window, the light goes out."))
		task.wait(5)
		watchMates()
	end,
}
for kind, f in Garden.handlers do
	handlers[kind] = f
end
Net.OnClientEvent:Connect(function(kind, ...)
	local h = handlers[kind]
	if h then
		h(...)
	end
end)
State:GetAttributeChangedSignal("Phase"):Connect(function()
	local p = State:GetAttribute("Phase")
	if not inRun() or (p ~= "Lost" and p ~= "Won") then
		return
	end
	stopWatching()
	if p == "Lost" then
		UI.showHud(false)
		UI.black(0, 1)
		UI.card(T("THE GARDEN KEEPS YOU"), T("You wake in the gatehouse."), UI.RED)
	elseif p == "Won" and not plr:GetAttribute("Escaped") then
		UI.showHud(false)
		UI.black(0, 1)
		Music.sting("Lost")
		UI.card(T("TOO LATE"), T("Someone got out, but the gate is locked again."), UI.RED)
	elseif p == "Won" then
		UI.black(0, 1)
		UI.card(T("THE NIGHT IS OVER"), T("The gate is locked again. Until next time."))
	end
end)

---------------------------------------------------------------- калитка: створки
local leaves = {}
for _, n in { "LeafL", "LeafR" } do
	local m = (map :: any).Gate:WaitForChild(n)
	local hinge = m:WaitForChild("Hinge").CFrame
	local list = {}
	for _, p in m:GetChildren() do
		if p:IsA("BasePart") then
			table.insert(list, { p, hinge:ToObjectSpace(p.CFrame) })
		end
	end
	table.insert(leaves, { hinge = hinge, list = list, sign = n == "LeafL" and -1 or 1, a = 0 })
end

---------------------------------------------------------------- обучение
-- один раз на игрока; возвращается, когда он прочитал
local function teach()
	local since = os.clock()
	while plr:GetAttribute("Taught") == nil and os.clock() - since < 6 do -- хранилище ещё не ответило, видел ли он его
		task.wait(0.1)
	end
	if plr:GetAttribute("Taught") or plr:GetAttribute("Pad") then
		return
	end
	local reading = true
	Guide.open(touch, function()
		reading = false
		Act:FireServer("Taught")
	end)
	while reading do
		task.wait(0.1)
	end
end

---------------------------------------------------------------- управление на телефоне
Prompts.start()
if touch then
	Touch.start({
		run = function()
			sprinting = not sprinting and not winded
			if sprinting then
				setCrouch(false)
			end
		end,
		crouch = function()
			setCrouch(not crouching)
			sprinting = false
		end,
		light = switchTorch,
		throw = function()
			Garden.throw()
		end,
		leave = leaveHide,
		next = nextMate,
	})
end

---------------------------------------------------------------- запуск мира
Lighting.ExposureCompensation += Config.Brightness
Sounds.prepare()
plr:SetAttribute("Boot", 0.75)
Weather.onStrike = Hands.onStrike
Weather.start(map, hub)
Decor.start(map, hub, touch, function() -- менять карту можно только за чёрным экраном
	return not plr:GetAttribute("BootDone") or warm ~= nil
end)
Gardener.start()
World.start()
Music.start(function(): string
	if not plr:GetAttribute("BootDone") or warm or scareCam then
		return "" -- загрузка и скример: музыка не мешает
	elseif not inRun() then
		return "Lodge"
	elseif State:GetAttribute("Phase") ~= "Playing" or plr:GetAttribute("Escaped") and not watching then
		return ""
	end
	local d = (Gardener.position - workspace.CurrentCamera.CFrame.Position).Magnitude
	if Gardener.state == "Chase" and d < 80 then
		return "Pursuit"
	elseif State:GetAttribute("GateOpen") then
		return "Escape"
	elseif Gardener.state == "Search" and d < 65 then
		return "Hunt"
	end
	return "Night"
end)
Steps.start()
HubView.start(State, Act, touch)
Journal.start(State, function()
	return plr:GetAttribute("BootDone") == true and not warm and not scareCam and not Guide.isOpen() and not plr:GetAttribute("Pad") and State:GetAttribute("Phase") ~= "Starting"
end, touch)
Tasks.start(State)
Garden.start(State, Act, touch, function()
	return not view and not scareCam and not watching and not Journal.isOpen()
end)
do -- заголовки записок стоят в подсказках
	local titles = {}
	for _, n in Config.Notes do
		table.insert(titles, n.Title)
	end
	Lang.prompts(workspace, titles)
end
for _, m in CollectionService:GetTagged("HideSpot") do -- напарник прячется: видно, как ходят дверцы
	local last: any = nil
	m:GetAttributeChangedSignal("Who"):Connect(function()
		local who = m:GetAttribute("Who")
		local mine = (who or last) == plr.UserId
		last = who
		local inside = m:FindFirstChild("Inside") :: BasePart?
		if mine or not inside or (inside.Position - workspace.CurrentCamera.CFrame.Position).Magnitude > 120 then
			return
		end
		local kind = m:GetAttribute("Kind")
		Hideout.witness(kind, inside.CFrame * CFrame.new(0, -3, 0), map)
		local name = kind == "Tomb" and "Groan" or (kind == "Bush" or kind == "Bed") and "Rustle" or "Creak"
		Sounds.at(name, inside.Position, 0.8, 1, "Hide")
	end)
end
plr.CharacterAdded:Connect(onCharacter)
task.spawn(function() -- экран загрузки уходит, когда сторожка уже нарисована и звуки на месте
	if not plr.Character then
		plr.CharacterAdded:Wait()
	end
	onCharacter(plr.Character :: Model)
	local start = os.clock()
	settle(4.8, 150, 12, function(k)
		plr:SetAttribute("Boot", 0.75 + 0.25 * k)
	end)
	while (Decor.busy or ContentProvider.RequestQueueSize > 0) and os.clock() - start < 25 do
		task.wait(0.1)
	end
	while Sounds.musicPending() and os.clock() - start < 20 do -- сторожка должна встретить музыкой
		task.wait(0.1)
	end
	if os.clock() - Decor.at < 4 then -- новая карта встала только что: дать движку пересчитать свет
		settle(1.5, 90, 5)
		calm(os.clock() + 5)
	end
	UI.black(1, 0)
	plr:SetAttribute("BootDone", true)
	Act:FireServer("Loaded")
	if not inRun() then
		teach()
	end
end)

---------------------------------------------------------------- каждый кадр
local heartT, dangerK = 0, 0
local tint = Instance.new("ColorCorrectionEffect")
tint.Name = "Danger"
tint.Parent = Lighting
local focus = Instance.new("DepthOfFieldEffect") -- в укрытии взгляд наружу: доски у самого лица чуть размыты
focus.Name = "HideFocus"
focus.FarIntensity, focus.NearIntensity, focus.FocusDistance, focus.InFocusRadius = 0, 0.3, 22, 19
focus.Enabled = false
focus.Parent = Lighting
UserInputService.TouchMoved:Connect(function(input: InputObject, taken: boolean) -- на телефоне головой крутит палец
	if view and canLeave and not taken and not Journal.isOpen() then
		look(input.Delta.X * 0.005, input.Delta.Y * 0.005)
	end
end)

RunService:BindToRenderStep("HorrorCamera", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	local cam = workspace.CurrentCamera
	local scene = Pull.step(dt)
	Gardener.stage = scene
	Gardener.update(dt)
	Pull.face = scene and Gardener.face or nil

	local hid, free = Hideout.step(dt, eyes())
	focus.Enabled = Hideout.mode() == "sit"
	if leaving and not hid then -- выбрался: камера снова у игрока
		leaving = false
		cam.CameraType = Enum.CameraType.Custom
		ProximityPromptService.Enabled = true
	end

	local mate = watched
	if warm then
		cam.CFrame = warm
	elseif scene then
		cam.CFrame = scene.cam
		ghost(plr, 1) -- своё тело стоит у выхода и загородило бы Садовника
	elseif watching and not scareCam then
		local ch = mate and mate.Character
		local head = ch and ch:FindFirstChild("Head") :: BasePart?
		if mate and head and mate:GetAttribute("InRun") and not mate:GetAttribute("Out") and not mate:GetAttribute("Escaped") then
			cam.CFrame = cam.CFrame:Lerp(head.CFrame, 1 - math.exp(-dt * 12)).Rotation + head.Position + Vector3.new(0, 0.3, 0)
			ghost(mate, 1)
		else
			nextMate()
		end
	elseif scareCam then
		local e = os.clock() - scareStart
		local s = math.max(0, 0.12 - e * 0.05)
		cam.CFrame = scareCam * CFrame.Angles((math.random() - 0.5) * s, (math.random() - 0.5) * s, (math.random() - 0.5) * s)
		cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + Vector3.new(cam.CFrame.LookVector.X, (math.random() - 0.5) * s, cam.CFrame.LookVector.Z))
	elseif hid then
		local reading = Journal.isOpen() -- дневник можно читать и здесь: мышь тогда нужна ему
		UserInputService.MouseBehavior = reading and Enum.MouseBehavior.Default or Enum.MouseBehavior.LockCenter
		if not reading then
			local d = UserInputService:GetMouseDelta()
			look(d.X * 0.003 * free, d.Y * 0.003 * free)
		end
		cam.CFrame = hid * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	else
		if os.clock() - beforeAt > 0.12 then
			before, recent, beforeAt = recent, cam.CFrame, os.clock()
		end
	end

	-- движение, выносливость, покачивание
	local h = hum
	if h and h.Parent and h.RootPart and not view and not scareCam then
		local v = h.RootPart.AssemblyLinearVelocity
		local sp = Vector3.new(v.X, 0, v.Z).Magnitude
		local moving = h.MoveDirection.Magnitude > 0.1
		if touch then
			moving = Touch.moving()
		end
		local run = sprinting and not crouching and not winded and moving
		if run then
			stamina = math.max(0, stamina - dt)
			if stamina <= 0 then
				winded = true
				sprinting = sprinting and not touch -- на телефоне бег включается касанием, а не удержанием
			end
		else
			stamina = math.min(Config.StaminaMax, stamina + Config.StaminaRegen * dt)
			if winded and stamina > Config.StaminaMax * 0.35 then
				winded = false
			end
		end
		h.WalkSpeed = run and Config.SprintSpeed or crouching and Config.CrouchSpeed or Config.WalkSpeed
		bobT += sp * dt * 0.62
		offY += ((crouching and -1.9 or 0) - offY) * math.min(1, dt * 9)
		local amp = math.clamp(sp / 18, 0, 1) * 0.16
		h.CameraOffset = Vector3.new(math.cos(bobT * 0.5) * amp * 0.6, offY + math.sin(bobT) * amp, 0)
		-- половицы скрипят под ногами
		if sp > 6.5 and bobT - lastStep > 6.28 then
			lastStep = bobT
			if World.inHouse(h.RootPart.Position) and math.random() < (run and 0.35 or 0.14) then
				Sounds.at("Creak", h.RootPart.Position - Vector3.new(0, 2, 0), 0.6, 0.9 + math.random() * 0.5, "Floor")
			end
		end
	end
	UI.stamina(stamina / Config.StaminaMax)
	-- стрелка мыши нужна только окнам; когда ходите, целит точка в середине экрана
	local booted, window = plr:GetAttribute("BootDone") == true, UI.windowOpen()
	UserInputService.MouseIconEnabled = window or not booted
	UI.aim(not touch and booted and not inRun() and not warm and not window)
	if touch then
		if Touch.rested(dt, sprinting, Touch.moving()) then
			sprinting = false
		end
		local quiet = not plr:GetAttribute("BootDone") or warm or scareCam or scene or Journal.isOpen() or Guide.isOpen() or plr:GetAttribute("Pad")
		Touch.show(quiet and "none" or view and (canLeave and "hide" or "none") or watching and "watch" or "walk", {
			run = sprinting, winded = winded, crouch = crouching, light = torchOn, garden = inRun(), bottles = plr:GetAttribute("Bottles") or 0, many = watching and #mates() > 1,
		})
	end

	Garden.update(dt, cam.CFrame.Position)
	if Garden.shake > 0.01 and not scareCam and not warm then
		local s = Garden.shake * 0.02
		cam.CFrame *= CFrame.Angles((math.random() - 0.5) * s, (math.random() - 0.5) * s, 0)
	end

	-- фонарик немного отстаёт от взгляда и сбоит рядом с Садовником
	local c = scene and scene.lamp or cam.CFrame
	local goal = c * CFrame.new(0.5, -0.5, 0)
	torch.CFrame = torch.CFrame:Lerp(goal, 1 - math.exp(-dt * 14)).Rotation + goal.Position
	local dist = (Gardener.position + Vector3.new(0, 4, 0) - c.Position).Magnitude
	local awake = inRun() and Gardener.awake()
	local glitch = awake and dist < 26 and math.noise(os.clock() * 9, 3.3) > 0.12
	beam.Enabled = (torchOn and inRun() and Hideout.lamp() and not glitch and not watching) or (scareCam ~= nil and not (scene and scene.dark))
	spill.Enabled = beam.Enabled
	halo.Enabled = inRun() and Hideout.lamp() and not (scene and scene.dark)

	-- близость опасности: сердце, цвет, виньетка
	local near = awake and math.clamp(1 - (dist - 8) / 42, 0, 1) or 0
	if Gardener.state == "Chase" and dist < 60 then
		near = math.max(near, 0.7)
	end
	dangerK += (near - dangerK) * math.min(1, dt * 2)
	UI.danger(dangerK)
	tint.Saturation = -0.35 * dangerK
	tint.Contrast = 0.05 * dangerK
	heartT -= dt
	if dangerK > 0.12 and heartT <= 0 and not scareCam then
		heartT = 1.15 - 0.72 * dangerK
		Sounds.play("Heart", nil, 0.3 + dangerK)
	end

	local open = State:GetAttribute("GateOpen") and 1.75 or 0
	for _, l in leaves do
		if math.abs(open - l.a) > 0.002 then
			l.a += (open - l.a) * (1 - math.exp(-dt * 1.4))
			for _, q in l.list do
				q[1].CFrame = l.hinge * CFrame.Angles(0, l.a * l.sign, 0) * q[2]
			end
		end
	end
end)
