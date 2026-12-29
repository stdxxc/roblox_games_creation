-- lune run tests/rig.luau — движения в игре совпадают с тем, что видно в Blender (образец tests/rig.json пишет tools/blender/dump.py)
local fs, luau, serde, roblox = require("@lune/fs"), require("@lune/luau"), require("@lune/serde"), require("@lune/roblox")
local CF, V3 = roblox.CFrame, roblox.Vector3
local Rig = luau.load(luau.compile(fs.readFile("src/client/GardenerRig.luau")), { debugName = "GardenerRig", environment = { Vector3 = V3, CFrame = CF }, injectGlobals = true })()
local data = serde.decode("json", fs.readFile("tests/rig.json"))
local function blender(m) -- матрица Blender 4x4 -> CFrame в осях Blender
	return CF.new(m[4], m[8], m[12], m[1], m[2], m[3], m[5], m[6], m[7], m[9], m[10], m[11])
end
local AXES = CF.fromMatrix(V3.new(), V3.new(-1, 0, 0), V3.new(0, 0, 1), V3.new(0, 1, 0)) -- оси Blender -> тело в игре
-- как сетка могла повернуться и вырасти при загрузке, заранее неизвестно: проверяем на произвольном случае
local worst, fails = 0, 0
for _, case in { { 1, CF.new() }, { 3.57, CF.new(1, -5, 2) * CF.Angles(0.4, 2.2, -0.7) }, { 0.01, CF.new(0, -0.04, 0) * CF.Angles(0, math.pi, 0) } } do
	local size, off = case[1], case[2]
	local list, idx, rest = {}, {}, {}
	local function put(name)
		if idx[name] then
			return
		end
		local b = data.rest[name]
		if b.p then
			put(b.p)
		end
		local c = off * AXES * blender(b.m)
		rest[name] = CF.new(c.Position * size) * c.Rotation
		table.insert(list, { name = name, parent = b.p and idx[b.p], cf = b.p and rest[b.p]:Inverse() * rest[name] or rest[name] })
		idx[name] = #list
	end
	for name in data.rest do
		put(name)
	end
	local rig = assert(Rig.new(list))
	for _, pose in data.poses do
		local moving = pose.name == "walk" or pose.name == "chase"
		local yaw = 0
		if pose.name == "inspect" then
			yaw = math.rad(66)
		end
		local act = pose.name:sub(1, 1):upper() .. pose.name:sub(2)
		local out, lift = rig:step({ act = act, t = pose.t, clock = pose.t, phase = pose.t * math.pi / (pose.name == "chase" and 0.36 or 0.8), walk = moving and 1 or 0, chase = pose.name == "chase", yaw = yaw, scare = pose.name == "scare" })
		local world, far, who = {}, 0, ""
		for i, b in list do
			world[i] = (b.parent and world[b.parent] or CF.new()) * b.cf * out[i]
			local got = rig.back * (world[i].Position / size)
			local want = (AXES * blender(pose.bones[b.name])).Position
			local d = (got - want).Magnitude
			if d > far then
				far, who = d, b.name
			end
		end
		worst = math.max(worst, far, math.abs(lift - pose.lift))
		if far > 0.12 or math.abs(lift - pose.lift) > 0.05 then
			fails += 1
			print("  ОШИБКА:", size, pose.name, pose.t, who, far, "подъём", lift, pose.lift)
		end
	end
	-- переход между позами плавный: за кадр ни одна кость не поворачивается рывком
	rig:step({ act = "", t = 0, clock = 0, phase = 0, walk = 0, chase = false, yaw = 0 })
	local prev, jump = nil, 0
	for f = 1, 240 do
		local t = f / 60
		local a = t < 1 and "" or t < 1.9 and "Twirl" or t < 2.7 and "" or t < 3.3 and "Dig" or ""
		local out = rig:step({ act = a, t = t % 1, clock = t, phase = t * 3.9, walk = a == "" and 1 or 0, chase = t > 3.6, yaw = 0 }, 1 / 60)
		if prev then
			for i, c in out do
				if list[i].name ~= "Shears" then
					local _, ang = (prev[i]:Inverse() * c):ToAxisAngle()
					jump = math.max(jump, math.deg(math.abs(ang)))
				end
			end
		end
		prev = out
	end
	if jump > 26 then
		fails += 1
		print("  ОШИБКА: рывок за кадр", jump)
	end
	print("размер", size, "самый быстрый поворот за кадр", string.format("%.1f°", jump))
end
print("наибольшее расхождение с Blender", string.format("%.3f", worst), "ошибок", fails)
if fails > 0 then
	require("@lune/process").exit(1)
end
