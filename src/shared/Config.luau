-- Все настройки баланса и звука — здесь. Тексты ночей и записок — на двух языках, остальные — в src/Lang.luau.
local Config = {
	-- сколько ключей прячется в каждой зоне в соло
	KeysPerZone = { Maze = 1, House = 3, Yard = 2 },
	AngerSteps = 5, -- столько прибавок ChasePerKey он получит, когда найдены все ключи

	Party = {
		Max = 6, -- сколько игроков помещается в отряд
		KeysPerZone = { Maze = 2, House = 4, Yard = 3 }, -- отряд из двух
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
				Burrows = 7, BurrowAfter = 30, BurrowRest = 55, BurrowMiss = 26, StunTime = 7,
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
				Burrows = 9, BurrowAfter = 22, BurrowRest = 40, BurrowMiss = 20, StunTime = 6,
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
				Burrows = 11, BurrowAfter = 14, BurrowRest = 30, BurrowMiss = 14, StunTime = 4.2,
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
				Burrows = 13, BurrowAfter = 10, BurrowRest = 22, BurrowMiss = 10, StunTime = 3.5,
			},
		},
	},

	RespawnDelay = 4.5,
	ReturnDelay = 9, -- через сколько секунд после финала все возвращаются в сторожку
	LastChance = 45, -- сколько ждать остальных, когда первый уже сбежал

	-- Подсказки новичку: через сколько секунд без находок прилетают мотыльки и ведут к ближайшему ключу
	Moths = { [0] = 45, [1] = 40, [2] = 90 }, -- по ночам; каких ночей нет, там мотыльков нет
	-- Побочные дела: колокол, шкатулка, пугало, цветы, портрет, колодец
	Errands = {
		From = 0, -- с какой ночи доступны
		Pieces = 4, -- на сколько обрывков порван портрет (мест для них восемь)
		Rest = 100, -- через сколько секунд снова можно звонить, заводить шкатулку и поворачивать пугало
		BellHear = 600, BoxHear = 170, ScarecrowHear = 60, WellHear = 50, -- с какого расстояния он придёт на шум
	},
	-- Чем отбиваться
	Items = {
		From = 2, -- с какой ночи лежат в саду
		Bottles = 7, Flashes = 2, PerFriend = 2, -- сколько лежит; прибавка бутылок за каждого напарника
		MaxBottles = 3, MaxFlashes = 1, -- сколько можно унести
		ThrowSpeed = 48, BottleHear = 95,
	},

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
		-- большой сад: вдали от всех он идёт быстрее, а если рядом долго никого нет — перебирается через нору
		FarDist = 75, FarPace = 1.5, -- «далеко» — это сколько студов до ближайшего игрока; во сколько раз быстрее идёт
		BurrowAfter = 24, BurrowRest = 45, -- сколько секунд никого рядом до норы; отдых между норами
		Burrows = 9, -- сколько нор открыто этой ночью; каждую можно засыпать
		BurrowNear = 32, BurrowFar = 80, -- на каком расстоянии от игрока вылезает
		BurrowTime = 2.4, -- сколько вылезает: слышно и видно
		BurrowMiss = 18, -- на сколько ошибается, когда идёт на запах
		StunTime = 5, StunRest = 10, -- сколько стоит ослеплённый; сколько после этого вспышка не действует
	},

	Brightness = -0.8, -- общая яркость картинки: 0.5 светлее, -0.5 темнее

	LightningFlashes = true, -- поставьте false, если вспышки мешают
	WindowHands = true, -- руки за окнами дома во время молний
	RainAmount = 0.05, -- 0..1, уменьшите для слабых устройств

	-- ID загруженного файла assets/sounds/SoundPack.ogg, например "rbxassetid://123456789".
	-- Пока пусто, играют простые звуки самого движка (Fallback).
	-- Pack — громкость записи из набора, Volume и Speed — громкость и высота запасного звука.
	SoundPack = "rbxassetid://138203649756335",
	Icons = "rbxassetid://119953615422747", -- значки интерфейса: assets/ui/Icons.png, рисует tools/icons.py
	-- Музыка: файл assets/sounds/MusicPack.ogg, сочинён в tools/make_music.py. Пусто — без музыки.
	MusicPack = "rbxassetid://80866513775747",
	Music = {
		Volume = 1, -- общая громкость музыки: 0 — выключить, 0.5 — вдвое тише
		FirstPause = 3, -- через сколько секунд после начала ночи вступает первая тема
		Pause = { 12, 28 }, -- тишина между темами ночью, от и до, секунды
	},
	-- Модель Садовника со скелетом (tools/blender), загруженная в Roblox. 0 — прежняя фигура из деталей.
	GardenerModel = 80706190365837,
	KitModel = 102915643834139, -- набор моделей для карты (tools/blender/kit.py); 0 — карта из старых деталей
	Sounds = {
		Rain = { Pack = 0.75, Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.55, Speed = 1.9, Loop = true },
		RoofRain = { Pack = 0.6, Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.45, Speed = 1.1, Loop = true },
		Wind = { Pack = 0.45, Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.3, Speed = 0.55, Loop = true },
		Drone = { Pack = 0.4, Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.16, Speed = 0.22, Loop = true },
		Chase = { Pack = 0.45, Fallback = "rbxasset://sounds/action_falling.ogg", Volume = 0.5, Speed = 0.45, Loop = true },
		Thunder = { Pack = 0.95, Fallback = "rbxasset://sounds/impact_explosion_03.mp3", Volume = 1.5, Speed = 0.55 },
		ThunderFar = { Pack = 0.5, Fallback = "rbxasset://sounds/impact_explosion_03.mp3", Volume = 0.7, Speed = 0.28 },
		Creak = { Pack = 0.6, Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.5, Speed = 0.4 },
		Door = { Pack = 0.7, Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.6, Speed = 0.55 },
		Groan = { Pack = 0.6, Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.5, Speed = 0.2 },
		Knock = { Pack = 0.6, Fallback = "rbxasset://sounds/action_jump_land.mp3", Volume = 0.5, Speed = 0.8 },
		Glass = { Pack = 0.25, Fallback = "rbxasset://sounds/action_jump_land.mp3", Volume = 0.12, Speed = 1.6 }, -- ладонь по окну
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
		Lodge = { Pack = 0.75, Loop = true }, -- темы: сторожка, две ночные, поиски, погоня, открытая калитка
		NightA = { Pack = 1.05 },
		NightB = { Pack = 0.95 },
		Hunt = { Pack = 0.8, Loop = true },
		Pursuit = { Pack = 0.8, Loop = true },
		Escape = { Pack = 0.75, Loop = true },
		Dawn = { Pack = 0.8 }, -- спасся
		Lost = { Pack = 0.8 }, -- остался в саду
		BoxTune = { Pack = 1 }, -- шкатулка в детской
		Toll = { Pack = 2.6 }, -- колокол часовни
		Rustle = { Pack = 0.4, Fallback = "rbxasset://sounds/action_get_up.mp3", Volume = 0.4, Speed = 0.8 },
	},

	-- Записки. Night — с какой ночи лежит в саду (нет — всегда), Hidden — спрятана: в дневнике об этом сказано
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
		{
			Look = "Diary",
			Title = { en = "Letter from the Study", ru = "Письмо из кабинета" },
			Text = {
				en = "To the gardener.\n\nYou are dismissed from 1 October. The graves by the house are not flower beds, and my children will not help you dig.\n\nLeave your keys with the cook.",
				ru = "Садовнику.\n\nС первого октября вы уволены. Могилы у дома — не клумбы, и мои дети больше не будут помогать вам копать.\n\nКлючи оставьте у кухарки.",
			},
		},
		{
			Look = "Log",
			Title = { en = "Chapel Book", ru = "Книга часовни" },
			Text = {
				en = "He comes whenever the bell rings. He stands at the door, hat in hand, and waits for a service.\n\nThere is nobody left to hold one. But while he waits, he is here and not with you.",
				ru = "На колокол он приходит всегда. Встаёт у дверей, шляпа в руке, и ждёт службы.\n\nСлужить давно некому. Но пока он ждёт, он здесь, а не рядом с вами.",
			},
		},
		{
			Look = "Hand",
			Title = { en = "To the Scarecrow", ru = "Письмо пугалу" },
			Text = {
				en = "Dear Mister Scarecrow, thank you for finding my doll.\n\nMama says you are made of straw. But I turned you around and you showed me where he hid it.",
				ru = "Дорогой господин Пугало, спасибо, что нашли мою куклу.\n\nМама говорит, вы из соломы. А я вас повернула, и вы показали, куда он её спрятал.",
			},
		},
		{
			Look = "Log", Night = 2,
			Title = { en = "Workshop Order", ru = "Заказ в мастерской" },
			Text = {
				en = "Five boxes, oak. Sizes as measured while they slept.\n\nSixth box: size unknown. Leave the lid off. Someone always comes in through the gate.",
				ru = "Пять ящиков, дуб. Размеры сняты, пока они спали.\n\nШестой ящик: размер неизвестен. Крышку не прибивать. Кто-нибудь всегда приходит через ворота.",
			},
		},
		{
			Look = "Diary",
			Title = { en = "Invitation to the Ball", ru = "Приглашение на бал" },
			Text = {
				en = "October 16. Music until dawn.\n\nP.S. Ignore the gardener if he stands at the window. He was asked to leave two weeks ago and has not understood it yet.",
				ru = "16 октября. Музыка до рассвета.\n\nP. S. Не обращайте внимания на садовника у окна. Его попросили уйти две недели назад, он пока этого не понял.",
			},
		},
		{
			Look = "Log", Night = 2,
			Title = { en = "Doctor's Notes", ru = "Записи доктора" },
			Text = {
				en = "Patient: the gardener. No pulse, no breath. The hands go on cutting.\n\nMagnesium light makes him cover his eyes for a few seconds. I had one flash left. It was enough to reach the stairs.",
				ru = "Пациент: садовник. Пульса нет, дыхания нет. Руки продолжают стричь.\n\nОт вспышки магния он на несколько секунд закрывает глаза. У меня оставалась одна. Мне хватило, чтобы добежать до лестницы.",
			},
		},
		{
			Look = "Hand", Night = 1, Hidden = true,
			Title = { en = "Under the Toys", ru = "Под игрушками" },
			Text = {
				en = "When he walks at night, I wind up my box. He stands by it and listens. He never touches me then.\n\nMama took the box away. I stole it back. It is here, in the nursery.",
				ru = "Когда он ходит ночью, я завожу шкатулку. Он встаёт рядом и слушает. Тогда он меня не трогает.\n\nМама забрала шкатулку. А я стащила её обратно. Она тут, в детской.",
			},
		},
		{
			Look = "Log", Night = 3,
			Title = { en = "Lease of the Garden", ru = "Договор на сад" },
			Text = {
				en = "1771. Garden let to one gardener, for life.\n1821. Renewed. Same hand.\n1871. Renewed. Same hand.\n\nNote in the margin: whose life?",
				ru = "1771. Сад сдан одному садовнику, пожизненно.\n1821. Продлено. Та же подпись.\n1871. Продлено. Та же подпись.\n\nНа полях: пожизненно — это чьей жизнью?",
			},
		},
		{
			Look = "Scrap", Night = 1,
			Title = { en = "The Coachman's Page", ru = "Страница кучера" },
			Text = {
				en = "Those are not moles. He goes down one hole and comes up at the other end of the garden, right behind you.\n\nI filled one in with my boots. That night he had to walk around.",
				ru = "Это не кроты. Он уходит в одну нору, а вылезает на другом конце сада, у вас за спиной.\n\nОдну я засыпал сапогами. В ту ночь ему пришлось идти в обход.",
			},
		},
		{
			Look = "Log", Night = 3, Hidden = true,
			Title = { en = "Seed Labels", ru = "Ярлыки от семян" },
			Text = {
				en = "Row 1. Father.\nRow 2. Mother.\nRow 3. The boy.\nRow 4. The girl. Water often.\nRow 5. The cook.\nRow 6. Free.",
				ru = "Ряд 1. Отец.\nРяд 2. Мать.\nРяд 3. Мальчик.\nРяд 4. Девочка. Поливать чаще.\nРяд 5. Кухарка.\nРяд 6. Свободен.",
			},
		},
		{
			Look = "Carved", Night = 4, Hidden = true,
			Title = { en = "Carved into an Apple Tree", ru = "Вырезано на яблоне" },
			Text = {
				en = "HE REMEMBERS\nWHERE YOU RAN\nRUN SOMEWHERE ELSE",
				ru = "ОН ПОМНИТ\nКУДА ТЫ БЕЖАЛ\nБЕГИ В ДРУГУЮ СТОРОНУ",
			},
		},
		{
			Look = "Carved", Night = 4, Hidden = true,
			Title = { en = "Behind the Tomb", ru = "За саркофагом" },
			Text = {
				en = "THE GARDENER\n1709 — 1771\nHE ASKED TO STAY WITH THE ROSES",
				ru = "САДОВНИК\n1709 — 1771\nПРОСИЛ ОСТАВИТЬ ЕГО С РОЗАМИ",
			},
		},
		{
			Look = "Log", Night = 5,
			Title = { en = "To the Next Gardener", ru = "Следующему садовнику" },
			Text = {
				en = "The locks are not for guests. They are for me.\n\nWhen all of them are open, I am allowed to go and somebody else must stay. Every time, I hide the keys again. I have nobody to leave the roses to.",
				ru = "Замки не от гостей. Они от меня.\n\nКогда откроют все, мне можно будет уйти, а кто-то другой останется. Поэтому я каждый раз прячу ключи снова. Мне не на кого оставить розы.",
			},
		},
		{
			Look = "Diary", Hidden = true,
			Title = { en = "Back of the Portrait", ru = "Оборот портрета" },
			Text = {
				en = "The whole family, October 15. He insisted on standing with us, in the back row, by the girl.\n\nThe photographer said there was no one there.",
				ru = "Вся семья, 15 октября. Он настоял, чтобы встать с нами, в заднем ряду, возле девочки.\n\nФотограф сказал, что там никого не было.",
			},
		},
		{
			Look = "Scrap", Night = 3, Hidden = true,
			Title = { en = "Bottle from the Well", ru = "Бутылка из колодца" },
			Text = {
				en = "I have been down here four days. I hear him dig around the well. He is not looking for me.\n\nHe is planting something. He sings to it.",
				ru = "Я здесь четвёртый день. Слышу, как он копает вокруг колодца. Он не ищет меня.\n\nОн что-то сажает. И поёт ему.",
			},
		},
		{
			Look = "Carved", Night = 2, Hidden = true,
			Title = { en = "Under the Angel", ru = "Под ангелом" },
			Text = {
				en = "SHE COVERS HER FACE\nBECAUSE SHE SAW\nWHO WATERS HER",
				ru = "ОНА ЗАКРЫЛА ЛИЦО\nПОТОМУ ЧТО ВИДЕЛА\nКТО ЕЁ ПОЛИВАЕТ",
			},
		},
	},

	-- Достижения: видны в дневнике и хранятся у игрока. Badge — номер значка Roblox (Creator Hub, Badges); 0 — значка пока нет.
	Marks = {
		{ Id = "Out1", Badge = 3049163540277910, Name = { en = "Out by Morning", ru = "До рассвета" }, Text = { en = "Escape on night 1 or harder.", ru = "Сбежать на ночи 1 или труднее." } },
		{ Id = "Out3", Badge = 0, Name = { en = "Shift Over", ru = "Конец смены" }, Text = { en = "Escape on night 3 or harder.", ru = "Сбежать на ночи 3 или труднее." } },
		{ Id = "Out4", Badge = 0, Name = { en = "Not Game Today", ru = "Не дичь" }, Text = { en = "Escape on night 4 or 5.", ru = "Сбежать на ночи 4 или 5." } },
		{ Id = "Out5", Badge = 0, Name = { en = "After the Harvest", ru = "После жатвы" }, Text = { en = "Escape on night 5.", ru = "Сбежать на ночи 5." } },
		{ Id = "Clean", Badge = 3946473920182139, Name = { en = "Not a Scratch", ru = "Ни царапины" }, Text = { en = "Escape on night 2 or harder without being caught.", ru = "Сбежать на ночи 2 или труднее и ни разу не попасться." } },
		{ Id = "Fast", Badge = 4234146127503269, Name = { en = "Quick Hands", ru = "Ловкие руки" }, Text = { en = "Escape on night 2 or harder in 8 minutes.", ru = "Сбежать на ночи 2 или труднее за 8 минут." } },
		{ Id = "Party", Badge = 2562242840812427, Name = { en = "Nobody Left Behind", ru = "Своих не бросаем" }, Text = { en = "Every member of the party escapes.", ru = "Из сада выбрался весь отряд." } },
		{ Id = "Reader", Badge = 927230703227832, Name = { en = "Avid Reader", ru = "Любопытный" }, Text = { en = "Read 8 notes.", ru = "Прочитать 8 записок." } },
		{ Id = "Secret", Badge = 3368631612492559, Name = { en = "Between the Lines", ru = "Между строк" }, Text = { en = "Read every hidden note.", ru = "Прочитать все спрятанные записки." } },
		{ Id = "Archive", Badge = 0, Name = { en = "The Whole Story", ru = "Вся история" }, Text = { en = "Read every note.", ru = "Прочитать все записки." } },
		{ Id = "Flowers", Badge = 4495766734046941, Name = { en = "Flowers for Her", ru = "Цветы для неё" }, Text = { en = "Lay flowers on the fresh grave.", ru = "Положить цветы на свежую могилу." } },
		{ Id = "Portrait", Badge = 0, Name = { en = "Family Portrait", ru = "Семейный портрет" }, Text = { en = "Put the torn portrait together.", ru = "Собрать порванный портрет." } },
		{ Id = "Errands", Badge = 0, Name = { en = "Good Help", ru = "Хороший помощник" }, Text = { en = "Do every errand in one night.", ru = "Сделать все дела в саду за одну ночь." } },
		{ Id = "Bell", Badge = 4118240378260271, Name = { en = "He Came to the Bell", ru = "Он пришёл на звон" }, Text = { en = "Lure him away with the chapel bell.", ru = "Увести его колоколом часовни." } },
		{ Id = "Bottle", Badge = 0, Name = { en = "Over There", ru = "Вон туда" }, Text = { en = "Lure him away with a bottle.", ru = "Увести его брошенной бутылкой." } },
		{ Id = "Flash", Badge = 3906827739161896, Name = { en = "Say Cheese", ru = "Улыбочку" }, Text = { en = "Break free with a magnesium flash.", ru = "Вырваться с помощью магниевой вспышки." } },
		{ Id = "Burrows", Badge = 0, Name = { en = "Mole Hunt", ru = "Охота на крота" }, Text = { en = "Fill in 4 burrows in one night.", ru = "Засыпать 4 норы за одну ночь." } },
		{ Id = "Loom", Badge = 2868379705141847, Name = { en = "Not a Sound", ru = "Ни звука" }, Text = { en = "Stay hidden while he stands beside you.", ru = "Усидеть в укрытии, пока он стоит рядом." } },
	},
}

return Config
