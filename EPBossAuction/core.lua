local addonName = ...
EPBossAuction = {}
local auction = EPBossAuction

-- ============================================================
-- core.lua — ядро аддона
-- ============================================================
-- Здесь: список боссов/предметов (auction.bosses), настройки по
-- умолчанию (auction.defaults), явка на босса (SIGNUP_CATEGORIES
-- и функции Get/Toggle/ApplySignup), утилиты общего назначения
-- (CompareVersions, FormatNumber, DeepCopy, MergeDefaults) и
-- загрузка/сохранение SavedVariables.
--
-- Остальные файлы дополняют ту же таблицу auction (объявленную
-- здесь) своими методами:
--   comm.lua    — сетевой протокол (SendAddonMessage/Handle_*)
--   ui.lua      — главное окно и все визуальные элементы
--   events.lua  — обработка событий WoW, точка входа при загрузке
--   epgp.lua    — получение EP игрока из стороннего EPGP-аддона
--   theme.lua   — цвета/скин интерфейса
--   options.lua — панель настроек
--   minimap.lua — кнопка на миникарте
--   attendance.lua — посещаемость (только для тех, кто может редактировать офицерскую заметку): данные и подсчёт
--   attendance_sync.lua — синхронизация истории посещаемости между офицерами
--   attendance_ui.lua — вкладка Attendance в главном окне
--   stats.lua / stats_ui.lua — статистика выдач и ЕП (журнал выдач ЛМ) и её вкладка
-- ============================================================

-- ======================
-- Настройки и переменные
-- ======================
auction.prefix = "EPBAUC"
-- Версия берётся из `## Version:` в EPBossAuction.toc — единственное место,
-- где её нужно менять. Список изменений для "Что нового?" — в changelog.lua.
auction.version = GetAddOnMetadata("EPBossAuction", "Version") or "0.0.0"

auction.debug = true

-- Состав группы (клиент 5.4.8). GetNumRaidMembers/GetNumPartyMembers удалены в 5.0.4:
-- GetNumGroupMembers() считает игроков и в обычной группе, и в рейде (0 — вне группы),
-- поэтому «рейд» и «обычная группа» различаются только через IsInRaid().
-- Все места аддона, которым нужны эти числа, берут их отсюда.

-- Сколько игроков в рейде (включая меня); 0, если я не в рейде. Индексы GetRaidRosterInfo: 1..это число.
function auction:GetRaidCount()
    if not IsInRaid() then return 0 end
    return GetNumGroupMembers() or 0
end

-- Сколько ДРУГИХ игроков в обычной группе (до 4, без меня); 0 в рейде и вне группы.
-- Юниты: "party1".."partyN".
function auction:GetPartyCount()
    if IsInRaid() then return 0 end
    return GetNumSubgroupMembers() or 0
end

-- Я лидер рейда/группы или помощник (можно писать в RAID_WARNING). UnitIsGroupAssistant
-- для лидера возвращает false, поэтому лидера проверяем отдельно.
function auction:IsRaidLeaderOrAssistant()
    return (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) and true or false
end
auction.fullyLoaded = false
auction.pendingWorldEnter = nil

-- Предметы боссов. "Служебные" слоты (хочу бить / отдохнуть)
-- больше не хранятся тут как фейковые itemID — см. auction.SIGNUP_CATEGORIES
-- и функции явки (GetSignupSet/ToggleSignup/...) ниже.
-- Предметы, которые падают с босса в нескольких экземплярах (например, токены по 2 шт.):
-- [itemID] = сколько копий выпадает. Для остальных предметов подразумевается 1.
-- Влияет на резерв: предмет закрыт для ставок, только когда в резерве столько же копий,
-- сколько выпадает (резерв 1 из 2 — ставки на вторую копию остаются открытыми).
auction.ITEM_COPIES = {
    [31089] = 2,   -- Иллидан Ярость Бури
    [31098] = 2,   -- Совет Иллидари
    [31101] = 2,   -- Матушка Шахраз
    [31097] = 2,   -- Архимонд
    [31092] = 2,   -- Каз'рогал
}

auction.bosses = {
    ["Лютый Хлад"] = {156100, 156101, 156102, 156103, 156104, 156105, 156106, 156107, 156108, 156109, 156110, 156111, 156160, 156161},
    ["Анетерон"] = {156112, 156113, 156114, 156115, 156116, 156117, 156118, 156119, 156120, 156121, 156122, 156123, 156162, 156163, 156180, 154664, 154672, 154720, 154728, 154784, 154792, 154800, 154808, 154824, 154832, 154864},
    ["Каз'рогал"] = {31092, 59495, 101395, 156124, 156125, 156126, 156128, 156129, 156130, 156131, 156132, 156133, 156134, 156135, 156164, 156165},
    ["Азгалор"] = {156136, 156137, 156138, 156139, 156140, 156141, 156142, 156143, 156144, 156145, 156146, 156147, 156166, 156167, 154655, 154671, 154679, 154711, 154719, 154727, 154743, 154751, 154767, 154783, 154799, 154807},
    ["Архимонд"] = {156148, 156149, 156151, 156154, 156155, 156168, 156169, 156170, 156171, 156172, 156173, 156174, 156175, 156176, 156177, 156178, 156179, 31097},
    ["Мурозонд"] = {139026, 139027, 139028, 139029, 139030, 139031, 139032, 139033, 139034, 139035, 139036, 139037, 139038, 139039, 139048, 139049, 139050, 139051, 139045, 139053, 139054, 139055, 139056, 139057, 139058},
    ["Верховный полководец Надж'ентус"] = {156181, 156182, 156183, 156184, 156185, 156186, 156187, 156188, 156189, 156190, 156191, 156192, 156193, 156194, 156195, 156196},
    ["Супремус"] = {156197, 156198, 156199, 156200, 156201, 156202, 156203, 156204, 156205, 156206, 156207, 156208, 156209, 156210, 156211, 156212},
    ["Реликварий душ"] = {102225, 156224, 156225, 156226, 156227, 156228, 156229, 156230, 156231, 156232, 156233},
    ["Гуртогг Кипящая Кровь"] = {104265, 156234, 156235, 156236, 156237, 156238, 156239, 156240, 156242, 156243, 156244, 156256},
    ["Терон Кровожад"] = {104266, 156245, 156246, 156247, 156248, 156249, 156250, 156251, 156252, 156253, 156254},
    ["Тень Акамы"] = {99898, 102221,  102224, 102220, 156213, 156214, 156215, 156216, 156217, 156218, 156220, 156221, 156222, 156223},
    ["Зорт"] = {97753, 97754, 97755, 97756, 97757, 97760, 97761, 97762, 97763, 97767, 97768, 97769},
    ["Матушка Шахраз"] = {102229, 104267, 156267, 156284, 156276, 156257, 156265, 156258, 156260, 156259, 156266, 156262, 156264, 31101},
    ["Совет Иллидари"] = {102223, 156277, 156278, 156274, 156282, 156280, 102226, 156261, 102222, 156281, 102227, 156263, 156275, 31098},
    ["Иллидан Ярость Бури"] = {102228, 156268, 156285, 156286, 156287, 156288, 156289, 156290, 156291, 156292, 156293, 156294, 156295, 156296, 156297, 31089},

    -- Новые боссы (Бронзовое святилище, Ульдуар 25 героич.) — предметы ещё
    -- не заведены, список пуст. Наполнить, когда появятся ID предметов.
    ["Импорус"] = {},
    ["Исказитель времени Элонус"] = {},
    ["Огненный Левиафан"] = {},
    ["Повелитель горнов Игнис"] = {},
    ["Острокрылая"] = {},
    ["Разрушитель ХТ-002"] = {},
    ["Железное Собрание"] = {},
    ["Кологарн"] = {},
    ["Ауриайя"] = {},
    ["Ходир"] = {},
    ["Торим"] = {},
    ["Фрейя"] = {},
    ["Мимирон"] = {},
    ["Генерал Везакс"] = {},
    ["Йогг-Сарон"] = {},
    ["Алгалон Наблюдатель"] = {},
}

-- ======================
-- Явка на босса (хочу бить / хочу отдохнуть)
-- ======================
auction.SIGNUP_CATEGORIES = {
    { key = "fight",   label = "Хочу бить",      icon = "Interface\\Icons\\Ability_DualWield" },
    { key = "rest",    label = "Хочу отдохнуть",  icon = "Interface\\Icons\\Spell_Nature_Sleep" },
}

-- Набор допустимых ключей явки (из SIGNUP_CATEGORIES). Всё, чего тут нет
-- (например, убранная категория "valanyr" — "Хочу валик"), игнорируется
-- при приёме SIGNUP по сети и вычищается из сохранённых данных при входе.
auction.SIGNUP_VALID = {}
for _, cat in ipairs(auction.SIGNUP_CATEGORIES) do
    auction.SIGNUP_VALID[cat.key] = true
end

-- Удаляет из auction.signups категории, которых больше нет в
-- SIGNUP_CATEGORIES (хвосты от старых версий в EPBossAuctionDB.signups).
function auction:PurgeObsoleteSignups()
    if type(self.signups) ~= "table" then return end
    for bossName, cats in pairs(self.signups) do
        if type(cats) == "table" then
            for key in pairs(cats) do
                if not self.SIGNUP_VALID[key] then
                    cats[key] = nil
                end
            end
        else
            self.signups[bossName] = nil
        end
    end
end

-- self.signups[bossName][category] = { [playerName] = true, ... }
function auction:GetSignupSet(bossName, category)
    self.signups = self.signups or {}
    self.signups[bossName] = self.signups[bossName] or {}
    self.signups[bossName][category] = self.signups[bossName][category] or {}
    return self.signups[bossName][category]
end

-- Отметился ли конкретный игрок в этой категории явки этого босса.
function auction:IsSignedUp(bossName, category, playerName)
    return self:GetSignupSet(bossName, category)[playerName] == true
end

-- Сколько человек отметилось в категории — то самое число в скобках на
-- кнопке явки ("Хочу бить (7)").
function auction:GetSignupCount(bossName, category)
    local n = 0
    for _ in pairs(self:GetSignupSet(bossName, category)) do n = n + 1 end
    return n
end

-- Отсортированный список имён отметившихся — для тултипа кнопки явки.
function auction:GetSignupNames(bossName, category)
    local names = {}
    for player in pairs(self:GetSignupSet(bossName, category)) do
        table.insert(names, player)
    end
    table.sort(names)
    return names
end

-- Переключить свою явку локально + разослать по сети
function auction:ToggleSignup(bossName, category)
    local playerName = UnitName("player")
    local set = self:GetSignupSet(bossName, category)
    local newState = not set[playerName]
    if newState then
        set[playerName] = true
    else
        set[playerName] = nil
    end
    self:RequestSaveData()
    self:BroadcastSignup(bossName, category, playerName, newState)
    return newState
end

-- Применить входящее состояние явки от другого игрока (без повторной рассылки)
function auction:ApplySignup(bossName, category, playerName, state)
    -- Неизвестная категория (например, "valanyr" от клиента на старой версии) — игнорируем
    if not self.SIGNUP_VALID[category] then return end
    local set = self:GetSignupSet(bossName, category)
    if state then
        set[playerName] = true
    else
        set[playerName] = nil
    end
    if self.RefreshSignupButtons then
        self:RefreshSignupButtons()
    end
end

-- Подземелья -> боссы (для дропдауна "Подземелье"). Порядок внутри группы —
-- порядок в дропдауне "Босс". Если группировка не совпадает с тем, что у
-- вас на сервере — это просто список имён, переставляй/переименовывай как
-- нужно, на данные ставок/явки/сеть это не влияет (см. DEVELOPER_GUIDE.md).
auction.instances = {
    ["Чёрный Храм"] = {
        "Верховный полководец Надж'ентус",
        "Супремус",
        "Реликварий душ",
        "Гуртогг Кипящая Кровь",
        "Терон Кровожад",
        "Тень Акамы",
        "Матушка Шахраз",
        "Совет Иллидари",
        "Иллидан Ярость Бури",
    },
    ["Битва за гору Хиджал"] = {
        "Лютый Хлад",
        "Анетерон",
        "Каз'рогал",
        "Азгалор",
        "Архимонд",
    },
    ["Боссы Категорий"] = {
        "Зорт",
    },
    ["Бронзовое святилище"] = {
        "Импорус",
        "Исказитель времени Элонус",
        "Мурозонд",
    },
    ["Ульдуар 25 (героический)"] = {
        "Огненный Левиафан",
        "Повелитель горнов Игнис",
        "Острокрылая",
        "Разрушитель ХТ-002",
        "Железное Собрание",
        "Кологарн",
        "Ауриайя",
        "Ходир",
        "Торим",
        "Фрейя",
        "Мимирон",
        "Генерал Везакс",
        "Йогг-Сарон",
        "Алгалон Наблюдатель",
    },
}
auction.instanceOrder = {
    "Чёрный Храм",
    "Битва за гору Хиджал",
    "Боссы Категорий",
    "Бронзовое святилище",
    "Ульдуар 25 (героический)",
}

-- Обратный индекс bossName -> instanceName, для восстановления выбора при
-- входе (events.lua) и для UpdateLockCheckbox/прочего кода, которому нужно
-- только имя босса, а не подземелье.
auction.bossToInstance = {}
for instanceName, bosses in pairs(auction.instances) do
    for _, bossName in ipairs(bosses) do
        auction.bossToInstance[bossName] = instanceName
    end
end

-- bossOrder оставлен для обратной совместимости (вдруг где-то ещё
-- используется плоский список) — собирается из instances/instanceOrder,
-- отдельно не редактируется.
auction.bossOrder = {}
for _, instanceName in ipairs(auction.instanceOrder) do
    for _, bossName in ipairs(auction.instances[instanceName]) do
        table.insert(auction.bossOrder, bossName)
    end
end
auction.bids = {}
auction.selectedBoss = nil
auction.selectedInstance = nil
auction.selectedItem = nil
auction.lastLM = nil
auction.myEP = 0

auction.sortedBids = {}
auction.maxBidCache = {}
auction.myBidCache = {}

auction.saveTimer = nil
auction.pendingSaveTimer = nil
auction.dataDirty = false
auction.lastSaveTime = 0
auction.isLMMode = false
auction.receivedItems = {}
auction.ITEM_INFO_MAX_RETRIES = 20      -- 20 x 0.5 с = 10 с ожидания названий предметов
auction.WORLD_RESYNC_COOLDOWN = 300   -- сек: не чаще раза в 5 минут пересинхронизация на загрузочных экранах
auction.receivedSync = false
auction.receivedAck = false

auction.updateTimer = nil
auction.lastEPUpdate = 0
auction.epUpdateInterval = 300
auction.epUpdatePending = false
auction.isUpdatingEP = false

auction.windowScale = 1.0
auction.minScale = 0.7
auction.maxScale = 1.5
auction.scaleStep = 0.1

auction.minimapButton = nil
auction.minimapButtonPosition = { angle = 0 }

auction.bidsLocked = false

-- Правила аукциона. Зашиты в код, не настраиваются и по сети не рассылаются:
-- каждый клиент проверяет их сам (UI.lua SendBidLocal, GetMaxBidAmount).
auction.MIN_BID = 100            -- минимальная ставка в ЕП (0 — отмена своей ставки)
auction.OFFSPEC_MULTIPLIER = 0.5 -- офф-спек: максимум ставки = ЕП * этот коэффициент

auction.outbidNotified = {}
auction.outbidThrottle = {}

auction.playerEPCache = {}
auction.playerEPCacheTime = {}
auction.playerClassCache = {}

auction.defaults = {
    general = {
        debug = false,
        devMode = false,          -- «Режим разработчика»: виртуальные ЛМ/офицер/EPGP для тестового сервера
        shape = "round",          -- форма оформления: "round" | "square" (применяется после /reload)
        palette = "dark",         -- палитра: "dark" | "midnight" | "warcraft" (см. theme.lua)
        confirmBid = false,
        soundEnabled = true,
        soundFile = "Interface\\AddOns\\EPBossAuction\\sounds\\bid.ogg",
        announceToRaid = false,    -- устарело: заменено на announceLock/announceClear (миграция в events.lua)
        announceLock = false,      -- рейд-варн при блокировке/разблокировке ставок
        announceClear = false,     -- рейд-варн при очистке таблицы
        announceMigrated = false,
        outbidNotify = "screen",   -- как сообщать о перебитой ставке: screen | chat | both | none
        confirmThreshold = 0,      -- порог подтверждения: 0 — всегда, N — от N ЕП, -1 — больше половины моего ЕП
        showUpdatePopup = true,    -- окно «Доступна новая версия»
        showWhatsNew = true,       -- окно «Что нового?» после обновления
        showLoadMessage = true,    -- строка «EPBossAuction ... загружен» в чате при входе
    },
    -- Настройки Loot Master (lootmaster.lua). Значения по умолчанию = прежние константы.
    lootset = {
        minQuality = 4,            -- 0..4: минимальное качество предметов в окне выдачи (4 = эпик)
        topBids = 3,               -- сколько лучших ставок показывать в окне выдачи
        giveTimeout = 4,           -- сек ожидания подтверждения выдачи
        massRepeatSeconds = 1800,   -- сек: окно предупреждения о повторном массовом начислении
        announceGive = false,      -- объявлять выдачу предмета в рейд-чат
        blockOverCharge = false,   -- не позволять списывать больше ЕП, чем есть у игрока
        lateClearWindow = 12,      -- сек: слот очистился с опозданием после таймаута — всё равно считаем выдачей
        massMultipliers = "1, 1.25, 2",  -- коэффициенты кнопок массового начисления (до трёх чисел)
        ignored = {},              -- предметы, которые окно выдачи не показывает: [itemID] = true
        autoLockSeconds = 0,       -- автоблокировка ставок через N сек после открытия добычи (0 — выключено)
        snapshotWithMass = false,  -- вместе с массовым начислением записывать снимок посещаемости
        clearBidsAfterCharge = false,  -- после списания убирать остальные ставки на предмет (если копий больше нет)
    },
    table = {
        itemFontSize = 12,
        itemWidth = 250,      -- ширина колонки предметов (в окне настроек не выводится)
        bidFontSize = 12,
        rowHeight = 20,
        showIcons = true,
        showTopBids = 2,
        hideNoBids = false,
        hideReserved = false,    -- скрывать зарезервированные предметы
        alwaysShowMyBid = false, -- показывать мою ставку, даже если она вне топ-N
        sortMode = "list",       -- list | name | bids | mine
        watchlistOnly = false,   -- показывать только отмеченные предметы (watchlist.lua)
        evenRowColor = {1, 1, 1, 0.03},
        oddRowColor = {0, 0, 0, 0},
        selectedRowColor = {0.80, 0.62, 0.10, 0.30},
        hoverRowColor = {0.2, 0.2, 0.2, 0.5},
        itemColorMode = "gold",
        tooltipAnchor = "CURSOR",
    },
    minimap = {
        show = true,
        position = { angle = 0 },
    },
    -- Белый список предметов (watchlist.lua): [itemID] = true
    watchlist = {},
    -- Секции настроек модулей (attendance, stats…) добавляют сами модули (RegisterModule, defaults).
    window = {
        scale = 1.0,
        width = 650,
        height = 605,
        point = "CENTER",
        relativePoint = "CENTER",
        x = 0,
        y = 0,
        alpha = 1.0,
        locked = false,
        hideInCombat = false,    -- прятать окно на время боя
    },
}

auction.db = {}

-- ======================
-- Таймеры (оптимизированные, без сортировки)
-- ======================
auction.timerFrame = CreateFrame("Frame")
auction.timerId = 0
auction.timers = {}

auction.timerFrame:SetScript("OnUpdate", function()
    local now = GetTime()
    local i = 1
    while i <= #auction.timers do
        local timer = auction.timers[i]
        if timer.expires <= now then
            table.remove(auction.timers, i)
            local ok, err = pcall(timer.cb)
            if not ok and auction.Debug then
                auction:Debug("Timer error: " .. tostring(err))
            end
        else
            i = i + 1
        end
    end
end)

-- ======================
-- Самописный таймер (замена AceTimer-3.0, которого в проекте нет — см.
-- DEVELOPER_GUIDE.md). OnUpdate-фрейм проверяет очередь self.timers
-- каждый кадр и запускает те callback, чьё время (GetTime()) настало.
-- ======================
function auction:ScheduleTimer(callback, delay)
    self.timerId = self.timerId + 1
    local id = tostring(self.timerId)
    local expires = GetTime() + delay
    table.insert(self.timers, { id = id, cb = callback, expires = expires })
    return id
end

-- Отменяет таймер по id, возвращённому из ScheduleTimer, если он ещё не сработал.
function auction:CancelTimer(id)
    for i, timer in ipairs(self.timers) do
        if timer.id == id then
            table.remove(self.timers, i)
            break
        end
    end
end

-- ======================
-- Утилиты
-- ======================
function auction:Debug(msg, ...)
    if not self.debug then return end
    if select('#', ...) > 0 then
        msg = string.format(msg, ...)
    end
    DEFAULT_CHAT_FRAME:AddMessage("|cff888888[EPBA DEBUG]|r "..msg)
end

-- Рекурсивная глубокая копия таблицы (для не-таблиц — просто возврат значения).
-- Используется, чтобы не расшарить один и тот же вложенный стол между
-- auction.defaults и auction.db (см. MergeDefaults).
function auction:DeepCopy(orig)
    if type(orig) ~= "table" then return orig end
    local copy = {}
    for k, v in pairs(orig) do
        copy[k] = self:DeepCopy(v)
    end
    return copy
end

-- Сравнение версий вида "3.0.18": 1 если v1 новее, -1 если старее, 0 если равны
function auction:CompareVersions(v1, v2)
    local function toParts(v)
        local parts = {}
        for numStr in tostring(v):gmatch("%d+") do
            table.insert(parts, tonumber(numStr))
        end
        return parts
    end
    local p1, p2 = toParts(v1), toParts(v2)
    for i = 1, math.max(#p1, #p2) do
        local a, b = p1[i] or 0, p2[i] or 0
        if a ~= b then return a > b and 1 or -1 end
    end
    return 0
end

-- Рекурсивно накладывает сохранённые настройки (saved, из SavedVariables)
-- поверх дефолтов (defaults, auction.defaults), начиная с глубокой копии
-- дефолтов. Так у новых ключей, которых нет в старом сохранении (появились
-- в новой версии аддона), всегда будет значение по умолчанию — апдейт
-- настроек между версиями ничего специально делать не требует.
function auction:MergeDefaults(saved, defaults)
    local merged = self:DeepCopy(defaults)
    if type(saved) ~= "table" then return merged end
    for k, v in pairs(saved) do
        if type(v) == "table" and type(merged[k]) == "table" then
            merged[k] = self:MergeDefaults(v, merged[k])
        else
            merged[k] = v
        end
    end
    return merged
end

-- Форматирует число с разделителями разрядов через пробел ("12 345").
function auction:FormatNumber(n)
    if not n then return "0" end
    local sign = ""
    if n < 0 then
        sign = "-"
        n = -n
    end
    local int_part, frac_part = math.modf(n)
    local formatted = tostring(int_part):reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", "")
    if frac_part > 0 then
        formatted = formatted .. string.format("%.2f", frac_part):sub(2)
    end
    return sign .. formatted
end

-- Перестраивает self.playerClassCache (имя -> класс) по текущему составу
-- рейда/группы + сам игрок. Нужен, чтобы красить имена по классу
-- (FormatColoredName/GetClassColor) без похода в GetRaidRosterInfo на
-- каждую перерисовку строки таблицы.
function auction:CacheRaidClasses()
    local newCache = {}
    if IsInRaid() then
        for i = 1, self:GetRaidCount() do
            local name, _, _, _, _, class = GetRaidRosterInfo(i)
            if name then
                newCache[name] = class or "UNKNOWN"
            end
        end
    elseif IsInGroup() then
        for i = 1, self:GetPartyCount() do
            local unit = "party"..i
            local name = UnitName(unit)
            local _, class = UnitClass(unit)
            if name then
                newCache[name] = class or "UNKNOWN"
            end
        end
    end
    local _, playerClass = UnitClass("player")
    newCache[UnitName("player")] = playerClass
    self.playerClassCache = newCache
end

-- Цветовой код |cffRRGGBB для класса игрока, по кэшу из CacheRaidClasses;
-- белый, если класс неизвестен (игрок вне кэша, например, не в рейде).
function auction:GetClassColor(playerName)
    if not playerName then return "|cffffffff" end
    local class = self.playerClassCache[playerName]
    if not class and self.IsDeveloperMode and self:IsDeveloperMode() and self.devSampleClasses then
        class = self.devSampleClasses[playerName]
    end
    if class and RAID_CLASS_COLORS[class] then
        local c = RAID_CLASS_COLORS[class]
        return string.format("|cff%02x%02x%02x", c.r*255, c.g*255, c.b*255)
    end
    if playerName == UnitName("player") then
        local _, playerClass = UnitClass("player")
        local color = RAID_CLASS_COLORS[playerClass]
        if color then
            return string.format("|cff%02x%02x%02x", color.r*255, color.g*255, color.b*255)
        end
    end
    return "|cffffffff"
end

-- Имя игрока с префиксом цвета класса — то, что реально подставляется в строки таблицы.
function auction:FormatColoredName(playerName)
    return self:GetClassColor(playerName) .. playerName
end

-- Наследие старой системы "кастомных названий предметов" (до явки на босса
-- через SIGNUP_CATEGORIES). self.itemNames больше нигде не заполняется,
-- так что эта функция всегда возвращает nil — оставлена только чтобы не
-- трогать вызовы ниже; при желании можно убрать вместе с GetCachedItemName.
function auction:GetConfiguredItemName(bossName, itemID)
    local bossItems = self.itemNames and self.itemNames[bossName]
    return bossItems and bossItems[itemID] or nil
end

-- ⚠ ЗАТЕНЕНА одноимённой функцией в ui.lua (грузится позже по .toc — та
-- версия и работает по факту). Эта — мёртвый код, реализации к тому же
-- РАЗНЫЕ (эта не кэширует иконку, ui.lua-версия кэширует). Не редактировать
-- эту копию рассчитывая на эффект — правки нужны в ui.lua:GetCachedItemName.
function auction:GetCachedItemName(itemID, bossName)
    local configuredName = self:GetConfiguredItemName(bossName or self.selectedBoss, itemID)
    if configuredName and configuredName ~= "" then return configuredName end
    if not self.itemNameCache then self.itemNameCache = {} end
    if self.itemNameCache[itemID] then return self.itemNameCache[itemID] end
    local name = GetItemInfo(itemID)
    if name then
        self.itemNameCache[itemID] = name
        return name
    end
    return "item:" .. itemID
end

-- Полностью сбрасывает кэш чужого EP (playerEPCache/playerEPCacheTime).
function auction:ClearPlayerEPCache()
    self.playerEPCache = {}
    self.playerEPCacheTime = {}
end

-- Кладёт значение EP игрока в кэш с текущей меткой времени.
function auction:SetCachedPlayerEP(playerName, ep)
    self.playerEPCache[playerName] = ep
    self.playerEPCacheTime[playerName] = GetTime()
end

-- Значение EP из кэша, если ему не больше 300 сек (5 мин), иначе nil —
-- чтобы не показывать совсем протухшие данные по чужому EP.
function auction:GetCachedPlayerEP(playerName)
    local ep = self.playerEPCache[playerName]
    if ep and (GetTime() - (self.playerEPCacheTime[playerName] or 0)) < 300 then
        return ep
    end
    return nil
end

-- Максимально допустимая ставка сейчас: весь мой EP для main-спека,
-- или EP * OFFSPEC_MULTIPLIER (округлено вниз) для офф-спека.
function auction:GetMaxBidAmount(isOffspec)
    local currentEP = self.myEP or 0
    if isOffspec then
        return math.floor(currentEP * self.OFFSPEC_MULTIPLIER)
    end
    return currentEP
end

-- Проигрывает звук уведомления о перебитой ставке, если звук включён в настройках.
function auction:PlayOutbidSound()
    if self.db and self.db.general and self.db.general.soundEnabled then
        local soundFile = self.db.general.soundFile or "Sound\\Interface\\RaidWarning.wav"
        PlaySoundFile(soundFile)
    end
end

-- Перестраивает self.sortedBids[boss][itemID] — копию ставок по этому
-- предмету, отсортированную по убыванию суммы. Отдельная от self.bids
-- таблица, чтобы не сортировать на каждую перерисовку строки таблицы —
-- вызывается один раз после любого изменения ставок.
function auction:UpdateSortedBids(bossName, itemID)
    self.sortedBids[bossName] = self.sortedBids[bossName] or {}
    local bids = self.bids[bossName] and self.bids[bossName][itemID]
    if bids then
        local sorted = {}
        for _, bid in ipairs(bids) do
            table.insert(sorted, bid)
        end
        table.sort(sorted, function(a,b) return a.amount > b.amount end)
        self.sortedBids[bossName][itemID] = sorted
    else
        self.sortedBids[bossName][itemID] = {}
    end
end

-- Пересчитывает maxBidCache/myBidCache (максимальная ставка и МОЯ ставка
-- по этому предмету) — быстрый доступ для UI без прохода по всему списку
-- ставок на каждый кадр/рефреш.
function auction:UpdateBidCaches(bossName, itemID)
    local bids = self.bids[bossName] and self.bids[bossName][itemID]
    local key = bossName .. ":" .. itemID
    local playerName = UnitName("player")
    local maxBid = 0
    local myBid = 0
    if bids then
        for _, bid in ipairs(bids) do
            if bid.amount > maxBid then maxBid = bid.amount end
            if bid.player == playerName then myBid = bid.amount end
        end
    end
    self.maxBidCache[key] = maxBid
    self.myBidCache[key] = myBid
end

-- ======================
-- Сброс сетевого состояния клиента
-- Данные ставок — только от текущего ЛМ (он источник истины, версий данных нет),
-- поэтому при смене ЛМ или выходе из группы достаточно сбросить флаги получения
-- данных и публичный резерв прошлого ЛМ.
-- ======================

-- Смена ЛМ: прогресс синхронизации со старым лутером больше не актуален.
function auction:ResetForNewLM()
    self.receivedItems = {}
    self.receivedSync = false
    self.receivedAck = false
    self.reservePublic = {}     -- публичный резерв прислал прошлый ЛМ; новый пришлёт свой
    self.reservePending = {}
    self:Debug("Сброшено состояние синхронизации для нового Loot Master")
end

-- Выход из группы/рейда: больше не с кем сверяться — сброс lastLM и данных чужого ЛМ,
-- с немедленным SaveData, если аддон уже загружен.
function auction:ResetOnGroupExit()
    -- Если мы знали чужого ЛМ, то наши ставки — лишь кэш его данных: после выхода
    -- из группы они устарели. Если ЛМ был я сам (или ЛМ неизвестен), ставки —
    -- единственный источник истины, их не трогаем. (При СМЕНЕ ЛМ ставки не чистятся.)
    local knownForeignLM = self.lastLM and self.lastLM ~= UnitName("player")
    if knownForeignLM and next(self.bids) then
        self.bids = {}
        self:RebuildBidData()
        if self.selectedBoss and self.frame and self.frame:IsShown() then self:RequestRefresh() end
    end
    self.reconcileBoss = nil
    self.lastLM = nil
    self.receivedItems = {}
    self.receivedSync = false
    self.receivedAck = false
    self.reservePublic = {}
    self.reservePending = {}
    self:Debug("Сброшено состояние после выхода из группы/рейда")
    if self.fullyLoaded then
        self:SaveData()
    end
end

-- Полный пересчёт sortedBids/maxBidCache/myBidCache по всем боссам и
-- предметам сразу. Вызывается один раз после загрузки SavedVariables
-- (когда self.bids только что восстановлен и все кэши-производные пустые).
function auction:RebuildBidData()
    wipe(self.sortedBids)
    wipe(self.maxBidCache)
    wipe(self.myBidCache)
    for bossName, bossBids in pairs(self.bids or {}) do
        for itemID, _ in pairs(bossBids) do
            self:UpdateSortedBids(bossName, itemID)
            self:UpdateBidCaches(bossName, itemID)
        end
    end
end

-- EP произвольного игрока (не обязательно себя): для себя — сразу
-- self.myEP, для остальных — сначала кэш (если не forceRefresh), иначе
-- тот же перебор API EPGP-аддона, что и в epgp.lua (продублирован тут,
-- т.к. epgp.lua умеет получать только СВОЙ EP). Результат кэшируется.
function auction:GetPlayerEP(playerName, forceRefresh)
    if not playerName or playerName == "" then
        return 0
    end

    if playerName == UnitName("player") then
        return tonumber(self.myEP) or 0
    end

    if not forceRefresh then
        local cached = self:GetCachedPlayerEP(playerName)
        if cached ~= nil then
            return cached
        end
    end

    local epgpTable = self:GetEPGPTable()
    if not epgpTable then
        return self:GetCachedPlayerEP(playerName) or 0
    end

    local resolvedEP = self:ResolveEP(epgpTable, playerName)

    if resolvedEP == nil then
        resolvedEP = self:GetCachedPlayerEP(playerName) or 0
    end

    self:SetCachedPlayerEP(playerName, resolvedEP)
    return resolvedEP
end

-- Принудительно обновляет кэш EP (GetPlayerEP с forceRefresh=true) для
-- себя и всех, кто сейчас в рейде/группе.
function auction:RefreshPlayerEPCache()
    self:ClearPlayerEPCache()

    local playerName = UnitName("player")
    if playerName then
        self:SetCachedPlayerEP(playerName, tonumber(self.myEP) or 0)
    end

    if IsInRaid() then
        for i = 1, self:GetRaidCount() do
            local name = GetRaidRosterInfo(i)
            if name then
                self:GetPlayerEP(name, true)
            end
        end
    elseif IsInGroup() then
        for i = 1, self:GetPartyCount() do
            local name = UnitName("party"..i)
            if name then
                self:GetPlayerEP(name, true)
            end
        end
    end
end

-- Строковый "отпечаток" текущего состава рейда (отсортированные имена
-- через запятую), "solo" вне рейда. Используется, чтобы заметить смену
-- состава без сравнения по одному имени.
function auction:GetRaidKey()
    if not IsInRaid() then return "solo" end
    local names = {}
    for i = 1, self:GetRaidCount() do
        local name = GetRaidRosterInfo(i)
        if name then table.insert(names, name) end
    end
    table.sort(names)
    return table.concat(names, ",")
end

-- Реально ли этот клиент — мастер-лут, по данным самого клиента
-- (GetLootMethod/раид-ростер), а НЕ по сетевым заявлениям других
-- игроков. Так безопаснее: никто не может притвориться ЛМ, просто
-- разослав сообщение "LM" — этот статус нельзя подделать по сети,
-- только реально стать мастер-лутом в игре.
function auction:IsDeveloperMode()
    return self.db and self.db.general and self.db.general.devMode == true
end

function auction:IsLootMaster()
    -- Режим разработчика: разрешаем проверять ЛМ-сценарии без реального
    -- метода добычи master/рейда. В обычном режиме ничего не меняется.
    if self:IsDeveloperMode() then return true end
    local method, partyIndex, raidIndex = GetLootMethod()
    if method ~= "master" then return false end
    if raidIndex then
        local name = GetRaidRosterInfo(raidIndex)
        return name == UnitName("player")
    elseif partyIndex then
        -- В обычной группе (не рейде) GetLootMethod отдаёт partyIndex: 0 — мастер-лут
        -- это я, 1..4 — участник группы. Лидер группы мастер-лутом быть не обязан.
        return partyIndex == 0
    end
    return false
end

-- Прогревает клиентский кэш предметов (GetItemInfo) по всем боссам сразу,
-- чтобы к моменту открытия таблицы иконки/названия уже были готовы.
function auction:PrecacheItems()
    local queue = {}
    for boss, itemList in pairs(self.bosses) do
        for _, itemID in ipairs(itemList) do
            if not GetItemInfo(itemID) then queue[#queue + 1] = itemID end
        end
    end
    -- GetItemInfo в 3.3.5 НЕ запрашивает незнакомый предмет у сервера — для этого
    -- нужен тултип (SetHyperlink). Запрашиваем пачками, чтобы не слать сотню
    -- запросов разом.
    local idx = 1
    local function step()
        for _ = 1, 8 do
            local itemID = queue[idx]
            if not itemID then return end
            idx = idx + 1
            self:RequestItemInfo(itemID)
        end
        self:ScheduleTimer(step, 0.4)
    end
    if #queue > 0 then step() end
end

-- Запрос данных предмета у сервера через скрытый тултип (не чаще раза в 30 сек на предмет).
function auction:RequestItemInfo(itemID)
    if not itemID then return end
    self.itemRequestedAt = self.itemRequestedAt or {}
    local now = GetTime()
    if self.itemRequestedAt[itemID] and now - self.itemRequestedAt[itemID] < 30 then return end
    self.itemRequestedAt[itemID] = now
    if not self.itemScanTip then
        self.itemScanTip = CreateFrame("GameTooltip", "EPBAItemScanTip", UIParent, "GameTooltipTemplate")
    end
    self.itemScanTip:SetOwner(UIParent, "ANCHOR_NONE")
    pcall(self.itemScanTip.SetHyperlink, self.itemScanTip, "item:"..itemID)
    self.itemScanTip:Hide()
end

-- Загружает настройки при старте (MergeDefaults поверх сохранённых),
-- плюс чистка устаревших ключей и защита минимальных размеров окна. Вызывается один раз из events.lua при ADDON_LOADED.
-- Все сохраняемые данные лежат в ОДНОЙ SavedVariable — EPBossAuctionDB:
--   settings          настройки (auction.db)
--   bids, versions    ставки и версии данных
--   signups           явка ("хочу бить"/"хочу отдохнуть")
--   attendance, attendanceMeta   история посещаемости и метки удаления (модуль «Посещаемость»)
--   reserves          резерв предметов
--   lootLog           журнал выдач и начислений (вкладка "Статистика")
--   diag              хвост диагностики прошлой сессии
--   selectedBoss, selectedItem, bidsLocked, windowScale, minimapPos,
--   helpSeen, lastSeenVersion, updateNoticeVersion
--   dbVersion         версия схемы (для будущих миграций)
-- Старые отдельные переменные (EPBossAuctionSavedBids и др.) больше не
-- читаются: при переходе на 3.5.8 база осознанно начата заново.
auction.DB_VERSION = 1

function auction:GetDB()
    if type(EPBossAuctionDB) ~= "table" then
        EPBossAuctionDB = { dbVersion = self.DB_VERSION }
    end
    return EPBossAuctionDB
end

function auction:LoadSettings()
    self.db = self:MergeDefaults(self:GetDB().settings, self.defaults)
    -- минимальная ставка и коэффициент офф-спека раньше были настройками, теперь это константы
    self.db.general.minBid = nil
    self.db.general.offspecMultiplier = nil
    self.db.window.width = math.max(650, self.db.window.width or 650)
    self.db.window.height = math.max(605, self.db.window.height or 605)
    -- Старые поля кнопки миникарты (свободно плавающий квадрат, радиус от
    -- центра, размер/слои/тултип) больше не используются новой кнопкой в
    -- стиле LibDBIcon — вычищаем их из сохранённых настроек.
    self.db.minimap.radius = nil
    self.db.minimap.size = nil
    self.db.minimap.strata = nil
    self.db.minimap.tooltip = nil
    self.debug = self.db.general.debug
    self.windowScale = self.db.window.scale
    self.minimapButtonPosition = self.db.minimap.position
end

-- Кладёт auction.db в EPBossAuctionDB.settings (сама запись на диск — задача
-- клиента WoW при выходе, не этой функции).
function auction:SaveSettings()
    self:GetDB().settings = self.db
end

-- Отложенное сохранение с debounce: повторные вызовы за время задержки
-- (по умолчанию 1 сек) схлопываются в одно фактическое SaveData —
-- чтобы не писать в SavedVariables на каждую мелкую правку подряд.
function auction:RequestSaveData(delay)
    if self.HomeRefreshSoon then self:HomeRefreshSoon() end
    self.dataDirty = true

    if self.pendingSaveTimer then
        self:CancelTimer(self.pendingSaveTimer)
        self.pendingSaveTimer = nil
    end

    self.pendingSaveTimer = self:ScheduleTimer(function()
        self.pendingSaveTimer = nil
        if self.dataDirty then
            self:SaveData(true)
        end
    end, delay or 1)
end

-- Применяет текущие auction.db.* к уже созданным фреймам (масштаб/размер/
-- прозрачность/блокировку перетаскивания главного окна, видимость и
-- позицию кнопки миникарты). Вызывается после изменения настроек в
-- options.lua, чтобы не требовать перезахода.
function auction:ApplySettings()
    self.debug = self.db.general.debug
    self.windowScale = self.db.window.scale
    self.minimapButtonPosition = self.db.minimap.position
    if self.frame then
        self.frame:SetScale(self.db.window.scale)
        self.db.window.width = math.max(650, self.db.window.width or 650)
        self.db.window.height = math.max(605, self.db.window.height or 605)
        self.frame:SetSize(self.db.window.width, self.db.window.height)
        self.frame:SetAlpha(self.db.window.alpha)
        if self.db.window.locked then
            self.frame:SetMovable(false)
            self.frame:RegisterForDrag()
        else
            self.frame:SetMovable(true)
            self.frame:RegisterForDrag("LeftButton")
        end
    end
    -- Кнопка миникарты сама знает свою геометрию и настройки (minimap.lua).
    if self.UpdateMinimapButton then self:UpdateMinimapButton() end
    if self.selectedBoss then
        self:RequestRefresh()
    end
    if self.ApplyDeveloperMode then self:ApplyDeveloperMode() end
end

-- Режим разработчика — виртуальные ЛМ/офицер/EPGP для тестового сервера.
-- Флаги доступа (IsLootMaster/HasOfficerAccess) читают db каждый раз; этот
-- метод синхронизирует зависящие от них окна, кэши ЕП и виртуальную таблицу.
-- Вызывается из ApplySettings, поэтому срабатывает и при галочке, и при
-- «Сбросить настройки», и при загрузке с уже включённым режимом.
function auction:ApplyDeveloperMode()
    local enabled = self:IsDeveloperMode() and true or false
    if (self._devModeActive == true) == enabled then
        if enabled and self._loginComplete and not self.devOriginalData and self.ApplyDeveloperSamples then
            self:ApplyDeveloperSamples()
        end
        return
    end
    self._devModeActive = enabled
    self.devEPGPData = nil
    self:ClearPlayerEPCache()
    self.myEPNotFound = false

    if enabled then
        local mock = self.GetDevEPGP and self:GetDevEPGP() or nil
        local mockEP = 10000
        if mock then
            local ep = mock:GetEPGP(UnitName("player"))
            mockEP = tonumber(ep) or mockEP
        end
        self.myEP = mockEP
    else
        self.myEP = 0
    end

    if enabled then
        if self._loginComplete and self.ApplyDeveloperSamples then self:ApplyDeveloperSamples() end
    elseif self.ClearDeveloperSamples then
        self:ClearDeveloperSamples()
    end

    if self.UpdateMainTabs then self:UpdateMainTabs() end
    if self.UpdateLMButtonsState then self:UpdateLMButtonsState() end
    if self.UpdateLockCheckbox then self:UpdateLockCheckbox() end
    if self.UpdateEPDisplay then self:UpdateEPDisplay() end
    if self.fullyLoaded and self.UpdateMyEP then self:UpdateMyEP() end
    if self.RequestRefresh then self:RequestRefresh() end
    if self.HomeRefreshSoon then self:HomeRefreshSoon() end
    if self.attendancePanel and self.RefreshAttendance then self:RefreshAttendance() end
    if self.lootFrame and self.lootFrame:IsShown() and self.RefreshLootWindow then self:RefreshLootWindow() end
    if self.RefreshSettings and self.settingsPanel and self.settingsPanel:IsShown() then self:RefreshSettings() end

    if self.Say then
        if enabled then
            self:Say("Режим разработчика включён: виртуальные ЛМ/офицер/EPGP (10000 ЕП) и псевдоданные ставок, явки, посещаемости и статистики.")
        else
            self:Say("Режим разработчика выключен.")
        end
    end
end

-- Фактическая запись всех рабочих данных (ставки/версии/явка/позиция
-- окна/блокировка и т.д.) в EPBossAuctionDB. force
-- сейчас не используется внутри (проверка на dataDirty — на вызывающей
-- стороне, см. RequestSaveData/InitAutoSave), оставлен для читаемости.
function auction:SaveData(force)
    if self.pendingSaveTimer then
        self:CancelTimer(self.pendingSaveTimer)
        self.pendingSaveTimer = nil
    end

    self.db.window.scale = self.windowScale
    self.db.minimap.position = self.minimapButtonPosition
    local db = self:GetDB()
    db.dbVersion = self.DB_VERSION
    -- Пока включён режим разработчика, в active-state лежат псевдоставки/явка.
    -- В настоящий сохранённый профиль всегда пишем исходные данные, чтобы
    -- тестовые выборки не заменяли реальные и не переживали выключение режима.
    local devOrig = (self:IsDeveloperMode() and self.devOriginalData) or nil
    db.bids = devOrig and devOrig.bids or self.bids
    db.versions = nil   -- устаревший ключ (версии данных ставок убраны): стираем из SavedVariables
    db.signups = devOrig and devOrig.signups or self.signups
    db.reserves = self.reserves
    db.selectedBoss = devOrig and devOrig.selectedBoss or self.selectedBoss
    db.selectedItem = devOrig and devOrig.selectedItem or self.selectedItem
    db.windowScale = self.windowScale
    db.minimapPos = self.minimapButtonPosition
    db.bidsLocked = self.bidsLocked
    db.offspecMultiplier = nil   -- устаревший ключ
    self:Fire("SAVE_DATA", db)   -- модули пишут свои данные (attendance и др.); чужие ключи не трогаем
    self:SaveSettings()
    self.dataDirty = false
    self.lastSaveTime = GetTime()
end

-- Запускает фоновый автосейв раз в 10 сек (сохраняет, только если
-- self.dataDirty — есть несохранённые изменения).
function auction:InitAutoSave()
    if self.saveTimer then self:CancelTimer(self.saveTimer) end
    local function saveFunc()
        if auction.dataDirty then
            auction:SaveData(true)
        end
        auction.saveTimer = auction:ScheduleTimer(saveFunc, 10)
    end
    self.saveTimer = self:ScheduleTimer(saveFunc, 10)
end

-- Запоминает текущую позицию главного окна (точка привязки + смещение) в auction.db.window.
function auction:SaveWindowPosition()
    if not self.frame then return end
    local point, _, relativePoint, x, y = self.frame:GetPoint()
    self.db.window.point = point or "CENTER"
    self.db.window.relativePoint = relativePoint or self.db.window.point
    self.db.window.x = x or 0
    self.db.window.y = y or 0
end

-- Перед StartSizing("BOTTOMRIGHT") фиксируем верхний левый угол окна.
-- Пока окно ни разу не двигали, оно привязано к CENTER UIParent (или к
-- другой не-TOPLEFT точке); в этом случае WoW при первом же ресайзе резко
-- меняет размер/позицию. Переводим текущую геометрию в TOPLEFT->BOTTOMLEFT
-- UIParent; после StopMovingOrSizing сохраняем уже этот стабильный якорь.
function auction:NormalizeMainWindowAnchorForResize()
    local frame = self.frame
    if not frame then return end
    local point, relativeTo, relativePoint = frame:GetPoint()
    local stable = point == "TOPLEFT" and relativeTo == UIParent
        and (relativePoint == "TOPLEFT" or relativePoint == "BOTTOMLEFT")
    if stable then return end
    local left, top = frame:GetLeft(), frame:GetTop()
    if not left or not top then return end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

-- Возвращает ANCHOR_-константу для GameTooltip:SetOwner по настройке
-- db.table.tooltipAnchor (по умолчанию — у курсора).
function auction:GetTooltipAnchor()
    local anchor = self.db and self.db.table and self.db.table.tooltipAnchor or "CURSOR"
    if anchor == "CURSOR" then return "ANCHOR_CURSOR" end
    return "ANCHOR_" .. anchor
end

-- Устанавливает масштаб главного окна, зажимая между minScale/maxScale.
function auction:SetWindowScale(scale)
    scale = math.max(self.minScale, math.min(self.maxScale, scale))
    if self.frame then
        self.windowScale = scale
        self.db.window.scale = scale
        self.frame:SetScale(scale)
        -- масштаб могли поменять не из настроек (Ctrl+колесо, /epbazoom+) — обновляем подпись
        if self.settingsPanel and self.settingsPanel:IsShown() then self:RefreshSettings() end
    end
end

-- Сбрасывает «уже уведомили о перебитии» по таблице босса (bossName) или по всем боссам
-- (без аргумента). Вызывается при очистке таблицы ставок: после неё следующее перебитие
-- на этом предмете — новое событие и должно снова уведомить.
-- ВАЖНО: флаги НЕЛЬЗЯ сбрасывать по таймеру. Раньше раз в 5 минут флаги стирались, и первый же
-- SYNC по этому предмету (его шлёт ЛМ каждый раз, когда кто-то входит в игру или
-- перезагружает интерфейс) снова показывал уведомление о том же самом перебитии.
-- Нормальный сброс — в CheckIfOutbid, когда игрок снова лидирует или ставок не осталось.
function auction:ResetOutbidNotified(bossName)
    if not bossName then
        self.outbidNotified = {}
        self.outbidThrottle = {}
        return
    end
    local prefix = bossName..":"
    for key in pairs(self.outbidNotified) do
        if key:sub(1, #prefix) == prefix then self.outbidNotified[key] = nil end
    end
    for key in pairs(self.outbidThrottle) do
        if key:sub(1, #prefix) == prefix then self.outbidThrottle[key] = nil end
    end
end

-- Слэш-команда /epbazoom+: увеличить масштаб окна на один шаг.
function auction:ZoomIn()
    self:SetWindowScale(self.windowScale + self.scaleStep)
end

-- Слэш-команда /epbazoom-: уменьшить масштаб окна на один шаг.
function auction:ZoomOut()
    self:SetWindowScale(self.windowScale - self.scaleStep)
end

-- Слэш-команда /epbazoomreset: вернуть масштаб окна к 100%.
function auction:ResetZoom()
    self:SetWindowScale(1.0)
end

-- Слэш-команда /epbasave: сохранить прямо сейчас и написать об этом в чат.
function auction:ForceSave()
    self:SaveData()
    DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[EPBA]|r Данные сохранены")
end

-- ⚠ ЗАТЕНЕНА одноимённой функцией в ui.lua (грузится позже по .toc — та
-- версия и работает по факту). Тут код идентичен, так что поведения это
-- не меняет, но правки всё равно нужно делать в обеих копиях или удалить эту.
function auction:UpdateScrollFrameSize()
    if not self.frame or not self.scrollFrame then return end
    -- Сверху место под кнопки шапки («Меню», «★ Мои», закрыть) и
    -- неподвижный заголовок колонок; сам ScrollFrame начинается под ним.
    local headerH = self.TABLE_HEADER_HEIGHT or 24
    self.scrollFrame:SetPoint("TOPLEFT", self.leftPanel, "TOPRIGHT", 10, self.LEFT_PANEL_MARGIN - 45 - headerH)
    self.scrollFrame:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -16, 16)
    if self.scrollBG then
        -- Фон таблицы поднимается на высоту шапки и остаётся под ней.
        self.scrollBG:SetPoint("TOPLEFT", self.scrollFrame, "TOPLEFT", -2, 2 + headerH)
        self.scrollBG:SetPoint("BOTTOMRIGHT", self.scrollFrame, "BOTTOMRIGHT", 2, -2)
    end
    if self.UpdateTableHeader then self:UpdateTableHeader() end
end

-- Отложенная (0.1 сек) перерисовка таблицы предметов с debounce — несколько
-- быстрых изменений подряд (например, серия входящих SYNC) схлопываются в
-- один вызов RefreshTable вместо перерисовки на каждое.
function auction:RequestRefresh()
    if self.HomeRefreshSoon then self:HomeRefreshSoon() end
    if self.refreshTimer then
        self:CancelTimer(self.refreshTimer)
        self.refreshTimer = nil
    end

    self.refreshPending = true
    self.refreshTimer = self:ScheduleTimer(function()
        self.refreshTimer = nil
        self.refreshPending = false
        if self.frame and self.frame:IsShown() and self.selectedBoss then
            self:RefreshTable()
        end
    end, 0.1)
end

-- auction:OpenOptions (открыть вкладку «Настройки») — в options.lua.
