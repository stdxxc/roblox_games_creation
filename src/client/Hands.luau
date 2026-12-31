-- Руки за окном: во время молнии стекло вспыхивает синим, и на нём видны чьи-то ладони.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Sounds = require(script.Parent.Sounds)

local Hands = {}
local SHOW, FADE, COOLDOWN = 4.2, 0.5, 40
local GLOW, DARK = Color3.fromRGB(58, 106, 200), Color3.fromRGB(8, 12, 22)
local busyUntil = 0

local function find(): BasePart?
	local ch = Players.LocalPlayer.Character
	local cam = workspace.CurrentCamera.CFrame
	local best: BasePart?, bestDot = nil, 0.72
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ch :: any }
	for _, g in CollectionService:GetTagged("HauntWindow") do
		if g:IsDescendantOf(workspace) then
			local d = (g :: BasePart).Position - cam.Position
			-- смотрим изнутри: игрок по ту сторону стекла, где комната
			local inside = g.CFrame:PointToObjectSpace(cam.Position).Z * g:GetAttribute("Out") < -3
			local dot = d.Unit:Dot(cam.LookVector)
			if inside and d.Magnitude < 42 and math.abs(d.Y) < 7 and dot > bestDot and not workspace:Raycast(cam.Position, d * 0.94, params) then
				best, bestDot = g, dot
			end
		end
	end
	return best
end

local function show(glass: BasePart)
	local out: number = glass:GetAttribute("Out")
	local w, h = glass.Size.X, glass.Size.Y
	local props = ReplicatedStorage:WaitForChild("Props") :: any
	local model = Instance.new("Model")
	model.Name = "WindowHands"
	local back = Instance.new("Part")
	back.Size = Vector3.new(w, h, 0.05)
	back.CFrame = glass.CFrame * CFrame.new(0, 0, out * 0.62)
	back.Anchored, back.CanCollide, back.CanQuery, back.CanTouch, back.CastShadow = true, false, false, false, false
	back.Material = Enum.Material.Neon
	back.Color = DARK -- гаснет цветом: полупрозрачное за стеклом Roblox не рисует
	back.Parent = model
	local items = {}
	local function add(name: string, x: number, y: number, scale: number, roll: number, delay: number, slap: number?)
		local m = props[name]:Clone()
		m:ScaleTo(scale)
		m.Parent = model
		table.insert(items, { m = m, x = x, y = y, roll = roll, delay = delay, seed = math.random() * 99, slap = slap })
	end
	add("Shade", -w * 0.24, -h * 0.36, 0.95, 0, 0)
	add("Shade", w * 0.26, -h * 0.42, 1.05, 0, 0.15)
	local n = math.random(4, 5)
	for i = 1, n do
		local x = ((i - 0.5) / n - 0.5) * (w - 0.9)
		add("Hand", x, h * (math.random() * 0.42 - 0.12), 0.9 + math.random() * 0.25, (math.random() - 0.5) * 0.8, math.random() * 0.7, 0.65 + math.random() * 0.35)
	end
	local moon = glass:FindFirstChild("Moon", true) :: SurfaceLight?
	local base = moon and moon.Brightness or 0
	model.Parent = workspace
	local t0, conn = os.clock(), nil
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		local fade = math.clamp((t - SHOW) / FADE, 0, 1)
		local flick = 0.85 + 0.3 * math.noise(t * 9, 3.3)
		back.Color = DARK:Lerp(GLOW, math.clamp(math.clamp(t / 0.12, 0, 1) * (1 - fade) * flick, 0, 1))
		if moon then
			moon.Brightness = base * (1 + 2 * (1 - fade) * flick)
		end
		for _, it in items do
			if it.slap and t > it.delay + 0.15 then -- каждая ладонь ударяет сама, когда долетела до стекла
				Sounds.at("Glass", glass.CFrame * Vector3.new(it.x, it.y, 0), it.slap, 0.92 + math.random() * 0.16)
				it.slap = nil
			end
			local k = 1 - (1 - math.clamp((t - it.delay) / 0.45, 0, 1)) ^ 3
			local shake = math.noise(t * 5, it.seed) * 0.07
			local y = it.y - (1 - k) * h * 0.7 - math.max(0, t - 1.6) * 0.12 -- прижались и медленно сползают
			it.m:PivotTo(glass.CFrame * CFrame.new(it.x + shake, y + shake, out * 0.3) * CFrame.Angles(0, 0, it.roll + shake))
		end
		if fade >= 1 then
			(conn :: any):Disconnect()
			if moon then
				moon.Brightness = base
			end
			model:Destroy()
		end
	end)
end

-- вызывается при каждой вспышке
function Hands.onStrike()
	if not Config.WindowHands or os.clock() < busyUntil then
		return
	end
	local glass = find()
	if glass then
		busyUntil = os.clock() + COOLDOWN
		show(glass)
	end
end

return Hands
