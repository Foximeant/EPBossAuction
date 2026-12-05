-- Дымовой тест порта на клиент 5.4.8: загружает все файлы аддона в порядке .toc поверх
-- заглушек WoW API (Lua 5.1) и проверяет то, что поменялось в 5.0.4: состав группы,
-- права лидера/помощника, кандидатов мастер-лута по слотам, события и префикс аддон-сообщений.
-- Запуск из корня репозитория:  lua5.1 EPBossAuction/tests/smoke_548.lua
-- Это не замена проверки в игре: UI здесь — пустые заглушки.

local DIR = "EPBossAuction/"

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
    roster = {}, slots = {}, candidates = {},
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
_G.DEFAULT_CHAT_FRAME = newFrame()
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
_G.geterrorhandler = function() return function() end end
_G.seterrorhandler = function() end
_G.debugprofilestop = function() return os.clock() * 1000 end
_G.RegisterAddonMessagePrefix = function(p) prefixes[p] = true return true end
_G.SendAddonMessage = function() end
_G.SendChatMessage = function() end
_G.IsInGuild = function() return false end
_G.CanEditOfficerNote = function() return false end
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

-- ---------- загрузка файлов в порядке .toc ----------
local order = {}
for line in io.lines(DIR .. "EPBossAuction.toc") do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then order[#order + 1] = line end
end
-- В .toc имена могут отличаться регистром от файлов (ui.lua / UI.lua): Windows и клиент WoW
-- этого не замечают, Linux замечает, поэтому ищем файл без учёта регистра.
local actual = {}
local ls = io.popen('ls "' .. DIR .. '"')
for name in ls:lines() do actual[name:lower()] = name end
ls:close()
EPBossAuction = nil
for _, file in ipairs(order) do
    local chunk, err = loadfile(DIR .. (actual[file:lower()] or file))
    assert(chunk, "не компилируется "..file..": "..tostring(err))
    local ok, e = pcall(chunk, "EPBossAuction", {})
    assert(ok, "ошибка при загрузке "..file..": "..tostring(e))
end
local auction = EPBossAuction
assert(type(auction) == "table", "таблица EPBossAuction не создана")

-- настройки читаются в игре по ADDON_LOADED (events.lua); здесь вызываем то же вручную
auction:LoadSettings()

-- ---------- проверки ----------
local function check(cond, msg) if not cond then error("FAILED: "..msg, 2) end end
local function reset()
    S.inRaid, S.inGroup, S.nGroup, S.nSub = false, false, 0, 0
    S.leader, S.assistant, S.lootMethod, S.raidIndex = false, false, "freeforall", nil
    S.roster, S.slots, S.candidates = {}, {}, {}
    for i = #given, 1, -1 do given[i] = nil end
end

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

-- 3. кэш классов: рейд и группа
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
auction.fullyLoaded = true
auction:LootOnOpened()
check(#auction.lootEntries == 2, "в окне добычи две записи, а их "..#auction.lootEntries)
check(auction.lootCandidates[1] and auction.lootCandidates[1].Bob == 2, "слот 1: Bob = 2")
check(auction.lootCandidates[2] and auction.lootCandidates[2].Bob == nil, "слот 2: Bob не кандидат")
check(auction.lootCandidates[2].Me == 3, "слот 2: Me = 3")
local e2
for _, e in ipairs(auction.lootEntries) do if e.slot == 2 then e2 = e end end
check(e2, "запись слота 2")
auction:LootGive(e2, "Me", true)
check(#given == 1 and given[1].slot == 2 and given[1].index == 3, "GiveMasterLoot(2, 3), а было "..(given[1] and (given[1].slot..","..given[1].index) or "ничего"))
auction:LootGive(e2, "Bob")
local e1
for _, e in ipairs(auction.lootEntries) do if e.slot == 1 then e1 = e end end
auction:LootGive(e1, "Bob")
check(given[#given].slot == 1 and given[#given].index == 2, "слот 1: Bob получает по индексу 2")

-- 5. события и префикс
check(registered.GROUP_ROSTER_UPDATE, "GROUP_ROSTER_UPDATE зарегистрировано")
check(registered.PARTY_LOOT_METHOD_CHANGED, "PARTY_LOOT_METHOD_CHANGED зарегистрировано")
check(not registered.RAID_ROSTER_UPDATE, "RAID_ROSTER_UPDATE удалено в 5.0.4")
check(not registered.PARTY_MEMBERS_CHANGED, "PARTY_MEMBERS_CHANGED удалено в 5.0.4")
check(prefixes[auction.prefix], "префикс аддон-сообщений зарегистрирован")

-- 6. посещаемость: монах через сериализацию
local rec = { t = os.time(), boss = next(auction.bosses), players = { ["Лао"] = "MONK", ["Вася"] = "WARRIOR" }, rested = {} }
rec.instance = auction.bossToInstance[rec.boss]
local str = auction:SerializeAttendanceRecord(rec)
local back = auction:DeserializeAttendanceRecord(str)
check(back and back.players["Лао"] == "MONK", "MONK переживает сериализацию")
check(back.players["Вася"] == "WARRIOR", "WARRIOR переживает сериализацию")

-- 7. BiS: монах и четыре специализации друида
check(auction:BisClass("MONK") and #auction:BisClass("MONK").specs == 3, "в BiS есть монах с тремя специализациями")
check(auction:BisSpecCount("DRUID") == 4 and auction:BisSpecCount("WARRIOR") == 3, "у друида 4 специализации, у воина 3")
check(#auction.bisClasses == 11, "в BiS 11 классов")

print("EPBossAuction 5.4.8 smoke tests passed.")
