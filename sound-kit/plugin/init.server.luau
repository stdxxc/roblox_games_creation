-- SoundKit: панель громкости звуков в Roblox Studio. Список звуков и числа берёт из самой игры (ReplicatedStorage.Shared),
-- поэтому после новой версии игры переустанавливать её не нужно.
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Link = require(script.Link) :: any

local toolbar = plugin:CreateToolbar("SoundKit")
local button = toolbar:CreateButton("SoundKit", "Громкость каждого звука отдельно", "", "Звук")
button.ClickableWhenViewportHidden = true
local widget = plugin:CreateDockWidgetPluginGuiAsync("SoundKit", DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 340, 640, 300, 260))
widget.Title = "SoundKit: звук"
widget.Name = "SoundKit"
local SAVED = `SoundKit {game.PlaceId} {game.Name}` -- подобранное во время теста, если связи с редактором не было

local playing = false
local function checkMode(): boolean
	local now = RunService:IsRunning() or Link.inTest()
	local changed = now ~= playing
	playing = now
	return changed
end
checkMode()

---------------------------------------------------------------- данные игры
local Kit: any, Config: any, Marks: any = nil, nil, nil
local function load(): string?
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	if not (shared and shared:FindFirstChild("SoundKit")) then
		return "В этом проекте нет SoundKit."
	end
	local copy = shared:Clone() -- копия: иначе Studio отдаст прошлую версию скриптов из памяти
	local ok, err = pcall(function()
		Kit, Config = require(copy.SoundKit) :: any, require(copy.Config) :: any
		Marks = { SoundPack = require(copy.SoundPack), MusicPack = require(copy.MusicPack) }
	end)
	return not ok and "Не прочитал звуки игры: " .. tostring(err) or nil
end

---------------------------------------------------------------- настройки
local function export(): string
	local f = Kit and Kit.folder()
	local names, out = {}, {}
	for k, v in f and f:GetAttributes() or {} do
		if type(v) == "number" then
			table.insert(names, k)
		end
	end
	table.sort(names)
	for _, k in names do
		table.insert(out, { k, math.round(f:GetAttribute(k) * 1000) / 1000 })
	end
	return HttpService:JSONEncode(out)
end
local function import(text: string)
	local ok, data = pcall(function()
		return HttpService:JSONDecode(text)
	end)
	local f = Kit and Kit.folder()
	if not ok or type(data) ~= "table" or not f then
		return
	end
	local new = {}
	for _, q in data do
		if type(q) == "table" and type(q[1]) == "string" and type(q[2]) == "number" then
			new[q[1]] = q[2]
		end
	end
	for k in f:GetAttributes() do
		if new[k] == nil then
			f:SetAttribute(k, nil)
		end
	end
	for k, v in new do
		f:SetAttribute(k, v)
	end
end

local recording: string? = nil
local sentAt = 0
local function share(final: boolean)
	if final or os.clock() - sentAt > 0.05 then
		sentAt = os.clock()
		Link.send((final and "F" or "L") .. export())
	end
end
local function begin(name: string)
	if not playing and not recording then
		recording = ChangeHistoryService:TryBeginRecording("SoundKit: " .. name)
	end
end
local function finish(quiet: boolean?)
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
		recording = nil
	end
	if not quiet then
		share(true)
	end
	if playing then
		pcall(function()
			plugin:SetSetting(SAVED, export())
		end)
	end
end
local function set(name: string, v: number?)
	local f = Kit.folder()
	if f then
		f:SetAttribute(name, v ~= 1 and v or nil)
	end
end

---------------------------------------------------------------- вид
local function theme(name: string, other: Color3): Color3
	local ok, c = pcall(function()
		return (settings() :: any).Studio.Theme:GetColor((Enum.StudioStyleGuideColor :: any)[name])
	end)
	return ok and typeof(c) == "Color3" and c or other
end
local BACK, TEXT = theme("MainBackground", Color3.fromRGB(46, 46, 46)), theme("MainText", Color3.fromRGB(204, 204, 204))
local DIM, FIELD = theme("DimmedText", Color3.fromRGB(140, 140, 140)), theme("InputFieldBackground", Color3.fromRGB(37, 37, 37))
local BUTTON, FILL = theme("Button", Color3.fromRGB(60, 60, 60)), Color3.fromRGB(80, 160, 220)
local LINE = BACK:Lerp(TEXT, 0.35)

local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local o = Instance.new(class) :: any
	if o:IsA("GuiObject") then
		o.BorderSizePixel, o.BackgroundColor3 = 0, BACK
	end
	if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then
		o.Font, o.TextSize, o.TextColor3 = Enum.Font.SourceSans, 16, TEXT
	end
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function round(o: any): any
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, o)
	return o
end
local function column(parent: Instance, gap: number, pad: number): any
	local f = make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, parent)
	make("UIListLayout", { Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder }, f)
	make("UIPadding", { PaddingLeft = UDim.new(0, pad), PaddingRight = UDim.new(0, pad), PaddingTop = UDim.new(0, pad), PaddingBottom = UDim.new(0, pad) }, f)
	return f
end
local function label(parent: Instance, text: string, dim: boolean?): any
	return make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = text, TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = dim and DIM or TEXT, TextSize = dim and 14 or 16,
	}, parent)
end
local function press(parent: Instance, text: string, act: () -> ()): any
	local b = round(make("TextButton", { Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = BUTTON, Text = text }, parent))
	b.Activated:Connect(act)
	return b
end

-- ползунок: положение 0…1 <-> число. У громкости 100 % стоит посередине, справа — до 300 %
local VOLUME = {
	to = function(k: number): number
		return k <= 0.5 and k * 2 or 1 + (k - 0.5) * 4
	end,
	from = function(v: number): number
		return v <= 1 and v / 2 or 0.5 + (v - 1) / 4
	end,
	lo = 0, hi = 3,
}
local PITCH = {
	to = function(k: number): number
		return 2 ^ (k * 2 - 1)
	end,
	from = function(v: number): number
		return (math.log(v, 2) + 1) / 2
	end,
	lo = 0.5, hi = 2,
}

---------------------------------------------------------------- прослушивание
local heard: Sound?, heardKey: string?, stopHearing: () -> () = nil, nil, function() end
local turn = 0
local function hear(entry: any, changed: () -> (), say: (string) -> ())
	local same = heardKey == entry.Key
	stopHearing()
	if same then
		return
	end
	local name = entry.Sound or entry.Key
	local def = Config.Sounds[name]
	local pack = Marks.MusicPack[name] and "MusicPack" or "SoundPack"
	local list = Marks[pack][name]
	if not (def and list) then
		say("У этого звука нет записи")
		return
	end
	turn += 1
	local region = list[turn % #list + 1]
	-- в редакторе звук играет, только если лежит внутри окна плагина
	local s = make("Sound", {
		SoundId = Config[pack], PlaybackRegionsEnabled = true, PlaybackRegion = NumberRange.new(region[1], region[2]),
		Volume = def.Pack * (entry.Volume or 1) * Kit.volume(entry.Key), PlaybackSpeed = (entry.Pitch or 1) * Kit.pitch(entry.Key),
	}, widget)
	heard, heardKey = s, entry.Key
	local mine = true
	stopHearing = function()
		if mine then
			mine = false
			heard, heardKey = nil, nil
			s:Destroy()
			changed()
		end
	end
	local stop = stopHearing
	s:Play()
	changed()
	task.delay(math.min(12, (region[2] - region[1]) / s.PlaybackSpeed) + (s.IsLoaded and 0.1 or 1.5), stop)
end
local function retune(find: (string) -> any)
	local entry = heardKey and find(heardKey)
	if heard and entry then
		heard.Volume = Config.Sounds[entry.Sound or entry.Key].Pack * (entry.Volume or 1) * Kit.volume(entry.Key)
		heard.PlaybackSpeed = (entry.Pitch or 1) * Kit.pitch(entry.Key)
	end
end

---------------------------------------------------------------- панель
local conns: { RBXScriptConnection } = {}
local opened: { [string]: boolean } = {}
local dragging = false
local root: any = nil
local scrollAt = Vector2.zero
local rebuild: () -> ()

local function slider(parent: Instance, cover: any, title: string, name: string, scale: any, entry: any?, say: (string) -> ()): () -> ()
	local box = make("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1 }, parent)
	local left = 0
	local play: any = nil
	if entry then
		left = 30
		play = round(make("TextButton", { Size = UDim2.fromOffset(24, 22), BackgroundColor3 = BUTTON, TextSize = 13, Text = "▶" }, box))
		play.Activated:Connect(function()
			hear(entry, function()
				play.Text = heardKey == entry.Key and "■" or "▶"
			end, say)
		end)
	end
	make("TextLabel", {
		Position = UDim2.fromOffset(left, 0), Size = UDim2.new(1, -left - 58, 0, 22), BackgroundTransparency = 1, Text = title, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
	}, box)
	local value = round(make("TextBox", { Position = UDim2.new(1, -54, 0, 0), Size = UDim2.fromOffset(54, 22), BackgroundColor3 = FIELD, ClearTextOnFocus = true, Text = "" }, box))
	local track = make("TextButton", { Position = UDim2.new(0, left, 0, 24), Size = UDim2.new(1, -left, 0, 14), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, box)
	local line = round(make("Frame", { Position = UDim2.new(0, 0, 0.5, -2), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = LINE, Active = false }, track))
	local fill = round(make("Frame", { Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = FILL }, line))
	make("Frame", { Position = UDim2.new(0.5, 0, 0, 1), Size = UDim2.new(0, 1, 1, -2), BackgroundColor3 = DIM }, track) -- отметка 100 %
	local knob = round(make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(8, 14), BackgroundColor3 = TEXT }, track))

	local function read(): number
		local f = Kit.folder()
		local v = f and f:GetAttribute(name)
		return type(v) == "number" and v == v and math.clamp(v, scale.lo, scale.hi) or 1
	end
	local function show()
		local v = read()
		local k = math.clamp(scale.from(v), 0, 1)
		fill.Size, knob.Position = UDim2.fromScale(k, 1), UDim2.fromScale(k, 0.5)
		if not value:IsFocused() then
			value.Text = `{math.round(v * 100)}%`
		end
		value.TextColor3 = v == 1 and DIM or TEXT
	end
	local function at(x: number)
		local k = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
		local v = math.round(scale.to(k) * 100) / 100
		set(name, math.abs(k - 0.5) < 0.02 and 1 or v) -- у середины прилипает к 100 %
		share(false)
	end
	track.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 or dragging then
			return
		end
		dragging, cover.Visible = true, true
		begin(title)
		at(input.Position.X)
		local move, up, over
		move = cover.InputChanged:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseMovement then
				at(i.Position.X)
			end
		end)
		local function done()
			if dragging then
				dragging, cover.Visible = false, false
				move:Disconnect()
				up:Disconnect()
				over:Disconnect()
				finish()
			end
		end
		up = input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				done()
			end
		end)
		over = cover.InputEnded:Connect(function(i) -- отпустили над накладкой, когда сам ползунок этого уже не видит
			if i.UserInputType == Enum.UserInputType.MouseButton1 then
				done()
			end
		end)
	end)
	value.FocusLost:Connect(function()
		local n = tonumber((string.gsub(string.gsub(value.Text, ",", "."), "[%%%s]", "")))
		if n then
			begin(title)
			set(name, math.clamp(n / 100, scale.lo, scale.hi))
			finish()
		end
		show()
	end)
	show()
	return show
end

function rebuild()
	for _, c in conns do
		c:Disconnect()
	end
	table.clear(conns)
	stopHearing()
	dragging = false
	if root then
		scrollAt = root.List.CanvasPosition
		root:Destroy()
	end
	root = make("Frame", { Size = UDim2.fromScale(1, 1) }, widget)
	local scroll = make("ScrollingFrame", {
		Name = "List", Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 8, ScrollingDirection = Enum.ScrollingDirection.Y,
	}, root)
	local cover = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 50 }, root)
	local list = column(scroll, 8, 8)
	list.Size = UDim2.new(1, -8, 0, 0)
	local err = load()
	if err then
		label(list, err)
		return
	end
	local folder = Kit.folder()
	if not folder then
		if playing then
			label(list, "Остановите тест и откройте панель ещё раз.")
			return
		end
		folder = make("Configuration", { Name = Kit.FOLDER }, ReplicatedStorage)
	end
	local note = label(list, "", true)
	note.Visible = false
	local function say(text: string)
		note.Visible, note.Text = text ~= "", text
	end
	if playing and not Link.alive() then
		say("Идёт тест. После остановки нажмите «Взять из теста».")
	elseif playing then
		say("Идёт тест. Настройки сохраняются в проект.")
	else
		local ok, saved = pcall(function()
			return plugin:GetSetting(SAVED)
		end)
		if ok and type(saved) == "string" and not Link.alive() then
			if saved == export() then
				plugin:SetSetting(SAVED, nil)
			else
				press(list, "Взять из теста", function()
					begin("настройки из теста")
					import(saved)
					finish()
					plugin:SetSetting(SAVED, nil)
					rebuild()
				end)
				press(list, "Забыть настройки теста", function()
					plugin:SetSetting(SAVED, nil)
					rebuild()
				end)
			end
		end
	end

	local shows, byKey = {}, {}
	table.insert(shows, slider(list, cover, "Все звуки", "All", VOLUME, nil, say))
	for _, part in Kit.list do
		local card = round(column(list, 0, 0))
		card.BackgroundTransparency, card.BackgroundColor3 = 0, BACK:Lerp(TEXT, 0.06)
		local head = round(make("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = BUTTON, Font = Enum.Font.SourceSansBold, TextXAlignment = Enum.TextXAlignment.Left }, card))
		local body = column(card, 8, 8)
		local names = { "All_" .. part.Key }
		local function fold()
			local changed = 0
			for _, n in names do
				changed += folder:GetAttribute(n) ~= nil and 1 or 0
			end
			body.Visible = opened[part.Key] == true
			head.Text = `  {body.Visible and "▼" or "►"}  {part.Title}{changed > 0 and `  (изменено: {changed})` or ""}`
		end
		head.Activated:Connect(function()
			opened[part.Key] = not opened[part.Key]
			fold()
		end)
		table.insert(shows, slider(body, cover, "Весь раздел", "All_" .. part.Key, VOLUME, nil, say))
		for _, entry in part.Sounds do
			byKey[entry.Key] = entry
			table.insert(names, entry.Key)
			table.insert(shows, slider(body, cover, entry.Title, entry.Key, VOLUME, entry, say))
			if not entry.NoPitch then
				table.insert(names, entry.Key .. "_Pitch")
				local inner = make("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1 }, body)
				make("UIPadding", { PaddingLeft = UDim.new(0, 30) }, inner)
				table.insert(shows, slider(inner, cover, "высота", entry.Key .. "_Pitch", PITCH, nil, say))
			end
		end
		press(body, "Сбросить раздел", function()
			begin("сброс: " .. part.Title)
			for _, n in names do
				set(n, nil)
			end
			finish()
		end)
		table.insert(shows, fold)
		fold()
	end
	press(list, "Сбросить всё", function()
		begin("сброс всех звуков")
		for k in folder:GetAttributes() do
			set(k, nil)
		end
		finish()
	end)
	-- настройки меняет не только панель: отмена, окно Properties, другая копия плагина
	local queued = false
	table.insert(conns, folder.AttributeChanged:Connect(function()
		if not queued then
			queued = true
			task.defer(function()
				queued = false
				if folder.Parent and root then
					for _, show in shows do
						show()
					end
					retune(function(k)
						return byKey[k]
					end)
				end
			end)
		end
	end))
	scroll.CanvasPosition = scrollAt
end

---------------------------------------------------------------- запуск
local function got(text: string, from: any)
	local final = string.sub(text, 1, 1) == "F"
	if not Kit and load() then
		return
	end
	if playing then
		import(string.sub(text, 2))
		return
	end
	Link.send(text, from) -- копии теста связаны только с редактором
	if final then
		begin("настройки из теста")
		import(string.sub(text, 2))
		finish(true)
	end
end
RunService.Heartbeat:Connect(function()
	if checkMode() and widget.Enabled then
		rebuild()
	end
end)
local function open()
	button:SetActive(widget.Enabled)
	if widget.Enabled then
		rebuild()
	else
		stopHearing()
	end
end
button.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)
widget:GetPropertyChangedSignal("Enabled"):Connect(open)
plugin.Unloading:Connect(function()
	stopHearing()
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel)
	end
end)
Link.start(got, function()
	if widget.Enabled and not dragging then
		rebuild()
	end
end)
if widget.Enabled then
	open()
end
