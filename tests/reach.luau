-- lune run tests/reach.luau плейс.rbxlx — до каждой подсказки можно дотянуться изнутри и нельзя сквозь стену.
-- Берёт настоящий модуль Sight из самого плейса и проверяет его на настоящих деталях карты.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")
local V3 = roblox.Vector3
local game_ = roblox.deserializePlace(fs.readFile(process.args[1] or "build/LastGate.rbxlx"))
local Map = game_:GetService("Workspace"):FindFirstChild("Map")
local Shared = game_:GetService("ReplicatedStorage"):FindFirstChild("Shared")

local C = 8 -- раскладываем детали по квадратам, чтобы лучи считались быстро
local cells, stamp = {}, 0
for _, p in Map:GetDescendants() do
	if p:IsA("BasePart") and p.CanCollide then
		local cf, h = p.CFrame, p.Size / 2
		local r, u, b = cf.RightVector, cf.UpVector, cf.LookVector
		local ex = math.abs(r.X) * h.X + math.abs(u.X) * h.Y + math.abs(b.X) * h.Z
		local ez = math.abs(r.Z) * h.X + math.abs(u.Z) * h.Y + math.abs(b.Z) * h.Z
		local e = { p = p, inv = cf:Inverse(), h = h, up = {}, seen = 0 }
		local a = p
		while a and a ~= Map do e.up[a] = true a = a.Parent end
		for i = (cf.X - ex) // C, (cf.X + ex) // C do
			for j = (cf.Z - ez) // C, (cf.Z + ez) // C do
				local k = i * 1000 + j
				cells[k] = cells[k] or {}
				table.insert(cells[k], e)
			end
		end
	end
end
local params = {}
local function cast(_, from, d)
	stamp += 1
	local best
	local to = from + d
	for i = math.min(from.X, to.X) // C, math.max(from.X, to.X) // C do
		for j = math.min(from.Z, to.Z) // C, math.max(from.Z, to.Z) // C do
			for _, e in cells[i * 1000 + j] or {} do
				if e.seen ~= stamp then
					e.seen = stamp
					local skip = false
					for _, x in params.FilterDescendantsInstances or {} do skip = skip or e.up[x.real or x] end
					if not skip then
						local o, v = e.inv * from, e.inv * to
						v -= o
						local lo, hi = 0, 1
						for _, ax in { "X", "Y", "Z" } do
							if math.abs(v[ax]) < 1e-6 then
								if math.abs(o[ax]) > e.h[ax] then hi = -1 end
							else
								local a, b = (-e.h[ax] - o[ax]) / v[ax], (e.h[ax] - o[ax]) / v[ax]
								lo, hi = math.max(lo, math.min(a, b)), math.min(hi, math.max(a, b))
							end
						end
						if lo < hi and lo > 0 and (not best or lo < best) then best = lo end
					end
				end
			end
		end
	end
	return best and { Position = from + d * best } or nil
end
local none = { GetPlayers = function() return {} end }
local any_ = setmetatable({}, { __index = function(s) return s end })
local function load(name, env)
	return luau.load(luau.compile(Shared:FindFirstChild(name).Source), { debugName = name, environment = env or { Vector3 = V3 }, injectGlobals = true })()
end
local Sight = load("Sight", { game = { GetService = function() return none end }, workspace = { Raycast = cast }, Vector3 = V3, RaycastParams = { new = function() return params end }, Enum = any_, task = {} })
local nav = load("Nav").new(load("NavData"))

local function body(x, y, z) -- помещается ли тут игрок
	for _, e in cells[(x // C) * 1000 + z // C] or {} do
		for _, dy in { 2.4, 3.6, 4.8 } do
			local o = e.inv * V3.new(x, y + dy, z)
			if math.abs(o.X) < e.h.X + 0.8 and math.abs(o.Y) < e.h.Y and math.abs(o.Z) < e.h.Z + 0.8 then return false end
		end
	end
	return true
end
local fails, shut, total = 0, 0, 0
local function test(part, what, dist, lone)
	local at = lone or part.CFrame.Position
	-- в файле у деталей нет Position, только CFrame: подставляем
	local function wrap(o)
		return o and { real = o, Position = at, FindFirstChild = function(_, n)
			local c = o:FindFirstChild(n)
			return c and { Position = c.CFrame.Position }
		end }
	end
	local prompt = { Parent = {
		real = part, Position = at,
		FindFirstAncestorOfClass = function(_, c) return not lone and wrap(part:FindFirstAncestorOfClass(c)) or nil end,
		FindFirstAncestor = function(_, n) return not lone and wrap(part:FindFirstAncestor(n)) or nil end,
	} }
	local ok, closed = 0, 0
	for x = at.X - dist, at.X + dist do
		for z = at.Z - dist, at.Z + dist do
			local layer = nav:layerOf(at.Y - 0.5)
			local y = nav:heightAt(layer, x, z)
			local head = V3.new(x, y + 4.5, z)
			if (V3.new(x, y + 3, z) - at).Magnitude <= dist and body(x, y, z) then
				if Sight.reaches(prompt, head) then
					-- клиент разрешил — сервер обязан согласиться, даже если игрок чуть сдвинулся
					if not Sight.reaches(prompt, head, 1) then fails += 1 print("  ОШИБКА: сервер строже клиента", what) end
					ok += 1
				else
					closed += 1
				end
			end
		end
	end
	total += 1
	shut += closed
	if ok < 6 then
		fails += 1
		print(string.format("  ОШИБКА: не дотянуться: %s (%.1f, %.1f, %.1f), мест %d из %d", what, at.X, at.Y, at.Z, ok, ok + closed))
	end
end
print("Подсказки")
for _, m in Map.Doors:GetChildren() do if m:FindFirstChild("PromptPart") then test(m.PromptPart, "дверь", 7) end end
for _, m in Map:GetDescendants() do
	if m.Name == "HideSpot" then test(m.PromptPart, "укрытие " .. tostring(m:GetAttribute("Kind")), 7) end
	if m.Name == "Note" and m:IsA("BasePart") then test(m, "записка", 7) end
end
for _, s in Map.KeySpots:GetChildren() do test(s, "ключ", 9, s.CFrame.Position + V3.new(0, 0.55, 0)) end
test(Map.Gate.PromptPart, "калитка", 10)
local Extras = game_:GetService("Workspace"):FindFirstChild("Extras")
for _, m in Extras:GetChildren() do
	if m:FindFirstChild("PromptPart") then test(m.PromptPart, m.Name, 7.5) end
end
for i, m in Extras.Burrows:GetChildren() do test(m.PromptPart, "нора " .. i, 7) end
for _, n in Extras.Notes:GetChildren() do test(n, "записка " .. n:GetAttribute("NoteId"), 7) end
for _, f in { "ScrapSpots", "ItemSpots" } do
	for i, s in Extras[f]:GetChildren() do test(s, f .. " " .. i, 7, s.CFrame.Position + V3.new(0, 0.5, 0)) end
end
print(`  проверено {total}, мест, откуда раньше доставал сквозь стену: {shut}`)
print(fails == 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {fails}`)
if fails > 0 then process.exit(1) end
