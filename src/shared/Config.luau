-- Все настройки баланса и звука — здесь. Тексты ночей и записок — на двух языках, остальные — в src/Lang.luau.
local Config = {
	-- сколько ключей прячется в каждой зоне в соло
	KeysPerZone = { Maze = 2, House = 2, Yard = 1 },
	AngerSteps = 5, -- столько прибавок ChasePerKey он получит, когда найдены все ключи

	Party = {
		Max = 6, -- сколько игроков помещается в отряд
		KeysPerZone = { Maze = 3, House = 3, Yard = 2 }, -- отряд из двух
		ExtraKeys = 1, -- ещё столько в каждую зону за каждую следующую пару игроков
		RespawnsPerFriend = 1, -- прибавка к общему запасу возрождений за каждого напарника
	},

	Lobby = { -- круги в сторожке
		Wait = 45, -- столько секунд ждут остальных, когда в круге на двоих или в пати уже двое; главный может начать раньше
		Last = 12, -- столько остаётся на сборы, если кто-то вошёл под конец
		CustomMin = 2, -- своя пати: от скольки мест (до Party.Max)
	},

	DefaultNight = 3,
	-- Ночи: Respawns — запас возрождений, Grace — секунд покоя в начале.
	-- Monster — чем он отличается от раздела Monster ниже; ночь 3 играет ровно по нему.
	Nights = {
		[0] = {
			Name = { en = "Day Off", ru = "Выходной" },
			Text = {
				en = "He tends his patch and never looks up. Explore the house, garden and maze in peace.",
				ru = "Он возится в огороде и не поднимает головы. Можно спокойно осмотреть дом, сад и лабиринт.",
			},
			Speed = 0, Mind = 0, Senses = 0,
			Respawns = 5, Grace = 3,
			Monster = { Peaceful = true, PatrolSpeed = 5 },
		},
		[1] = {
			Name = { en = "Half Asleep", ru = "Дремота" },
			Text = {
				en = "He drifts through the garden, nearly asleep. Slow to notice you, quick to give up.",
				ru = "Бредёт по саду, почти засыпая. Замечает не сразу и быстро бросает искать.",
			},
			Speed = 1, Mind = 1, Senses = 1,
			Respawns = 4, Grace = 40,
			Monster = {
				PatrolSpeed = 6, InvestigateSpeed = 8.5, ChaseSpeed = 10.5, ChasePerKey = 0.2, RageSpeed = 13.5,
				SightRange = 40, SightRangeCrouch = 14, NoticeTime = 1.2, CloseSense = 2, HearSprint = 24, HearWalk = 8,
				LoseTime = 1.2, SearchTime = 7, HideSeenTime = 0.7, NearBias = 0.2,
				Routine = 0.9, ActPace = 1.25, Inspect = 0.6, Loom = 0.2,
			},
		},
		[2] = {
			Name = { en = "The Rounds", ru = "Обход" },
			Text = {
				en = "He walks his grounds. He will hear you run, but you can still shake him off.",
				ru = "Обходит свои владения. Бег услышит, но от него ещё можно оторваться.",
			},
			Speed = 2, Mind = 1, Senses = 2,
			Respawns = 3, Grace = 30,
			Monster = {
				PatrolSpeed = 7, InvestigateSpeed = 10, ChaseSpeed = 11.5, ChasePerKey = 0.35, RageSpeed = 15,
				SightRange = 52, SightRangeCrouch = 19, NoticeTime = 0.8, CloseSense = 3, HearSprint = 30, HearWalk = 12,
				LoseTime = 1.6, SearchTime = 10, HideSeenTime = 1, NearBias = 0.3,
				Routine = 0.85, ActPace = 1.1, Inspect = 0.7, Loom = 0.3,
			},
		},
		[3] = {
			Name = { en = "Night Shift", ru = "Ночная смена" },
			Text = {
				en = "He is at work. He sees, he hears, and every key makes him faster.",
				ru = "Он на работе. Видит, слышит и с каждым ключом становится быстрее.",
			},
			Speed = 3, Mind = 2, Senses = 3,
			Respawns = 2, Grace = 25,
		},
		[4] = {
			Name = { en = "The Hunt", ru = "Облава" },
			Text = {
				en = "He remembers where you ran and cuts you off. Sometimes he checks hiding places.",
				ru = "Помнит, куда вы бежали, и срезает путь. Иногда заглядывает в укрытия.",
			},
			Speed = 4, Mind = 4, Senses = 4,
			Respawns = 1, Grace = 15,
			Monster = {
				PatrolSpeed = 9, InvestigateSpeed = 13, ChaseSpeed = 13.8, ChasePerKey = 0.5, RageSpeed = 16.8,
				SightRange = 72, SightRangeCrouch = 30, NoticeTime = 0.4, CloseSense = 6, HearSprint = 44, HearWalk = 21,
				LoseTime = 3, SearchTime = 17, HideSeenTime = 2, NearBias = 0.45,
				Routine = 0.55, ActPace = 0.8, Inspect = 0.9,
				Lead = 0.35, Track = true, HideCheck = 0.35, KeyBias = 0.2,
			},
		},
		[5] = {
			Name = { en = "The Harvest", ru = "Жатва" },
			Text = {
				en = "Fast, alert and patient. He checks hiding places and guards the keys. No respawns.",
				ru = "Быстрый, внимательный и терпеливый. Проверяет укрытия, сторожит ключи. Возрождений нет.",
			},
			Speed = 5, Mind = 5, Senses = 5,
			Respawns = 0, Grace = 8,
			Monster = {
				PatrolSpeed = 10.5, InvestigateSpeed = 14.5, ChaseSpeed = 14.8, ChasePerKey = 0.5, RageSpeed = 17.4,
				SightRange = 85, SightRangeCrouch = 36, SightCos = 0.2, NoticeTime = 0.25, CloseSense = 8, HearSprint = 54, HearWalk = 26,
				LoseTime = 4, SearchTime = 22, HideSeenTime = 3, NearBias = 0.6,
				Routine = 0.4, ActPace = 0.6, Inspect = 0.9, Loom = 0.3,
				Lead = 0.55, Track = true, HideCheck = 0.7, KeyBias = 0.35,
			},
		},
	},

	RespawnDelay = 4.5,
	ReturnDelay = 9, -- через сколько секунд после финала все возвращаются в сторожку
	LastChance = 45, -- сколько ждать остальных, когда первый уже сбежал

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
		TurnCalm = 4, TurnChase = 12, -- как быстро поворачивается, радиан в секунду: спокойно и в погоне
		SqueezePace = 0.45, -- доля скорости, когда протискивается в щель
		ReachDistance = 7.5, ReachTime = 0.6, -- если к игроку не подойти, дотягивается: откуда и сколько тянется
		LoseTime = 2, -- сколько без прямой видимости держится погоня
		SearchTime = 13,
		HideSeenTime = 1.3, -- если спрятаться на глазах, найдёт
		NearBias = 0.4, -- как часто он выбирает дела и точки рядом с игроками, а не по своему усмотрению
		-- жизнь без погони
		Routine = 0.75, -- доля времени, когда он занят делами: теплица, грядки, изгородь, склеп, дом
		ActPace = 1, -- длительность занятий: больше — дольше стоит на месте
		Inspect = 0.85, -- шанс, что, потеряв вас, он дойдёт до места и осмотрит комнату
		Loom = 0.4, -- шанс, что после осмотра он подойдёт к укрытию и постоит, но не откроет
		-- ум: включается в трудные ночи
		Lead = 0, -- на сколько секунд вперёд угадывает, куда вы бежите
		Track = false, -- потеряв вас, идёт по следу, а не ищет наугад
		HideCheck = 0, -- шанс, что при поиске он заглянет в ближайшее укрытие
		HideCheckTime = 1.6, -- столько стоит у укрытия, прежде чем открыть: можно выскочить
		KeyBias = 0, -- доля патрульных точек рядом с оставшимися ключами
	},

	Brightness = -0.8, -- общая яркость картинки: 0.5 светлее, -0.5 темнее

	LightningFlashes = true, -- поставьте false, если вспышки мешают
	WindowHands = true, -- руки за окнами дома во время молний
	RainAmount = 0.05, -- 0..1, уменьшите для слабых устройств

	-- ID загруженного файла assets/sounds/SoundPack.ogg, например "rbxassetid://123456789".
	-- Пока пусто, играют простые звуки самого движка (Fallback).
	-- Pack — громкость записи из набора, Volume и Speed — громкость и высота запасного звука.
	SoundPack = "rbxassetid://79534322188614",
	-- Модель Садовника со скелетом (tools/blender), загруженная в Roblox. 0 — прежняя фигура из деталей.
	GardenerModel = 80706190365837,
	KitModel = 102915643834139, -- набор моделей для карты (tools/blender/kit.py); 0 — карта из старых деталей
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
			Look = "Hand", -- почерк: Hand, Diary, Scrap, Carved, Log (описаны в UI.luau)
			Title = { en = "Note by the Door", ru = "Записка у входа" },
			Text = {
				en = "If you are reading this, the gates have already shut behind you.\n\nThere is one way out: the old gate behind the maze. He hung the locks on it himself and hid the keys himself. Some are in the hedges, some in the house. The rest are wherever he digs, buries or prays.",
				ru = "Если вы это читаете — ворота за вами уже закрыты.\n\nВыход один: старая калитка за лабиринтом. Он сам навесил на неё замки и сам разнёс ключи: часть — в живой изгороди, часть — в доме, остальные там, где копает землю, хоронит и молится.",
			},
		},
		{
			Look = "Diary",
			Title = { en = "The Lady's Diary", ru = "Дневник хозяйки" },
			Text = {
				en = "The gardener did not leave when we dismissed him. At night I hear the shears.\n\nHis eyes are poor, but his ears are sharp. He hears running from across the garden. If you stay low, he may walk right past you.",
				ru = "Садовник не ушёл, когда мы его рассчитали. По ночам я слышу ножницы.\n\nОн плохо видит, но прекрасно слышит. Бег он слышит через весь сад. Если идти пригнувшись, он может пройти совсем рядом.",
			},
		},
		{
			Look = "Scrap",
			Title = { en = "Torn Page", ru = "Вырванная страница" },
			Text = {
				en = "The wardrobe saved me twice. The third time, he watched me climb in.\n\nTurn a corner first. Then hide.",
				ru = "Шкаф спас меня дважды. На третий раз я забежала в него у него на глазах.\n\nСначала сверни за угол. Потом прячься.",
			},
		},
		{
			Look = "Carved",
			Title = { en = "Carved into the Attic Floor", ru = "Надпись на полу чердака" },
			Text = {
				en = "CANDLES DIE WHEN HE IS NEAR\nCANDLES DIE WHEN HE IS NEAR\nCANDLES DIE",
				ru = "СВЕЧИ ГАСНУТ, КОГДА ОН РЯДОМ\nСВЕЧИ ГАСНУТ, КОГДА ОН РЯДОМ\nСВЕЧИ ГАСНУТ",
			},
		},
		{
			Look = "Log",
			Title = { en = "Garden Journal", ru = "Садовый журнал" },
			Text = {
				en = "October 14. Trimmed the north row.\nOctober 15. Trimmed the south row.\nOctober 16. The masters were screaming. Trimmed.\nOctober 17. Quiet. The scarecrow is facing the wrong way again. I did not turn it.",
				ru = "14 октября. Подрезал северный ряд.\n15 октября. Подрезал южный ряд.\n16 октября. Хозяева кричали. Подрезал.\n17 октября. Тихо. Пугало опять смотрит не туда, куда я его ставил.",
			},
		},
	},
}

return Config
