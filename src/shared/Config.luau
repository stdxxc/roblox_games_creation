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
		ChaseSpeed = 14.5,
		ChasePerKey = 0.45, -- ускоряется с каждым найденным ключом
		RageSpeed = 17.2, -- после открытия калитки
		SightRange = 62,
		SightRangeCrouch = 30,
		SightCos = 0.34, -- косинус половины угла обзора (~70°)
		NoticeTime = 0.45, -- сколько нужно видеть игрока, чтобы броситься
		CloseSense = 7, -- вплотную замечает и спиной
		HearSprint = 46,
		HearWalk = 15,
		CatchDistance = 3.8,
		LoseTime = 2.2, -- сколько без прямой видимости держится погоня
		SearchTime = 13,
		HideSeenTime = 1.3, -- если спрятаться на глазах, найдёт
		NearBias = 0.6, -- доля патрульных точек рядом с игроками
	},

	LightningFlashes = true, -- поставьте false, если вспышки мешают
	RainAmount = 1, -- 0..1, уменьшите для слабых устройств

	-- Id — ваш звук ("rbxassetid://..."). Пока пусто, играет запасной звук из самого движка.
	-- Готовые файлы лежат в assets/sounds, как их загрузить — в README.
	Sounds = {
		Rain = { Id = "", Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.35, Speed = 0.8, Loop = true },
		Drone = { Id = "", Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.18, Speed = 0.22, Loop = true },
		Chase = { Id = "", Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.5, Speed = 0.45, Loop = true },
		Thunder = { Id = "", Fallback = "rbxasset://sounds/collide.wav", Volume = 0.8, Speed = 0.25 },
		Creak = { Id = "", Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.5, Speed = 0.4 },
		Door = { Id = "", Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.6, Speed = 0.55 },
		Step = { Id = "", Fallback = "rbxasset://sounds/action_jump_land.mp3", Volume = 0.7, Speed = 0.6 },
		Breath = { Id = "", Fallback = "rbxasset://sounds/action_swim.mp3", Volume = 0.35, Speed = 0.35, Loop = true },
		Heart = { Id = "", Fallback = "rbxasset://sounds/action_jump_land.mp3", Volume = 0.6, Speed = 0.45 },
		Scream = { Id = "", Fallback = "rbxasset://sounds/uuhhh.mp3", Volume = 1.6, Speed = 0.45 },
		Alert = { Id = "", Fallback = "rbxasset://sounds/uuhhh.mp3", Volume = 0.8, Speed = 0.3 },
		Key = { Id = "", Fallback = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.5, Speed = 0.8 },
		Unlock = { Id = "", Fallback = "rbxasset://sounds/action_jump.mp3", Volume = 0.7, Speed = 0.6 },
		Rustle = { Id = "", Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.4, Speed = 0.8 },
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
