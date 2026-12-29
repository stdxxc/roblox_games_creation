-- lune run tests/compile.luau плейс.rbxlx — собирается ли каждый скрипт внутри плейса
local fs, luau, roblox = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local n, bad = 0, 0
for _, s in roblox.deserializePlace(fs.readFile(require("@lune/process").args[1])):GetDescendants() do
	if s:IsA("LuaSourceContainer") then
		n += 1
		local ok, e = pcall(luau.compile, s.Source)
		if not ok then bad += 1 print("не собирается", s:GetFullName(), e) end
	end
end
print("скриптов", n, "с ошибкой", bad)
