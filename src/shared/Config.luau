-- Все настройки баланса и звука — здесь.
local Config = {
	GameTitle = "ПОСЛЕДНЯЯ КАЛИТКА",

	KeysTotal = 5,
	-- сколько ключей прячется в каждой зоне (сумма должна быть равна KeysTotal)
	KeysPerZone = { Maze = 3, House = 1, Yard = 1 },

	BaseLives = 2, -- общий запас попыток: BaseLives + число игроков
	RespawnDelay = 4.5,
	GraceTime = 25, -- секунд покоя в начале раунда
	RestartDelay = 14,

	WalkSpeed = 10,
	SprintSpeed = 18,
	CrouchSpeed = 5,
	StaminaMax = 5.5, -- секунд бега
	StaminaRegen = 0.8, -- в секунду

	Monster = {
		PatrolSpeed = 8,
		InvestigateSpeed = 11.5,
		ChaseSpeed = 12.5,
		ChasePerKey = 0.45, -- ускоряется с каждым найденным ключом
		RageSpeed = 16.2, -- после открытия калитки
		SightRange = 62,
		SightRangeCrouch = 24,
		SightCos = 0.34, -- косинус половины угла обзора (~70°)
		NoticeTime = 0.55, -- сколько нужно видеть игрока, чтобы броситься
		CloseSense = 4, -- вплотную замечает и спиной
		HearSprint = 36,
		HearWalk = 17,
		CatchDistance = 2.8,
		LoseTime = 2, -- сколько без прямой видимости держится погоня
		SearchTime = 13,
		HideSeenTime = 1.3, -- если спрятаться на глазах, найдёт
		NearBias = 0.6, -- доля патрульных точек рядом с игроками
	},

	Brightness = 0, -- общая яркость картинки: 0.5 светлее, -0.5 темнее

	ShadowLights = 12, -- сколько ближайших ламп отбрасывают тени; уменьшите, если игра тормозит

	LightningFlashes = true, -- поставьте false, если вспышки мешают
	WindowHands = true, -- руки за окнами дома во время молний
	RainAmount = 0.05, -- 0..1, уменьшите для слабых устройств

	-- ID загруженного файла assets/sounds/SoundPack.ogg, например "rbxassetid://123456789".
	-- Пока пусто, играют простые звуки самого движка (Fallback).
	-- Pack — громкость записи из набора, Volume и Speed — громкость и высота запасного звука.
	SoundPack = "rbxassetid://79534322188614",
	Sounds = {
		Rain = { Pack = 0.75, Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.55, Speed = 1.9, Loop = true },
		RoofRain = { Pack = 0.6, Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.45, Speed = 1.1, Loop = true },
		Wind = { Pack = 0.45, Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.3, Speed = 0.55, Loop = true },
		Drone = { Pack = 0.4, Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.16, Speed = 0.22, Loop = true },
		Chase = { Pack = 0.45, Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.5, Speed = 0.45, Loop = true },
		Thunder = { Pack = 1.5, Fallback = "rbxasset://sounds/impact_explosion_03.mp3", Volume = 1.5, Speed = 0.55 },
		ThunderFar = { Pack = 0.9, Fallback = "rbxasset://sounds/impact_explosion_03.mp3", Volume = 0.7, Speed = 0.28 },
		Creak = { Pack = 0.6, Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.5, Speed = 0.4 },
		Door = { Pack = 0.7, Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.6, Speed = 0.55 },
		Groan = { Pack = 0.6, Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.5, Speed = 0.2 },
		Knock = { Pack = 0.6, Fallback = "rbxasset://sounds/action_jump_land.mp3", Volume = 0.5, Speed = 0.8 },
		Drip = { Pack = 0.4, Fallback = "rbxasset://sounds/volume_slider.ogg", Volume = 0.25, Speed = 1.3 },
		Owl = { Pack = 0.35, Fallback = "", Volume = 0.35, Speed = 1 },
		Gust = { Pack = 0.5, Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.4, Speed = 0.8 },
		Step = { Pack = 1.7, Fallback = "rbxasset://sounds/action_jump_land.mp3", Volume = 2.2, Speed = 0.42 },
		WoodSneak = { Pack = 0.07, Fallback = "rbxasset://sounds/action_jump_land.mp3", Volume = 0.05, Speed = 1.5 },
		WoodWalk = { Pack = 0.2, Fallback = "rbxasset://sounds/action_jump_land.mp3", Volume = 0.14, Speed = 1.2 },
		WoodRun = { Pack = 0.42, Fallback = "rbxasset://sounds/action_jump_land.mp3", Volume = 0.34, Speed = 0.95 },
		GrassSneak = { Pack = 0.07, Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.04, Speed = 1.9 },
		GrassWalk = { Pack = 0.2, Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.12, Speed = 1.6 },
		GrassRun = { Pack = 0.42, Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.3, Speed = 1.25 },
		Breath = { Pack = 0.6, Fallback = "rbxasset://sounds/action_swim.mp3", Volume = 0.35, Speed = 0.35, Loop = true },
		Heart = { Pack = 0.6, Fallback = "rbxasset://sounds/action_jump_land.mp3", Volume = 0.5, Speed = 0.45 },
		Scream = { Pack = 1.6, Fallback = "rbxasset://sounds/ouch.ogg", Volume = 1.6, Speed = 0.4 },
		Alert = { Pack = 0.9, Fallback = "rbxasset://sounds/ouch.ogg", Volume = 0.8, Speed = 0.25 },
		Key = { Pack = 0.6, Fallback = "rbxasset://sounds/volume_slider.ogg", Volume = 0.5, Speed = 0.8 },
		Unlock = { Pack = 0.8, Fallback = "rbxasset://sounds/action_jump.mp3", Volume = 0.7, Speed = 0.6 },
		Rustle = { Pack = 0.4, Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.4, Speed = 0.8 },
	},

	Notes = {
		{
			Title = "Записка у входа",
			Text = "Если вы это читаете — ворота за вами уже закрыты.\n\nВыход один: старая калитка за лабиринтом. На ней пять замков. Он сам их повесил и сам разнёс ключи: три оставил в живой изгороди, один в доме, один — там, где копает землю или хоронит.",
		},
		{
			Title = "Дневник хозяйки",
			Text = "Садовник не ушёл, когда мы его рассчитали. По ночам я слышу ножницы.\n\nОн плохо видит, но прекрасно слышит. Бег он слышит через весь сад. Если идти пригнувшись, он может пройти совсем рядом.",
		},
		{
			Title = "Вырванная страница",
			Text = "Шкаф спас меня дважды. На третий раз я забежала в него у него на глазах.\n\nСначала сверни за угол. Потом прячься.",
		},
		{
			Title = "Надпись на полу чердака",
			Text = "СВЕЧИ ГАСНУТ, КОГДА ОН РЯДОМ\nСВЕЧИ ГАСНУТ, КОГДА ОН РЯДОМ\nСВЕЧИ ГАСНУТ",
		},
		{
			Title = "Садовый журнал",
			Text = "14 октября. Подрезал северный ряд.\n15 октября. Подрезал южный ряд.\n16 октября. Хозяева кричали. Подрезал.\n17 октября. Тихо. Пугало опять смотрит не туда, куда я его ставил.",
		},
	},
}

return Config
