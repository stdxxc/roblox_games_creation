-- Проигрывание звуков: кусок из общего SoundPack, а если он не загружен — запасной звук движка.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Pack = require(ReplicatedStorage.Shared:WaitForChild("SoundPack")) :: any
local MusicPack = require(ReplicatedStorage.Shared:WaitForChild("MusicPack")) :: any
local Kit = require(ReplicatedStorage.Shared:WaitForChild("SoundKit")) :: any

local Sounds = {}
local packReady, musicReady, musicPending = false, false, Config.MusicPack ~= ""

local function probe(id: string): (boolean, any)
	local s = Instance.new("Sound")
	s.SoundId = id
	local ready = false
	local ok, err = pcall(function()
		ContentProvider:PreloadAsync({ s }, function(_, status)
			ready = ready or status == Enum.AssetFetchStatus.Success
		end)
	end)
	return ready, not ok and err or nil
end
-- Музыка — самый тяжёлый файл (5 МБ), поэтому качается первой, ещё пока приходит карта: иначе сторожка встречает тишиной
if musicPending then
	task.spawn(function()
		for try = 1, 4 do
			local ready, err = probe(Config.MusicPack)
			musicReady = ready
			musicPending = false
			if ready then
				return
			end
			warn("MusicPack недоступен, попытка " .. try, err or "")
			task.wait(6 * try)
		end
	end)
end
-- ещё качается (после первого отказа ждать уже нечего)
function Sounds.musicPending(): boolean
	return musicPending
end

-- Проверяет, что набор доступен (прошёл модерацию, есть права). Иначе остаёмся на запасных звуках.
function Sounds.prepare()
	if Config.SoundPack == "" then
		return
	end
	local finished = false
	task.spawn(function()
		local ok, err = probe(Config.SoundPack)
		packReady = ok
		if not ok or not packReady then
			warn("SoundPack недоступен, играют запасные звуки", err or "")
		end
		finished = true
	end)
	local start = os.clock()
	while not finished and os.clock() - start < 8 do
		task.wait(0.1)
	end
end

-- есть ли такая запись в музыкальном наборе и пришёл ли он
function Sounds.has(name: string): boolean
	return musicReady and MusicPack[name] ~= nil
end

-- key — чьим ползунком в SoundKit настраивается, если одна запись звучит в разных местах
function Sounds.make(name: string, parent: Instance?, key: string?): Sound
	local def = Config.Sounds[name]
	local s = Instance.new("Sound")
	s.Name = name
	local music = Sounds.has(name)
	local variants = music and MusicPack[name] or Pack[name]
	local own = music or packReady and variants ~= nil
	s.SoundId = music and Config.MusicPack or own and Config.SoundPack or def.Fallback or ""
	if own then
		local v = variants[math.random(#variants)]
		local r = NumberRange.new(v[1], v[2])
		s.PlaybackRegionsEnabled = true
		s.PlaybackRegion = r
		s.LoopRegion = r
	end
	s.Volume = own and def.Pack or def.Volume or 0
	s.PlaybackSpeed = (own and 1 or def.Speed or 1) * Kit.pitch(key or name)
	s.SoundGroup = Kit.group(key or name)
	s.Looped = def.Loop == true
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 8
	s.RollOffMaxDistance = 90
	if name == "Step" then -- тяжёлые шаги Садовника слышно издалека и поверх своих
		s.RollOffMinDistance, s.RollOffMaxDistance = 14, 85
	end
	s.Parent = parent or SoundService
	return s
end

function Sounds.play(name: string, parent: Instance?, volume: number?, pitch: number?, key: string?): Sound
	local s = Sounds.make(name, parent, key)
	s.Volume *= volume or 1
	s.PlaybackSpeed *= pitch or 1
	s:Play()
	Debris:AddItem(s, name == "BoxTune" and 36 or 14)
	return s
end

-- звук в точке мира
function Sounds.at(name: string, pos: Vector3, volume: number?, pitch: number?, key: string?)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	Sounds.play(name, a, volume, pitch, key)
	Debris:AddItem(a, 14)
end

return Sounds
