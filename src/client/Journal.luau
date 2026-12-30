-- Дневник: план сада с делами на эту ночь, записки, достижения, обучение. Его можно читать и в укрытии. Открывается кнопкой слева вверху или клавишей J.
-- Игра при этом не останавливается. Данные — атрибуты GameState (см. server/Errands) и игрока (Found, Marks).
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Places = require(Shared:WaitForChild("Places")) :: any
local Lang = require(game:GetService("ReplicatedFirst"):WaitForChild("Lang")) :: any
local UI = require(script.Parent.UI)
local Sounds = require(script.Parent.Sounds)
local Guide = require(script.Parent.Guide)
local T = Lang.t

local Journal = {}
local plr = Players.LocalPlayer
local make, FACES = UI.make, UI.FACES
local PAPER, DIM, RED, NIGHT = Color3.fromRGB(222, 214, 196), Color3.fromRGB(150, 144, 130), Color3.fromRGB(150, 28, 24), Color3.fromRGB(16, 15, 16)
local State: any
local allowed: () -> boolean
local tab = "Garden"

local W, H = 1000, 540
local back = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.3, Text = "", AutoButtonColor = false, Visible = false, Modal = true, ZIndex = 5 }, UI.full)
local sheet = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, ZIndex = 5 }, back)
local scale = make("UIScale", {}, sheet)

local function text(x: number, y: number, w: number, h: number, size: number, str: string, props: { [string]: any }?, parent: Instance?): any
	local l = make("TextLabel", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), TextSize = size, Text = str, TextStrokeTransparency = 1,
		TextXAlignment = "Left", TextYAlignment = "Center", TextWrapped = true, ZIndex = 6,
	}, parent or sheet)
	for k, v in props or {} do
		l[k] = v
	end
	return l
end
local function button(x: number, y: number, w: number, h: number, size: number, str: string, act: () -> (), parent: Instance?): any
	local b = make("TextButton", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), TextSize = size, Text = str, TextStrokeTransparency = 1, FontFace = FACES.Label,
		BackgroundColor3 = NIGHT, BackgroundTransparency = 0.15, AutoButtonColor = false, ZIndex = 6,
	}, parent or sheet)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
	b.Activated:Connect(function()
		Sounds.play("Rustle", nil, 0.5, 1.5)
		act()
	end)
	return b
end
local function set(name: string): { [string]: boolean }
	local out = {}
	for _, k in string.split(plr:GetAttribute(name) or "", ",") do
		if k ~= "" then
			out[k] = true
		end
	end
	return out
end

local pages, tabs = {}, {}
for i, n in { "Garden", "Notes", "Achievements", "How to Play" } do
	pages[n] = make("Frame", { Position = UDim2.fromOffset(0, 66), Size = UDim2.fromOffset(W, H - 66), BackgroundTransparency = 1, Visible = false, ZIndex = 5 }, sheet)
	tabs[n] = button(10 + (i - 1) * 182, 4, 174, 52, 22, T(n), function()
		tab = n
		Journal.refresh()
	end)
end
button(W - 250, 4, 240, 52, 22, T("Close the journal"), function()
	Journal.close()
end)

---------------------------------------------------------------- план: вид сверху, север (калитка) вверху
local K, CX, ZTOP = 1.68, 262, 178 -- точек на стад; где на листе x = 0; какой z у верхнего края
local plan = pages.Garden
local function spot(x: number, z: number): (number, number)
	return CX - x * K, (ZTOP - z) * K -- как видно с крыльца: калитка впереди, теплица слева
end
local function room(a: any, name: boolean)
	local x, y = spot(a[3], a[5])
	local house = a[6] == 1
	local f = make("Frame", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset((a[3] - a[2]) * K, (a[5] - a[4]) * K),
		BackgroundColor3 = house and Color3.fromRGB(70, 54, 44) or a[1] == "Hedge Maze" and Color3.fromRGB(30, 48, 28) or Color3.fromRGB(44, 46, 44), BackgroundTransparency = 0.25, ZIndex = 6,
	}, plan)
	make("UIStroke", { Color = DIM, Transparency = house and 0.4 or 0.75, Thickness = 1 }, f)
	if name then
		local w = math.max((a[3] - a[2]) * K, 96)
		make("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(w, 34), TextSize = w > 100 and 16 or 13, Text = T(a[1]), TextStrokeTransparency = 0.5,
			TextWrapped = true, ZIndex = 7,
		}, f)
	end
end
local rings = {}
local here = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = Color3.fromRGB(232, 190, 96), Rotation = 45, ZIndex = 9 }, plan)
local floorText = text(550, 0, 430, 26, 17, "", { TextColor3 = DIM, FontFace = FACES.Italic }, plan)
local keysText = text(550, 26, 430, 56, 17, "", { FontFace = FACES.Typed, TextYAlignment = "Top" }, plan)
text(550, 84, 430, 34, 24, T("Things to do"), nil, plan)
local errands = {}
for i = 1, 7 do
	errands[i] = {
		dot = make("Frame", { Position = UDim2.fromOffset(554, 134 + (i - 1) * 48), Size = UDim2.fromOffset(10, 10), BackgroundColor3 = PAPER, Rotation = 45, ZIndex = 7 }, plan),
		line = text(580, 118 + (i - 1) * 48, 410, 44, 17, "", nil, plan),
	}
end
local LIST = {
	{ "Flowers", "Lay white flowers from the greenhouse on the fresh grave: a respawn" },
	{ "Portrait", "Gather the torn portrait for the gallery: {n} of {total}. Shows every key" },
	{ "Scarecrow", "Turn the scarecrow in the garden beds: points at a key" },
	{ "Well", "Haul up the bucket from the well" },
	{ "Bell", "Ring the chapel bell: he will go there" },
	{ "Box", "Wind up the nursery music box: he will go there" },
}
local function drawGarden()
	local on = plr:GetAttribute("InRun") == true
	local done = {}
	for _, k in string.split(State:GetAttribute("Done") or "", ",") do
		done[k] = true
	end
	keysText.Text = on and T("Keys: {n}", { n = `{State:GetAttribute("Keys")} / {State:GetAttribute("KeysTotal")}` }) .. "\n"
		.. T("House: {house}   Grounds: {yard}   Maze: {maze}", { house = State:GetAttribute("KeysHouse") or 0, yard = State:GetAttribute("KeysYard") or 0, maze = State:GetAttribute("KeysMaze") or 0 }) or ""
	for i, q in errands do
		local e = LIST[i]
		local burrows = State:GetAttribute("Burrows") or 0
		q.dot.Visible, q.line.Visible = on and (e ~= nil or burrows > 0), true
		if not on then
			q.line.Text = i == 1 and T("Things to do appear once you are in the garden.") or ""
		elseif e then
			q.line.Text = T(e[2], { n = State:GetAttribute("Scraps") or 0, total = Config.Errands.Pieces })
		else
			q.line.Text = burrows > 0 and T("Fill in his burrows: {n}", { n = burrows }) or ""
		end
		local ready = on and e and done[e[1]]
		q.line.TextTransparency, q.dot.BackgroundTransparency = ready and 0.6 or 0, ready and 0.6 or 0
		q.dot.BackgroundColor3 = ready and DIM or Color3.fromRGB(232, 190, 96)
	end
	for _, r in rings do
		r:Destroy()
	end
	table.clear(rings)
	for _, p in string.split(on and State:GetAttribute("Marked") or "", ";") do
		local v = string.split(p, ",")
		if #v == 3 then
			local x, y = spot(tonumber(v[1]) or 0, tonumber(v[3]) or 0)
			local r = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, ZIndex = 8 }, plan)
			make("UICorner", { CornerRadius = UDim.new(1, 0) }, r)
			make("UIStroke", { Color = Color3.fromRGB(214, 70, 50), Thickness = 3 }, r)
			local place = Places.at(Vector3.new(tonumber(v[1]) or 0, tonumber(v[2]) or 0, tonumber(v[3]) or 0))
			if place and Places.floor(Vector3.new(tonumber(v[1]) or 0, tonumber(v[2]) or 0, tonumber(v[3]) or 0)) > 0 then -- этаж по плану не виден, поэтому комната подписана
				make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 1), Size = UDim2.fromOffset(120, 15), TextSize = 12, TextColor3 = Color3.fromRGB(240, 130, 104), TextStrokeTransparency = 0.3, Text = T(place), ZIndex = 10 }, r)
			end
			table.insert(rings, r)
		end
	end
end
-- где вы сейчас; в сторожке плана нет
local function track()
	local ch = plr.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	local on = root ~= nil and plr:GetAttribute("InRun") == true
	here.Visible = on
	if on then
		local p = root.Position
		local x, y = spot(math.clamp(p.X, -150, 150), math.clamp(p.Z, -104, 176))
		here.Position = UDim2.fromOffset(x, y)
		local name = Places.at(p)
		floorText.Text = T("You are here") .. (name and ": " .. T(name) or "")
	else
		floorText.Text = ""
	end
end

---------------------------------------------------------------- записки
local noteHead = text(12, 0, 700, 28, 19, "", { TextColor3 = DIM, FontFace = FACES.Italic }, pages.Notes)
local noteButtons = {}
for i, n in Config.Notes do
	local col, row = (i - 1) % 3, (i - 1) // 3
	noteButtons[i] = button(10 + col * 328, 32 + row * 62, 318, 54, 18, "", function()
		if set("Found")[tostring(i)] then
			UI.note(Lang.of(n.Title), Lang.of(n.Text), n.Look, function() end)
		end
	end, pages.Notes)
end
local function drawNotes()
	local found, count = set("Found"), 0
	for i, b in noteButtons do
		local n = Config.Notes[i]
		local have = found[tostring(i)]
		count += have and 1 or 0
		local why = T(n.Hidden and "Hidden" or "Not found yet")
		if n.Night then
			why ..= ". " .. T("From night {n}", { n = n.Night })
		end
		b.Text = have and Lang.of(n.Title) or why
		b.TextColor3, b.BackgroundTransparency = have and PAPER or DIM, have and 0.15 or 0.6
		b.TextSize = have and 18 or 16
	end
	noteHead.Text = T("Found: {n} of {total}", { n = count, total = #Config.Notes })
end

---------------------------------------------------------------- достижения
local markHead = text(12, 0, 700, 28, 19, "", { TextColor3 = DIM, FontFace = FACES.Italic }, pages.Achievements)
local cards = {}
for i, m in Config.Marks do
	local col, row = (i - 1) % 3, (i - 1) // 3
	local f = make("Frame", { Position = UDim2.fromOffset(10 + col * 328, 32 + row * 73), Size = UDim2.fromOffset(318, 66), BackgroundColor3 = NIGHT, BackgroundTransparency = 0.15, ZIndex = 6 }, pages.Achievements)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, f)
	local edge = make("UIStroke", { Color = RED, Thickness = 2 }, f)
	local name = text(12, 3, 298, 24, 18, Lang.of(m.Name), { ZIndex = 7 }, f)
	local about = text(12, 27, 298, 36, 14, Lang.of(m.Text), { TextColor3 = DIM, TextYAlignment = "Top", ZIndex = 7 }, f)
	cards[i] = { f = f, edge = edge, name = name, about = about }
end
local function drawMarks()
	local got, count = set("Marks"), 0
	for i, c in cards do
		local have = got[Config.Marks[i].Id] == true
		count += have and 1 or 0
		c.edge.Transparency, c.f.BackgroundTransparency = have and 0.1 or 0.9, have and 0.1 or 0.6
		c.name.TextColor3 = have and PAPER or DIM
	end
	markHead.Text = T("Found: {n} of {total}", { n = count, total = #cards })
end

---------------------------------------------------------------- открыть и закрыть
local function fit()
	local v = UI.full.AbsoluteSize
	scale.Scale = math.clamp(math.min(v.X / (W + 90), v.Y / (H + 24)), 0.3, 1.25)
end
function Journal.refresh()
	if not back.Visible then
		return
	end
	for n, p in pages do
		p.Visible = n == tab
		tabs[n].BackgroundColor3 = n == tab and RED or NIGHT
	end
	drawGarden()
	drawNotes()
	drawMarks()
	track()
end
function Journal.close()
	if back.Visible then
		back.Visible = false
		UI.closeNote()
	end
end
function Journal.isOpen(): boolean
	return back.Visible
end
function Journal.toggle()
	if back.Visible then
		Journal.close()
	elseif allowed() then
		back.Visible = true
		fit()
		Journal.refresh()
		if UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
			GuiService.SelectedObject = tabs.Garden
		end
	end
	Sounds.play("Rustle", nil, 0.6, 1.2)
end

function Journal.start(state: Instance, can: () -> boolean, touch: boolean)
	State, allowed = state, can
	for _, a in Places.Areas do
		if a[6] <= 1 then
			room(a, a[6] == 0) -- комнаты дома мелкие, их названия всплывают, когда входишь
		end
	end
	local x, y = spot(0, 0)
	make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(120, 24), TextSize = 17, Text = T("House"), TextStrokeTransparency = 0.4, ZIndex = 7 }, plan)
	Guide.fill(pages["How to Play"], 60, 30, W - 120, touch, 6)
	UI.journal(touch and "" or "J", Journal.toggle)
	ContextActionService:BindAction("Journal", function(_, st)
		if st == Enum.UserInputState.Begin then
			Journal.toggle()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.J, Enum.KeyCode.DPadUp)
	State.AttributeChanged:Connect(Journal.refresh)
	plr.AttributeChanged:Connect(Journal.refresh)
	UI.full:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	RunService.Heartbeat:Connect(function()
		if back.Visible then
			if allowed() then
				track()
			else
				Journal.close()
			end
		end
	end)
end

return Journal
