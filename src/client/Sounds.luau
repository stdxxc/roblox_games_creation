-- Проигрывание звуков из Config.Sounds: свой Id, а если он пуст — запасной звук движка.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any

local Sounds = {}

function Sounds.make(name: string, parent: Instance?): Sound
	local def = Config.Sounds[name]
	local s = Instance.new("Sound")
	s.Name = name
	local own = def.Id ~= ""
	s.SoundId = own and def.Id or def.Fallback
	s.Volume = def.Volume
	s.PlaybackSpeed = own and 1 or def.Speed
	s.Looped = def.Loop == true
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 8
	s.RollOffMaxDistance = 90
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
