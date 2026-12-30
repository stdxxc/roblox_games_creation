-- Музыка: сама выбирает тему по тому, что происходит. Темы лежат в assets/sounds/MusicPack.ogg (tools/make_music.py).
-- Ночью темы звучат с паузами: тишина пугает не меньше.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Sounds = require(script.Parent.Sounds)

local Music = {}
-- за сколько секунд тема входит и уходит, и сколько держится после того, как повод пропал
local FADE = {
	Lodge = { 3, 2 },
	NightA = { 4, 3 },
	NightB = { 4, 3 },
	Hunt = { 2, 3, 5 },
	Pursuit = { 0.35, 3, 4 },
	Escape = { 1.5, 2.5 },
}
local NIGHT = { "NightA", "NightB" }
local playing: { [string]: { sound: Sound, volume: number, k: number } } = {}
local mood, held = "", 0
local turn, quiet = math.random(2), Config.Music.FirstPause
local sting: Sound?

-- короткая тема поверх всего: остальное на это время умолкает
function Music.sting(name: string)
	if not Sounds.has(name) then
		return
	end
	if sting then
		sting:Destroy()
	end
	local s = Sounds.make(name)
	s.Volume *= Config.Music.Volume
	s.Ended:Once(function()
		s:Destroy()
	end)
	s.Destroying:Once(function()
		if sting == s then
			sting = nil
		end
	end)
	sting = s
	s:Play()
end

-- want — что должно звучать; срочное меняется сразу, а спокойное ждёт, пока уйдёт напряжение
function Music.step(dt: number, want: string)
	held -= dt
	if want == mood then
		held = FADE[mood] and FADE[mood][3] or 0
	elseif want == "" or want == "Pursuit" or want == "Lodge" or held <= 0 then
		if want == "Night" then
			quiet = mood == "" and Config.Music.FirstPause or math.random(Config.Music.Pause[1], Config.Music.Pause[2])
		end
		mood = want
		held = FADE[mood] and FADE[mood][3] or 0
	end
	local now = mood
	if mood == "Night" then
		now = NIGHT[turn]
		local p = playing[now]
		if p and not p.sound.IsPlaying then -- доиграла: пауза, потом другая
			p.sound:Destroy()
			playing[now] = nil
			turn = 3 - turn
			quiet = math.random(Config.Music.Pause[1], Config.Music.Pause[2])
		end
		now = NIGHT[turn]
		if not playing[now] then
			quiet -= dt
			if quiet > 0 then
				now = ""
			end
		end
	end
	if sting then
		now = ""
	end
	if now ~= "" and not playing[now] and Sounds.has(now) then
		local s = Sounds.make(now)
		playing[now] = { sound = s, volume = s.Volume * Config.Music.Volume, k = 0 }
		s.Volume = 0
		s:Play()
	end
	for name, p in playing do
		local on = name == now
		p.k = math.clamp(p.k + dt / (on and FADE[name][1] or -FADE[name][2]), 0, 1)
		p.sound.Volume = p.volume * p.k
		if not on and p.k == 0 then
			p.sound:Destroy()
			playing[name] = nil
		end
	end
end

function Music.start(want: () -> string)
	RunService.Heartbeat:Connect(function(dt)
		Music.step(math.min(dt, 0.1), want())
	end)
end

return Music
