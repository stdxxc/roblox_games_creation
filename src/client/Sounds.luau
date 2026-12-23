-- Проигрывание звуков: кусок из общего SoundPack, а если он не загружен — запасной звук движка.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Pack = require(ReplicatedStorage.Shared:WaitForChild("SoundPack")) :: any

local Sounds = {}
local packReady = false

-- Проверяет, что набор доступен (прошёл модерацию, есть права). Иначе остаёмся на запасных звуках.
function Sounds.prepare()
	if Config.SoundPack == "" then
		return
	end
	local finished = false
	task.spawn(function()
		local probe = Instance.new("Sound")
		probe.SoundId = Config.SoundPack
		local ok, err = pcall(function()
			ContentProvider:PreloadAsync({ probe }, function(_, status)
				if status == Enum.AssetFetchStatus.Success then
					packReady = true
				end
			end)
		end)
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

function Sounds.make(name: string, parent: Instance?): Sound
	local def = Config.Sounds[name]
	local s = Instance.new("Sound")
	s.Name = name
	local variants = Pack[name]
	local own = packReady and variants ~= nil
	s.SoundId = own and Config.SoundPack or def.Fallback
	if own then
		local v = variants[math.random(#variants)]
		local r = NumberRange.new(v[1], v[2])
		s.PlaybackRegionsEnabled = true
		s.PlaybackRegion = r
		s.LoopRegion = r
	end
	s.Volume = own and def.Pack or def.Volume
	s.PlaybackSpeed = own and 1 or def.Speed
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

function Sounds.play(name: string, parent: Instance?, volume: number?, pitch: number?): Sound
	local s = Sounds.make(name, parent)
	s.Volume *= volume or 1
	s.PlaybackSpeed *= pitch or 1
	s:Play()
	Debris:AddItem(s, 14)
	return s
end

-- звук в точке мира
function Sounds.at(name: string, pos: Vector3, volume: number?, pitch: number?)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	Sounds.play(name, a, volume, pitch)
	Debris:AddItem(a, 14)
end

return Sounds
