-- lune run tests/hides.luau игра.rbxlx — в готовом файле игры у каждого укрытия находятся детали, которые двигает сцена
local fs, luau, roblox = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V3 = roblox.Vector3
local Den = luau.load(luau.compile(fs.readFile("src/client/Den.luau")), { environment = { Vector3 = V3, CFrame = roblox.CFrame, Color3 = roblox.Color3 }, injectGlobals = true })()
local game = roblox.deserializePlace(fs.readFile(require("@lune/process").args[1]))
local map = game:GetService("Workspace"):FindFirstChild("Map")
local parts, spots = {}, {}
for _, d in map:GetDescendants() do
	if d:IsA("BasePart") then table.insert(parts, d) end
	if d.Name == "HideSpot" then table.insert(spots, d) end
end
local want, sum, bad = { Closet = { left = 8, right = 8, body = 2 }, Barrel = { body = 4 }, Tomb = { lid = 1, body = 1 }, Bed = {}, Bush = { body = 1 } }, {}, 0
for _, m in spots do
	local kind, hide = m:GetAttribute("Kind"), m:FindFirstChild("Inside").CFrame * roblox.CFrame.new(0, -3, 0)
	local inv, n, edge = hide:Inverse(), {}, false
	for _, d in parts do
		if (d.CFrame.Position - hide.Position).Magnitude < 9 then
			local p = inv * d.CFrame.Position
			local g = d.Transparency < 0.95 and Den.group(kind, p, d.Size)
			if g then n[g] = (n[g] or 0) + 1 end
			if math.abs(p.X) < 0.4 and math.abs(p.Z) < 0.4 and (kind == "Bed" and p.Y > 1.7 and p.Y < 2.3 and d.Size.X > 8 or kind == "Barrel" and d.Size.X > 5 and d.Size.Y < 4.3) then edge = true end
		end
	end
	local ok = want[kind] ~= nil and (edge or kind ~= "Bed" and kind ~= "Barrel")
	for g, c in want[kind] or {} do ok = ok and (g == "lid" and (n[g] or 0) >= c or n[g] == c) end
	if not ok then
		bad += 1
		print("  ОШИБКА:", m:GetFullName(), kind, n.left, n.right, n.body, n.lid, edge)
	end
	sum[kind] = (sum[kind] or 0) + 1
end
for k, c in sum do print(`  {k}: {c}`) end
print(bad == 0 and #spots > 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {bad}, укрытий {#spots}`)
if bad > 0 or #spots == 0 then require("@lune/process").exit(1) end
