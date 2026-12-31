-- SoundKit: громкость каждого звука отдельно. Крутится панелью SoundKit в Studio (sound-kit/), слышно сразу, даже во время теста.
--
-- Настройки — атрибуты ReplicatedStorage.SoundSettings, множители поверх чисел из Config.Sounds: 1 — как задумано, 0 — тишина, 2 — вдвое сильнее.
--   Thunder = 0.5         громкость одного звука
--   Thunder_Pitch = 1.2   его высота (слышна со следующего раза)
--   All_Weather = 0.8     весь раздел
--   All = 1               всё сразу
-- Нет атрибута — значит 1. Какие звуки бывают, написано в SoundList.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local List = require(script.Parent:WaitForChild("SoundList")) :: any

local Kit = { FOLDER = "SoundSettings", MAX = 3, LOW = 0.5, HIGH = 2, list = List }
local home: { [string]: string } = {} -- звук -> раздел
for _, part in List do
	for _, s in part.Sounds do
		home[s.Key] = part.Key
	end
end

function Kit.folder(): Instance?
	return ReplicatedStorage:FindFirstChild(Kit.FOLDER)
end
local function read(name: string, lo: number, hi: number): number
	local f = Kit.folder()
	local v = f and f:GetAttribute(name)
	return type(v) == "number" and v == v and math.clamp(v, lo, hi) or 1
end
-- сам ползунок, без раздела и общей громкости
function Kit.own(name: string): number
	return read(name, 0, Kit.MAX)
end
function Kit.pitch(key: string): number
	return read(key .. "_Pitch", Kit.LOW, Kit.HIGH)
end
function Kit.volume(key: string): number
	local part = home[key]
	return Kit.own("All") * (part and Kit.own("All_" .. part) or 1) * Kit.own(key)
end

---------------------------------------------------------------- в игре
-- У каждого звука своя SoundGroup: её громкость умножается на громкость самого звука, поэтому коду, который плавно
-- меняет дождь или музыку, о настройках знать не нужно.
local groups: { [string]: SoundGroup } = {}
local watching = false
local function refresh()
	for key, g in groups do
		g.Volume = Kit.volume(key)
	end
end
local function watch()
	watching = true
	local function hook(f: Instance)
		f.AttributeChanged:Connect(refresh)
		refresh()
	end
	local f = Kit.folder()
	if f then
		hook(f)
	end
	ReplicatedStorage.ChildAdded:Connect(function(c)
		if c.Name == Kit.FOLDER then
			hook(c)
		end
	end)
end
function Kit.group(key: string): SoundGroup
	if not watching then
		watch()
	end
	local g = groups[key]
	if not g then
		g = Instance.new("SoundGroup")
		g.Name = key
		g.Volume = Kit.volume(key)
		g.Parent = SoundService
		groups[key] = g
	end
	return g
end

return Kit
