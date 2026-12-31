-- Управление на телефоне: свой джойстик и круглые кнопки со значками. Вид общий с остальным интерфейсом (UI.round).
-- Стандартное управление Roblox выключает сервер (DevTouchMovementMode = Scriptable, с клиента это запрещено): вместе с ним уходит и кнопка прыжка, прыгать тут нельзя.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local UI = require(script.Parent.UI)

local Touch = {}
local plr = Players.LocalPlayer
local R, DEAD = 56, 0.14 -- радиус круга джойстика; малые отклонения не считаются
local REST = 1.5 -- сколько секунд постоять, чтобы бег выключился
local HOME = Vector2.new(106, 104) -- где круг ждёт пальца: от левого нижнего угла

-- где кнопка: x и y центра от правого нижнего угла, поперечник, когда видна
local SPEC = {
	{ "run", "Run", -68, -68, 76, "walk" },
	{ "crouch", "Crouch", -150, -50, 58, "walk" },
	{ "light", "Light", -50, -150, 58, "walk" },
	{ "throw", "Throw", -132, -132, 58, "walk" },
	{ "leave", "Leave", -68, -68, 76, "hide" },
	{ "next", "Next", -68, -68, 66, "watch" },
}
local buttons: { [string]: any } = {}
local mode, stamp = "none", ""
local zone: any, ring: any, ringEdge: any, knob: any
local held: InputObject? = nil
local origin, push = Vector2.zero, Vector2.zero
local running, still = false, 0

-- именно нажали здесь: палец, который приехал сюда с другого места экрана, не считается
local function pressed(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch and input.UserInputState == Enum.UserInputState.Begin
end

-- отклонение пальца в долях радиуса -> куда и насколько быстро идти. Бег всегда в полную силу:
-- иначе при пальце на полпути он выходит не быстрее шага, и кажется, что кнопка не работает
function Touch.vector(d: Vector2, run: boolean?): Vector2
	local m = d.Magnitude
	if m < DEAD then
		return Vector2.zero
	end
	return d / m * (run and 1 or math.min(1, (m - DEAD) / (0.85 - DEAD)))
end

local function draw()
	local h = zone.AbsoluteSize.Y
	local at = held and origin or Vector2.new(HOME.X, h - HOME.Y)
	ring.Position = UDim2.fromOffset(at.X, at.Y)
	local d = push.Magnitude > 1 and push.Unit or push
	knob.Position = UDim2.new(0.5, d.X * R * 0.72, 0.5, d.Y * R * 0.72)
	ringEdge.Transparency, ring.BackgroundTransparency = held and 0.5 or 0.78, held and 0.7 or 0.82
	knob.BackgroundTransparency = held and 0.45 or 0.75
end
local function release()
	if held then
		held, push = nil, Vector2.zero
		plr:Move(Vector3.zero, true)
		draw()
	end
end
local function follow(input: InputObject)
	local p = Vector2.new(input.Position.X, input.Position.Y) - zone.AbsolutePosition
	push = (p - origin) / R
	draw()
end

-- идёт ли игрок. Спрашиваем сам джойстик: Humanoid.MoveDirection при своём управлении может оставаться нулём
function Touch.moving(): boolean
	return held ~= nil and push.Magnitude >= DEAD
end

-- Бег переживает короткую остановку: палец можно отпустить и поставить снова. true — стоит уже давно, пора выключать.
function Touch.rested(dt: number, run: boolean, moving: boolean): boolean
	still = run and not moving and still + dt or 0
	return still > REST
end

-- каждый кадр: что сейчас показывать и что из этого включено
function Touch.show(now: string, on: { [string]: any })
	if now ~= "walk" then
		release()
	end
	running = on.run == true
	local key = `{now} {on.run} {on.winded} {on.crouch} {on.light} {on.garden} {on.bottles} {on.many}`
	if key ~= stamp then
		stamp, mode = key, now
		zone.Visible = now == "walk"
		for _, s in SPEC do
			local b = buttons[s[1] :: string]
			local id = s[1]
			b.frame.Visible = s[6] == now and (id ~= "light" or on.garden == true) and (id ~= "throw" or (on.bottles or 0) > 0) and (id ~= "next" or on.many == true)
			local lit = on[id :: string] == true
			b.frame.BackgroundTransparency, b.edge.Transparency, b.icon.ImageTransparency = lit and 0.3 or 0.66, lit and 0.1 or 0.72, lit and 0 or id == "run" and on.winded and 0.75 or 0.35 -- выдохся: бег бледнеет
		end
		buttons.throw.count.Text = (on.bottles or 0) > 1 and tostring(on.bottles) or ""
	end
	if held then
		local v = Touch.vector(push, running)
		plr:Move(Vector3.new(v.X, 0, v.Y), true)
	end
end

function Touch.start(act: { [string]: () -> () })
	zone = UI.make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(0.36, 0.6), BackgroundTransparency = 1, Active = true, ZIndex = 2 }, UI.gui)
	ring, ringEdge = UI.round("Frame", R * 2, { ZIndex = 2 }, zone)
	knob = UI.round("Frame", 46, { BackgroundColor3 = Color3.fromRGB(222, 214, 196), ZIndex = 3 }, ring)
	zone.InputBegan:Connect(function(input: InputObject)
		if pressed(input) and not held and mode == "walk" then
			held = input
			local p, s = Vector2.new(input.Position.X, input.Position.Y) - zone.AbsolutePosition, zone.AbsoluteSize
			origin = Vector2.new(math.clamp(p.X, R + 4, math.max(R + 4, s.X - R)), math.clamp(p.Y, R, math.max(R, s.Y - R - 4)))
			follow(input)
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input == held then
			follow(input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input == held then
			release()
		end
	end)
	zone:GetPropertyChangedSignal("AbsoluteSize"):Connect(draw)
	for _, s in SPEC do
		local id = s[1] :: string
		local last = -1
		local b, edge = UI.round("TextButton", s[5], { Position = UDim2.new(1, s[3], 1, s[4]), Visible = false, ZIndex = 5 }, UI.gui)
		b.InputBegan:Connect(function(input: InputObject) -- по касанию, а не по отпусканию: так быстрее и не мешает второй палец
			if pressed(input) and os.clock() - last > 0.15 then -- одно касание не должно сработать дважды
				last = os.clock()
				act[id]()
			end
		end)
		buttons[id] = {
			frame = b, edge = edge,
			icon = UI.icon(s[2] :: string, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.54, 0.54), ZIndex = 6 }, b),
			count = UI.make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.86, 0.14), Size = UDim2.fromOffset(20, 18), TextSize = 15, FontFace = UI.FACES.Label, Text = "", ZIndex = 6 }, b),
		}
	end
	draw()
end

return Touch
