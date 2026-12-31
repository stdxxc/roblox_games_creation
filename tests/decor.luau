-- lune run tests/decor.luau игра.rbxlx — новый вид карты: набор узнаётся при любом повороте и масштабе,
-- все старые детали находятся в файле игры, а сцены с укрытиями видят новые дверцы и крышки.
local fs, luau, roblox, serde, process = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox"), require("@lune/serde"), require("@lune/process")
local V3, CF, rad = roblox.Vector3, roblox.CFrame, math.rad
local bad = 0
local function check(ok, what)
	if not ok then
		bad += 1
		if bad < 15 then print("  ОШИБКА:", what) end
	end
end
local function module(path, env)
	return luau.load(luau.compile(fs.readFile(path)), { environment = env or {}, injectGlobals = true })()
end
local Data = module("src/shared/DecorData.luau")
local shared = { WaitForChild = function(_, n) return n end }
local Decor = module("src/client/Decor.luau", {
	Vector3 = V3, CFrame = CF, Color3 = roblox.Color3, warn = print,
	game = { GetService = function() return { WaitForChild = function() return shared end } end },
	require = function(n) return n == "DecorData" and Data or { KitModel = 1 } end,
})
local Den = module("src/client/Den.luau", { Vector3 = V3, CFrame = CF, Color3 = roblox.Color3 })
local kit = serde.decode("json", fs.readFile("tools/blender/kit.json"))

---------------------------------------------------------------- набор: любой поворот, масштаб и оси деталей
local seed = 5
local function rnd() seed = (seed * 16807) % 2147483647 return seed / 2147483647 end
local function quarter() return CF.Angles(rad(90 * math.floor(rnd() * 4)), rad(90 * math.floor(rnd() * 4)), rad(90 * math.floor(rnd() * 4))) end
local function box(cf, s) -- размер вдоль осей cf-пространства
	local r, u, l = cf.RightVector * s.X, cf.UpVector * s.Y, cf.LookVector * s.Z
	return V3.new(math.abs(r.X) + math.abs(u.X) + math.abs(l.X), math.abs(r.Y) + math.abs(u.Y) + math.abs(l.Y), math.abs(r.Z) + math.abs(u.Z) + math.abs(l.Z))
end
local function fake(k, base)
	local parts, marks = {}, { Ruler0 = { 0, 0 }, RulerX = { 40, 0 }, RulerY = { 0, 40 } }
	local function add(x, y, w, d, h, cx, cy, cz)
		local turn = quarter()
		local cf = CF.new(V3.new(x + cx, cz, -(y + cy)) * k) * turn
		local s = box(turn:Inverse(), V3.new(w, h, d) * k)
		table.insert(parts, { CFrame = base * cf, Position = (base * cf).Position, Size = s })
	end
	for _, q in kit do add(table.unpack(q)) end
	for _, q in marks do add(q[1], q[2], 1, 2, 3, 0, 0, 1.5) end
	return parts
end
local pieces
for i = 1, 40 do
	local k = ({ 1, 0.01, 0.0254, 3.571, 100 })[i % 5 + 1]
	local got, why = Decor.measure(fake(k, CF.new(rnd() * 90 - 45, rnd() * 20, rnd() * 90) * quarter()))
	check(got, `масштаб {k}: {why}`)
	if got then
		pieces = got
		for name, q in kit do
			local s = V3.new(0.5 + rnd(), 0.5 + rnd() * 2, 0.5 + rnd())
			local at = CF.new(5, 6, 7) * CF.Angles(0, rnd() * 6, 0)
			local cf, size = Decor.fit(got[name], at, s)
			local loc = at:Inverse() * cf
			local want, mid = V3.new(q[3], q[5], q[4]) * s, V3.new(q[6], q[8], -q[7]) * s
			check((loc.Position - mid).Magnitude < 0.05 and (box(loc, size) - want).Magnitude < 0.05, `{name}: встала не туда при масштабе {k}`)
		end
	end
end

---------------------------------------------------------------- данные для игры = то, что расставил генератор
local items = Decor.items()
if fs.isFile("build/decor.json") then
	local seen, n = {}, 0
	local function key(m, p) return `{m} {math.floor(p.X * 5 + 0.5)} {math.floor(p.Z * 5 + 0.5)}` end
	for _, e in items do
		local k = key(e.mesh, e.cf.Position)
		seen[k] = seen[k] or {}
		table.insert(seen[k], e)
	end
	for _, d in serde.decode("json", fs.readFile("build/decor.json")).items do
		local cf, found = CF.new(table.unpack(d.cf)), false
		for dx = -0.05, 0.05, 0.05 do
			for dz = -0.05, 0.05, 0.05 do
				for _, e in seen[key(d.mesh, cf.Position + V3.new(dx, 0, dz))] or {} do
					found = found or (e.cf.Position - cf.Position).Magnitude < 0.02 and e.cf.LookVector:Dot(cf.LookVector) > 0.9999 and e.cf.UpVector:Dot(cf.UpVector) > 0.9999
				end
			end
		end
		check(found, `{d.mesh}: в DecorData другое место или поворот`)
		n += 1
	end
	print(`  моделей у карты: {n}, всего {#items}`)
end

---------------------------------------------------------------- карта из файла игры
local game_ = roblox.deserializePlace(fs.readFile(process.args[1] or "build/LastGate.rbxlx"))
local ws = game_:GetService("Workspace")
local map, hub = ws:FindFirstChild("Map"), ws:FindFirstChild("Hub")
local gone, total = Decor.finder()
local old, left, spots = 0, 0, {}
local keepNames = { Flame = true, Note = true, Rain = true, Barrier = true, Glass = true, Ground = true, MoonPatch = true, Spot = true, Inside = true }
for _, root in { map, hub } do
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			local p = { Position = d.CFrame.Position, Size = d.Size }
			if d.Transparency < 1 and gone(p) then
				old += 1
				check(not keepNames[d.Name], `прячется {d:GetFullName()}`)
				check(#d:GetChildren() == 0, `у спрятанной детали есть содержимое: {d:GetFullName()}`)
			elseif d.Name == "Hedge" or d.Name == "Leaves" then
				left += 1
			end
		elseif d.Name == "HideSpot" then
			table.insert(spots, d)
		end
	end
end
print(`  старых деталей спрятано {old} из {total}, забытых кустов {left}, укрытий {#spots}`)
check(old == total, "нашлись не все старые детали или лишние")
check(left == 0, "осталась старая изгородь")
local want = { Closet = { left = 2, right = 2, body = 1 }, Tomb = { lid = 1, body = 1 }, Barrel = { body = 1 }, Bed = {}, Bush = { body = 1 } }
for _, m in spots do
	local kind, hide = m:GetAttribute("Kind"), m:FindFirstChild("Inside").CFrame * CF.new(0, -3, 0)
	local inv, n, names = hide:Inverse(), {}, {}
	for _, e in items do
		if (e.cf.Position - hide.Position).Magnitude < 12 then
			local cf, size = Decor.fit(pieces[e.mesh], e.cf, e.s)
			local p = inv * cf.Position
			local g = (cf.Position - hide.Position).Magnitude < 9 and Den.group(kind, p, size)
			if g then
				n[g] = (n[g] or 0) + 1
				check(({ left = "Door Knob", right = "Door Knob", lid = "TombLid", body = "Wardrobe TombBox Barrel Bush" })[g]:find(e.mesh, 1, true), `{kind}: в группе {g} лишняя модель {e.mesh}`)
			end
			if p.Magnitude < 5 then names[e.mesh] = true end
		end
	end
	for g, c in want[kind] do check(n[g] == c, `{kind}: {g} — {n[g] or 0} деталей вместо {c}`) end
	local body = ({ Closet = "Wardrobe", Tomb = "TombBox", Barrel = "Barrel", Bed = "BedFrame", Bush = "Bush" })[kind]
	check(names[body], `{kind}: нет модели {body}`)
end
print(bad == 0 and #spots > 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {bad}`)
if bad > 0 or #spots == 0 then process.exit(1) end
