-- Дымовой тест клиента 5.4.8 и разбиения на модули. Загружает ядро и модули по их .toc поверх
-- заглушек WoW API (Lua 5.1) в разных сочетаниях и проверяет:
--   * порт 5.0.4: состав группы, лидер/помощник, кандидаты мастер-лута по слотам, события, префикс;
--   * ядро работает без модулей, каждый модуль работает с одним ядром (без других модулей);
--   * реестр модулей и вкладок: порядок, права доступа, поздняя регистрация, несовместимое API;
--   * данные модулей не пропадают при сохранении ядра без модуля.
-- Запуск из корня репозитория:  lua5.1 tests/smoke_548.lua
-- Это не замена проверки в игре: UI здесь — пустые заглушки.

local ROOT = ""   -- корень репозитория: папки EPBossAuction, EPBossAuction_Attendance, ...

-- ---------- заглушки ----------
local dummy
dummy = setmetatable({}, {
    __index = function() return dummy end,
    __call = function() return dummy end,
})
local registered = {}          -- события, зарегистрированные на любых фреймах
local prefixes = {}            -- зарегистрированные префиксы аддон-сообщений
local given = {}               -- вызовы GiveMasterLoot
local S = {                    -- управляемое состояние «клиента»
    inRaid = false, inGroup = false, nGroup = 0, nSub = 0,
    leader = false, assistant = false,
    lootMethod = "freeforall", raidIndex = nil,
    roster = {}, slots = {}, candidates = {}, officer = true,
}

local function newFrame()
    local f = setmetatable({}, { __index = function(t, k)
        if k == "RegisterEvent" then return function(_, e) registered[e] = true end end
        if k == "GetName" then return function() return nil end end
        if k == "IsShown" or k == "IsVisible" then return function() return false end end
        if k == "GetWidth" or k == "GetHeight" then return function() return 100 end end
        return function() return dummy end
    end })
    return f
end

local env = {}
setmetatable(_G, { __index = function(_, k)
    if k:match("^%u") then return dummy end
    return nil
end })

_G.CreateFrame = function() return newFrame() end
_G.UIParent = newFrame()
local chat = {}
_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = tostring(m) end }
_G.GameTooltip = newFrame()
_G.SlashCmdList = {}
_G.StaticPopupDialogs = {}
_G.UISpecialFrames = {}
_G.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })
_G.CLASS_ICON_TCOORDS = setmetatable({}, { __index = function() return { 0, 1, 0, 1 } end })
_G.MAX_RAID_MEMBERS = 40
_G.GetTime = function() return os.clock() end
_G.GetAddOnMetadata = function() return "0.0.0-test" end
_G.GetLocale = function() return "ruRU" end
_G.GetRealmName = function() return "Test" end
_G.GetBuildInfo = function() return "5.4.8", "18414", "Jan 1 2000", 50400 end
_G.hooksecurefunc = function() end
_G.debugstack = function() return "" end
local errors = {}
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) end end
_G.seterrorhandler = function() end
_G.debugprofilestop = function() return os.clock() * 1000 end
_G.RegisterAddonMessagePrefix = function(p) prefixes[p] = true return true end
_G.SendAddonMessage = function() end
_G.SendChatMessage = function() end
_G.IsInGuild = function() return true end
_G.CanEditOfficerNote = function() return S.officer end
_G.GetAddOnInfo = function() return nil end
_G.InCombatLockdown = function() return false end
_G.UnitAffectingCombat = function() return false end
_G.UnitName = function(u) if u == "player" then return "Me" end return nil end
_G.UnitClass = function() return "Воин", "WARRIOR" end
_G.UnitLevel = function() return 90 end
_G.GetNumAddOns = function() return 0 end
_G.IsAddOnLoaded = function() return false end
_G.GetNetStats = function() return 0, 0, 0, 0 end
_G.GetFramerate = function() return 60 end
_G.GetItemInfo = function() return nil end
_G.GetItemIcon = function() return "Interface\\Icons\\INV_Misc_QuestionMark" end
_G.GetLootThreshold = function() return 2 end
_G.GetMoney = function() return 0 end

-- группа (5.4.8)
_G.IsInRaid = function() return S.inRaid end
_G.IsInGroup = function() return S.inGroup end
_G.GetNumGroupMembers = function() return S.nGroup end
_G.GetNumSubgroupMembers = function() return S.nSub end
_G.UnitIsGroupLeader = function() return S.leader end
_G.UnitIsGroupAssistant = function() return S.assistant end
_G.GetRaidRosterInfo = function(i) local r = S.roster[i]; if r then return r.name, 0, 1, 90, "Воин", r.class or "WARRIOR" end end
-- лут (5.4.8)
_G.GetLootMethod = function() return S.lootMethod, 0, S.raidIndex end
_G.GetNumLootItems = function() return #S.slots end
_G.LootSlotHasItem = function(slot) return S.slots[slot] ~= nil end
_G.GetLootSlotLink = function(slot) local id = S.slots[slot]; return id and ("|cffa335ee|Hitem:"..id..":0:0:0:0:0:0:0:0:0|h[Предмет "..id.."]|h|r") end
_G.GetLootSlotInfo = function(slot) local id = S.slots[slot]; return "icon", "Предмет "..tostring(id), 1, 4, false end
_G.GetMasterLootCandidate = function(slot, i)
    local c = S.candidates[slot]
    return c and c[i] or nil
end
_G.GiveMasterLoot = function(slot, idx) given[#given + 1] = { slot = slot, index = idx } end

-- служебные глобалы WoW поверх стандартной библиотеки
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
_G.tinsert, _G.tremove = table.insert, table.remove
_G.format, _G.floor, _G.ceil, _G.abs, _G.max, _G.min = string.format, math.floor, math.ceil, math.abs, math.max, math.min
_G.mod = math.fmod
_G.gsub, _G.strfind, _G.strsub, _G.strlen = string.gsub, string.find, string.sub, string.len
_G.strlower, _G.strupper, _G.strbyte, _G.strchar, _G.strmatch = string.lower, string.upper, string.byte, string.char, string.match
_G.strjoin = function(sep, ...) return table.concat({ ... }, sep) end
_G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
_G.strsplit = function(sep, s, limit)
    local out, pos = {}, 1
    while true do
        local i = s:find(sep, pos, true)
        if not i or (limit and #out >= limit - 1) then out[#out + 1] = s:sub(pos) break end
        out[#out + 1] = s:sub(pos, i - 1); pos = i + #sep
    end
    return unpack(out)
end
_G.date, _G.time = os.date, os.time
_G.bit = _G.bit or { band = function(a, b) return a % (b + 1) end, bor = function(a, b) return a + b end }


-- ---------- загрузка аддонов по .toc ----------
local function loadAddon(folder)
    local order = {}
    for line in io.lines(ROOT .. folder .. "/" .. folder .. ".toc") do
        line = line:gsub("\r", ""):gsub("\\", "/")
        if line ~= "" and not line:match("^#") then order[#order + 1] = line end
    end
    -- В .toc имена могут отличаться регистром от файлов (ui.lua / UI.lua): Windows и клиент WoW
    -- этого не замечают, Linux замечает, поэтому ищем файл без учёта регистра.
    local actual = {}
    local ls = io.popen('ls "' .. ROOT .. folder .. '"')
    for name in ls:lines() do actual[name:lower()] = name end
    ls:close()
    for _, file in ipairs(order) do
        local chunk, err = loadfile(ROOT .. folder .. "/" .. (actual[file:lower()] or file))
        assert(chunk, "не компилируется " .. folder .. "/" .. file .. ": " .. tostring(err))
        local ok, e = pcall(chunk, folder, {})
        assert(ok, "ошибка при загрузке " .. folder .. "/" .. file .. ": " .. tostring(e))
    end
end

local MODULES = { "Attendance", "Stats", "Reserve", "BiS", "Games" }
local function check(cond, msg) if not cond then error("FAILED: " .. msg, 2) end end

local function reset()
    S.inRaid, S.inGroup, S.nGroup, S.nSub = false, false, 0, 0
    S.leader, S.assistant, S.lootMethod, S.raidIndex = false, false, "freeforall", nil
    S.roster, S.slots, S.candidates, S.officer = {}, {}, {}, true
    for i = #given, 1, -1 do given[i] = nil end
end

-- Чистый «клиент»: ядро + выбранные модули. Порядок как в игре: ядро грузится и по ADDON_LOADED
-- читает настройки, создаёт окно и вкладки; модули (отдельные аддоны) грузятся после.
local function boot(modules, beforeBoot)
    EPBossAuction = nil
    registered, prefixes = {}, {}
    for k in pairs(registered) do registered[k] = nil end
    for i = #errors, 1, -1 do errors[i] = nil end
    for i = #chat, 1, -1 do chat[i] = nil end
    reset()
    loadAddon("EPBossAuction")
    local auction = EPBossAuction
    assert(type(auction) == "table", "таблица EPBossAuction не создана")
    if beforeBoot then beforeBoot(auction) end
    rawset(_G, "EPBossAuctionDB", {})   -- иначе заглушка «любой заглавный глобал» подсунет вместо базы пустышку
    auction:LoadSettings()
    auction.fullyLoaded = true
    auction:FlushModules()
    auction.frame, auction.leftPanel, auction.scrollFrame, auction.scrollBG = newFrame(), newFrame(), newFrame(), newFrame()
    auction:CreateTabs(auction.frame)
    for _, m in ipairs(modules or {}) do loadAddon("EPBossAuction_" .. m) end
    return auction
end

local function noErrors(where)
    check(#errors == 0, where .. ": ошибки обработчиков: " .. table.concat(errors, " | "))
end

-- ======================================================
-- Сценарий A: только ядро
-- ======================================================
do
    local auction = boot({})
    noErrors("ядро")
    for _, key in ipairs({ "home", "bids", "settings", "favorites" }) do
        check(auction.tabDefs[key], "вкладка ядра: " .. key)
        check(auction.mainTabs[key], "кнопка вкладки ядра: " .. key)
    end
    check(auction.activeTab == "home", "после входа открывается «Главная»")
    for _, key in ipairs({ "attendance", "reserve", "stats", "bis", "games" }) do
        check(not auction.tabDefs[key], "без модулей нет вкладки " .. key)
    end
    auction:ShowMainTab("games")
    check(auction.activeTab == "home", "неизвестная вкладка заменяется на «Главную»")
    auction:ShowMainTab("favorites")
    check(auction.activeTab == "favorites", "вкладка избранного открывается")

    -- 1. состав группы
    reset()
    check(auction:GetRaidCount() == 0 and auction:GetPartyCount() == 0, "соло: 0 и 0")
    S.inGroup, S.nGroup, S.nSub = true, 5, 4
    check(auction:GetRaidCount() == 0, "группа из 5: рейда нет")
    check(auction:GetPartyCount() == 4, "группа из 5: четверо других игроков")
    S.inRaid, S.nGroup, S.nSub = true, 25, 4
    check(auction:GetRaidCount() == 25, "рейд на 25")
    check(auction:GetPartyCount() == 0, "в рейде обычной группы нет")

    -- 2. лидер / помощник
    S.leader, S.assistant = true, false
    check(auction:IsRaidLeaderOrAssistant() == true, "лидер (UnitIsGroupAssistant у лидера false)")
    S.leader, S.assistant = false, true
    check(auction:IsRaidLeaderOrAssistant() == true, "помощник")
    S.leader, S.assistant = false, false
    check(auction:IsRaidLeaderOrAssistant() == false, "рядовой участник")

    -- 3. кэш классов
    reset()
    S.inRaid, S.inGroup, S.nGroup = true, true, 2
    S.roster = { { name = "Me", class = "WARRIOR" }, { name = "Лао", class = "MONK" } }
    auction:CacheRaidClasses()
    check(auction.playerClassCache["Лао"] == "MONK", "монах в кэше классов рейда")

    -- 4. кандидаты мастер-лута по слотам и выдача
    reset()
    S.inRaid, S.inGroup, S.nGroup = true, true, 3
    S.roster = { { name = "Alice" }, { name = "Bob" }, { name = "Me" } }
    S.lootMethod, S.raidIndex = "master", 3
    S.slots = { 111, 222 }
    S.candidates = {
        [1] = { "Alice", "Bob", "Me" },                       -- слот 1: Bob = индекс 2
        [2] = { [1] = "Alice", [3] = "Me" },                   -- слот 2: Bob не может получить; Me = индекс 3
    }
    check(auction:IsLootMaster() == true, "я ЛМ (raidIndex -> имя из GetRaidRosterInfo)")
    auction:LootOnOpened()
    check(#auction.lootEntries == 2, "в окне добычи две записи, а их " .. #auction.lootEntries)
    check(auction.lootCandidates[1] and auction.lootCandidates[1].Bob == 2, "слот 1: Bob = 2")
    check(auction.lootCandidates[2] and auction.lootCandidates[2].Bob == nil, "слот 2: Bob не кандидат")
    check(auction.lootCandidates[2].Me == 3, "слот 2: Me = 3")
    local e1, e2
    for _, e in ipairs(auction.lootEntries) do if e.slot == 1 then e1 = e elseif e.slot == 2 then e2 = e end end
    check(e1 and e2, "записи обоих слотов")
    auction:LootGive(e2, "Me", true)
    check(#given == 1 and given[1].slot == 2 and given[1].index == 3, "GiveMasterLoot(2, 3)")
    auction:LootGive(e1, "Bob")
    check(given[#given].slot == 1 and given[#given].index == 2, "слот 1: Bob получает по индексу 2")
    noErrors("лут")

    -- 5. события и префикс
    check(registered.GROUP_ROSTER_UPDATE, "GROUP_ROSTER_UPDATE зарегистрировано")
    check(registered.PARTY_LOOT_METHOD_CHANGED, "PARTY_LOOT_METHOD_CHANGED зарегистрировано")
    check(not registered.RAID_ROSTER_UPDATE, "RAID_ROSTER_UPDATE удалено в 5.0.4")
    check(not registered.PARTY_MEMBERS_CHANGED, "PARTY_MEMBERS_CHANGED удалено в 5.0.4")
    check(prefixes[auction.prefix], "префикс аддон-сообщений зарегистрирован")

    -- 6. журнал выдач ведётся и без модуля «Статистика»
    reset()
    auction:StatsAddRecord({ kind = "mass", t = os.time(), boss = "x", amount = 5, n = 3 })
    check(#auction:GetLootLog() == 1, "журнал выдач пишется ядром")

    -- 7. данные модулей не теряются, когда модуля нет; подсказка о модулях — один раз
    local db = auction:GetDB()
    local sentinel = { { t = 1 } }
    db.attendance = sentinel
    auction.dataDirty = true
    auction:SaveData()
    check(db.attendance == sentinel, "SaveData ядра не трогает данные посещаемости")
    for i = #chat, 1, -1 do chat[i] = nil end
    auction:CheckModuleNotice()
    local joined = table.concat(chat, "\n")
    check(joined:find("Посещаемость", 1, true), "подсказка называет модуль «Посещаемость»")
    check(joined:find("Статистика", 1, true), "подсказка называет «Статистику» (есть журнал)")
    local before = #chat
    auction:CheckModuleNotice()
    check(#chat == before, "подсказка о модулях показывается один раз")
    noErrors("ядро (конец)")
end

-- ======================================================
-- Сценарий B: ядро + все модули
-- ======================================================
do
    local auction = boot(MODULES)
    noErrors("все модули")
    for key, p in pairs(auction.moduleProblems) do error("FAILED: модуль " .. key .. " не запустился: " .. p) end
    for _, key in ipairs({ "attendance", "stats", "reserve", "bis", "games" }) do
        check(auction:IsModuleLoaded(key), "модуль загружен: " .. key)
        check(auction.tabDefs[key] and auction.mainTabs[key], "вкладка модуля: " .. key)
    end
    check(not auction.tabDefs.attendance.public and auction.tabDefs.bis.public and auction.tabDefs.games.public,
        "доступ: Посещаемость офицерам, BiS и мини-игры всем")

    S.officer = true
    auction:ShowMainTab("attendance")
    check(auction.activeTab == "attendance", "офицер открывает Посещаемость")
    S.officer = false
    auction:ShowMainTab("attendance")
    check(auction.activeTab == "home", "без доступа вкладка Посещаемости не открывается")
    auction:ShowMainTab("games")
    check(auction.activeTab == "games", "мини-игры доступны всем")
    check(auction.games.chess and auction.games.chess.panel, "шахматы зарегистрированы в мини-играх")
    auction:OpenGame("chess")
    check(auction.activeTab == "games", "OpenGame открывает вкладку мини-игр")
    auction:ShowGameLobby()
    check(not auction:RegisterModule("chess", { api = auction.MODULE_API, title = "Шахматы" }),
        "старый модуль шахмат не подключается")
    S.officer = true

    -- сохранение: данные посещаемости берутся из модуля
    auction.attendance[#auction.attendance + 1] = { t = 2 }
    auction.dataDirty = true
    auction:SaveData()
    check(auction:GetDB().attendance == auction.attendance, "SaveData пишет данные модуля посещаемости")

    -- монах через сериализацию посещаемости
    local rec = { t = os.time(), boss = next(auction.bosses), players = { ["Лао"] = "MONK", ["Вася"] = "WARRIOR" }, rested = {} }
    rec.instance = auction.bossToInstance[rec.boss]
    local back = auction:DeserializeAttendanceRecord(auction:SerializeAttendanceRecord(rec))
    check(back and back.players["Лао"] == "MONK" and back.players["Вася"] == "WARRIOR", "MONK и WARRIOR переживают сериализацию")

    -- BiS: монах и четыре специализации друида
    check(auction:BisClass("MONK") and #auction:BisClass("MONK").specs == 3, "в BiS есть монах с тремя специализациями")
    check(auction:BisSpecCount("DRUID") == 4 and auction:BisSpecCount("WARRIOR") == 3, "у друида 4 специализации, у воина 3")
    check(#auction.bisClasses == 11, "в BiS 11 классов")

    -- события ядра доходят до модулей
    auction:Fire("LOOTLOG_CHANGED")
    auction:Fire("WINDOW_RESIZED")
    auction:Fire("COMBAT_START")
    auction:Fire("COMBAT_END")
    auction:Fire("PLAYER_LOGOUT")
    noErrors("события ядра -> модули")

    -- повторная регистрация и несовместимое API
    check(auction:RegisterModule("attendance", { api = auction.MODULE_API }) == false, "второй раз тот же модуль не регистрируется")
    check(auction:RegisterModule("future", { api = auction.MODULE_API + 1, title = "Будущий" }) == false, "модуль с другим API отклонён")
    check(auction.moduleProblems.future, "причина отказа сохранена для окна «Модули»")
    local joined = table.concat(chat, "\n")
    check(joined:find("обновите", 1, true), "игрок видит, что обновить")
    -- модуль, упавший в onLoad, не роняет остальных
    check(auction:RegisterModule("broken", { api = auction.MODULE_API, title = "Сломанный", onLoad = function() error("boom") end }) == false, "упавший onLoad: модуль не запущен")
    check(auction.moduleProblems.broken and auction.moduleProblems.broken:find("boom", 1, true), "причина падения видна")
    -- окно «Модули» строится
    auction:ShowModulesWindow()
    check(auction.modulesFrame, "окно «Модули» создано")
    noErrors("все модули (конец)")
end

-- ======================================================
-- Сценарий C: каждый модуль только с ядром (модули не зависят друг от друга)
-- ======================================================
for _, m in ipairs(MODULES) do
    local auction = boot({ m })
    noErrors("только " .. m)
    local key = m:lower()
    check(auction:IsModuleLoaded(key), "только ядро + " .. m .. ": модуль загружен (" .. tostring(auction.moduleProblems[key]) .. ")")
    check(auction.tabDefs[key] and auction.mainTabs[key], "только ядро + " .. m .. ": вкладка создана")
    S.officer = true
    auction:ShowMainTab(key)
    check(auction.activeTab == key, "только ядро + " .. m .. ": вкладка открывается")
    auction:Fire("LOOTLOG_CHANGED"); auction:Fire("WINDOW_RESIZED"); auction:Fire("PLAYER_LOGOUT")
    auction.dataDirty = true
    auction:SaveData()
    noErrors("только " .. m .. " (события и сохранение)")
end

-- ======================================================
-- Сценарий D: модуль зарегистрирован раньше, чем ядро загрузило данные
-- ======================================================
do
    local flag = { loaded = false }
    local auction = boot({}, function(a)
        a:RegisterModule("early", { api = a.MODULE_API, title = "Ранний", onLoad = function() flag.loaded = true end })
        check(not a:IsModuleLoaded("early") and not flag.loaded, "до загрузки данных модуль ждёт")
    end)
    check(auction:IsModuleLoaded("early") and flag.loaded, "после FlushModules модуль запущен")
    noErrors("ранний модуль")
end

-- ======================================================
-- Сценарий E: сеть без версий данных — ЛМ всегда источник истины
-- ======================================================
do
    local auction = boot({})
    local boss, itemID
    for name, list in pairs(auction.bosses) do
        if #list > 0 then boss, itemID = name, list[1] break end
    end
    check(boss and itemID, "в данных есть босс с предметом")
    local ref = auction:GetBossRef(boss)

    -- версий данных в коде больше нет
    for _, name in ipairs({ "Handle_CHECK_VERSION", "Handle_VERSIONS", "GetDataVersion", "IncrementDataVersion",
                            "GetLastVersion", "SetLastVersion", "NormalizeVersionTable", "ResetVersionsForNewLM" }) do
        check(auction[name] == nil, "версионирование убрано: " .. name)
    end
    check(auction.dataVersions == nil and auction.lastVersions == nil, "таблиц версий нет")

    -- отправка (ЛМ): третье поле SYNC2 всегда 0, влезают крупнейшие ставки
    local bids = { { player = "Alice", amount = 300, isOffspec = true }, { player = "Bob", amount = 500 } }
    local msg, sent = auction:BuildSyncMessage(boss, itemID, bids)
    check(msg == "SYNC2;" .. ref .. ";" .. itemID .. ";0;Bob:500,Alice:300*" and sent == 2, "формат SYNC2: " .. msg)

    -- приём (клиент): только от текущего ЛМ и всегда с заменой, что бы ни стояло в поле «версия»
    S.lootMethod, S.raidIndex = "freeforall", nil
    auction.lastLM = "Lead"
    auction:HandleMessage("SYNC2;" .. ref .. ";" .. itemID .. ";0;Bob:500,Cat:300*", "Lead")
    local got = auction.bids[boss] and auction.bids[boss][itemID]
    check(got and #got == 2 and got[1].player == "Bob" and got[2].isOffspec == true, "SYNC2 от ЛМ применён")
    auction:HandleMessage("SYNC2;" .. ref .. ";" .. itemID .. ";9999;Dan:10", "Lead")
    check(#auction.bids[boss][itemID] == 1 and auction.bids[boss][itemID][1].player == "Dan", "большое «старое» поле версии не мешает")
    auction:HandleMessage("SYNC2;" .. ref .. ";" .. itemID .. ";1;Eve:20", "Lead")
    check(#auction.bids[boss][itemID] == 1 and auction.bids[boss][itemID][1].player == "Eve", "меньшее поле версии тоже принимается")
    auction:HandleMessage("SYNC2;" .. ref .. ";" .. itemID .. ";0;Mallory:999", "Mallory")
    check(auction.bids[boss][itemID][1].player == "Eve", "SYNC не от ЛМ игнорируется")
    auction:HandleMessage("SYNC2;" .. ref .. ";" .. itemID .. ";0;", "Lead")
    check(#auction.bids[boss][itemID] == 0, "пустой SYNC от ЛМ очищает предмет")

    -- ЛМ (локально) своим SYNC не перезаписывается
    S.inRaid, S.inGroup, S.nGroup = true, true, 1
    S.roster = { { name = "Me" } }
    S.lootMethod, S.raidIndex = "master", 1
    auction.bids[boss][itemID] = { { player = "Me", amount = 100 } }
    auction:HandleMessage("SYNC2;" .. ref .. ";" .. itemID .. ";0;Eve:20", "Lead")
    check(auction.bids[boss][itemID][1].player == "Me", "ЛМ не принимает чужой SYNC")

    -- в SavedVariables устаревший ключ versions стирается
    auction:GetDB().versions = { [boss .. ":" .. itemID] = 7 }
    auction.dataDirty = true
    auction:SaveData()
    check(auction:GetDB().versions == nil, "db.versions стирается при сохранении")

    -- выход из группы: чужие ставки (кэш данных ЛМ) сбрасываются, lastLM забыт
    reset()
    auction.lastLM = "Lead"
    auction.bids[boss][itemID] = { { player = "Bob", amount = 50 } }
    auction:ResetOnGroupExit()
    check(auction.lastLM == nil and next(auction.bids) == nil, "выход из группы сбрасывает данные чужого ЛМ")
    auction.lastLM = "Me"
    auction.bids[boss] = { [itemID] = { { player = "Me", amount = 50 } } }
    auction:ResetOnGroupExit()
    check(auction.lastLM == nil and auction.bids[boss][itemID][1].amount == 50, "свои данные ЛМ при выходе из группы не теряются")
    noErrors("сеть без версий")
end

-- ======================================================
-- Сценарий F: окно добычи не сжимается после списания ЕП
-- ======================================================
do
    local auction = boot({})
    -- 4 предмета: окно резервирует полную высоту трёх видимых слотов,
    -- а не сумму фактических высот (после списания они становятся DONE_ROW_H).
    check(auction:GetLootWindowHeight(4, false) == 508, "окно добычи: 4 предмета — полная высота трёх строк")
    check(auction:GetLootWindowHeight(3, false) == 508, "окно добычи: 3 предмета — та же полная высота")
    check(auction:GetLootWindowHeight(2, false) == 362, "окно добычи: 2 предмета — два полных слота")
    check(auction:GetLootWindowHeight(1, false) == 216, "окно добычи: 1 предмет — один полный слот")
    check(auction:GetLootWindowHeight(4, true) == 616, "окно добычи: открытые инструменты добавляют свою высоту")
    noErrors("высота окна добычи")
end

print("EPBossAuction 5.4.8 / modules smoke tests passed.")
