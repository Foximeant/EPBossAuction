local auction = EPBossAuction

-- ============================================================
-- devsamples.lua — псевдоданные «Режима разработчика»
-- ============================================================
-- Строит правдоподобные ставки, явку, посещаемость и журнал статистики на
-- основе реальных боссов/предметов аддона. Данные живут только в памяти:
-- при выключении режима исходные таблицы возвращаются, а SaveData пишет в
-- EPBossAuctionDB настоящие (сохранённые до включения) данные, не выборку.
-- ============================================================

local SAMPLE_PLAYERS = {
    { "Аэлина", "MAGE" },
    { "Бьорн", "WARRIOR" },
    { "Тэсса", "PRIEST" },
    { "Кайрос", "ROGUE" },
    { "Морвейн", "WARLOCK" },
    { "Лирия", "DRUID" },
    { "Гром", "PALADIN" },
    { "Нэйт", "HUNTER" },
    { "Солант", "SHAMAN" },
}

local function PickBosses(self)
    local picked, seen = {}, {}
    local function Add(boss)
        if not boss or seen[boss] then return end
        local items = self.bosses and self.bosses[boss]
        if items and #items >= 3 then
            seen[boss] = true
            picked[#picked + 1] = { boss = boss, items = items }
        end
    end
    Add(self.selectedBoss)
    for _, boss in ipairs(self.bossOrder or {}) do
        if #picked >= 3 then break end
        Add(boss)
    end
    if #picked == 0 then
        for boss in pairs(self.bosses or {}) do
            if #picked >= 3 then break end
            Add(boss)
        end
    end
    return picked
end

local function BuildNames(self)
    local names, classes = {}, {}
    local me = UnitName("player") or "Игрок"
    local _, meClass = UnitClass("player")
    names[1] = me
    classes[me] = meClass or "WARRIOR"
    for _, pair in ipairs(SAMPLE_PLAYERS) do
        local name, class = pair[1], pair[2]
        if name ~= me and not classes[name] then
            names[#names + 1] = name
            classes[name] = class
        end
    end
    return names, classes
end

local function BuildBidsAndSignups(self, picked, names, me)
    local bids, signups = {}, {}
    for bi, p in ipairs(picked) do
        local bossBids = {}
        local function AddBid(list, name, amount, offspec)
            if not name or name == "" then return end
            for _, b in ipairs(list) do
                if b.player == name then return end
            end
            list[#list + 1] = { player = name, amount = math.max(1, math.floor(amount)), isOffspec = offspec and true or false }
        end
        local function Other(k)
            local count = #names - 1
            if count <= 0 then return nil end
            local idx = ((bi * 3 + k * 2 + 1) % count) + 2
            return names[idx]
        end
        for j = 1, math.min(#p.items, 6) do
            local base = 1550 - bi * 80 - j * 50
            local list = {}
            if j == 1 then
                AddBid(list, me, base)
                AddBid(list, Other(0), base - 125)
                AddBid(list, Other(1), base - 260, bi == 2)
            elseif j == 2 then
                AddBid(list, Other(1), base)
                AddBid(list, me, base - 175)
                AddBid(list, Other(2), base - 300)
            elseif j == 3 then
                AddBid(list, Other(0), base)
                AddBid(list, Other(2), base - 175, true)
            elseif j == 4 then
                AddBid(list, Other(1), base)
                AddBid(list, Other(2), base - 90)
            elseif j == 5 then
                AddBid(list, me, base - 220)
                AddBid(list, Other(2), base - 320)
            elseif j == 6 and bi == 1 then
                AddBid(list, Other(3), base)
            end
            if #list > 0 then bossBids[p.items[j]] = list end
        end
        bids[p.boss] = bossBids

        local sign = { fight = {}, rest = {} }
        for i, name in ipairs(names) do
            if i == 1 or (i + bi) % 4 ~= 0 then sign.fight[name] = true end
            if i > 1 and (i * bi) % 5 == 0 then sign.rest[name] = true end
        end
        signups[p.boss] = sign
    end
    return bids, signups
end

local function BuildAttendance(self, picked, names, classes, now)
    local list = {}
    local days = { 24, 21, 18, 16, 14, 12, 10, 8, 6, 5, 3, 2, 1 }
    local missMod = { nil, 9, 7, 5, 4, 3, 5, 4, 3 }
    for di, daysAgo in ipairs(days) do
        local kills = (di % 5 == 0 and #picked > 1) and 2 or 1
        for k = 1, kills do
            local p = picked[((di + k - 2) % #picked) + 1]
            local t = now - daysAgo * 86400 - (k - 1) * 7200 - 3600
            local players, rested = {}, {}
            for i, name in ipairs(names) do
                local mod = missMod[i]
                local present = (i == 1) or not mod or ((di * 3 + i * 2) % mod ~= 0)
                if present then
                    players[name] = classes[name]
                    if i > 1 and ((di + i * 3) % 13 == 0) then rested[name] = true end
                end
            end
            if di % 4 == 0 and names[3] and players[names[3]] then rested[names[3]] = true end
            list[#list + 1] = {
                id = string.format("dev-att-%02d-%d", di, k),
                t = t, boss = p.boss, instance = self.bossToInstance and self.bossToInstance[p.boss],
                players = players, rested = rested, mains = {},
            }
        end
    end
    table.sort(list, function(a, b) return a.t < b.t end)
    return list
end

local function BuildLootLog(self, picked, names, now)
    local log = {}
    local lm = "Демо-ЛМ"
    local defs = {
        { 1, true, false }, { 2, true, true }, { 4, true, false }, { 5, false, false },
        { 7, true, true }, { 9, true, false }, { 11, true, false }, { 13, true, false },
        { 15, true, true }, { 18, true, false }, { 21, true, false }, { 24, true, false },
    }
    for seq, def in ipairs(defs) do
        local daysAgo, charged, offspec = def[1], def[2], def[3]
        local p = picked[((seq - 1) % #picked) + 1]
        local itemID = p.items[((seq * 2) % #p.items) + 1]
        local winner = names[((seq - 1) % #names) + 1]
        local bid = 900 + ((seq * 137) % 800)
        log[#log + 1] = {
            id = string.format("dev-log-item-%02d", seq),
            t = now - daysAgo * 86400 - (seq % 5) * 1800,
            kind = "item", lm = lm, boss = p.boss, itemID = itemID, winner = winner,
            bid = bid, offspec = offspec, bids = 2 + (seq % 4),
            charged = charged, chargedAmount = charged and bid or nil, main = winner,
        }
    end
    local massDefs = { { 2, 1, 500 }, { 6, 2, 700 }, { 16, 1, 500 } }
    for i, def in ipairs(massDefs) do
        local p = picked[((def[2] - 1) % #picked) + 1]
        log[#log + 1] = {
            id = "dev-log-mass-"..i, t = now - def[1] * 86400,
            kind = "mass", lm = lm, boss = p.boss, amount = def[3], n = 20,
        }
    end
    table.sort(log, function(a, b) return a.t < b.t end)
    return log
end

function auction:BuildDeveloperSamples()
    local picked = PickBosses(self)
    if #picked == 0 then return nil end
    local names, classes = BuildNames(self)
    local me = names[1]
    local now = time()
    local bids, signups = BuildBidsAndSignups(self, picked, names, me)
    local attendance = BuildAttendance(self, picked, names, classes, now)
    local lootLog = BuildLootLog(self, picked, names, now)
    local firstBoss = picked[1].boss
    return {
        bids = bids, signups = signups, attendance = attendance,
        attendanceMeta = { clearedBefore = 0, deleted = {} },
        lootLog = lootLog, classes = classes, picked = picked, names = names,
        selectedBoss = firstBoss, selectedItem = picked[1].items[1],
    }
end

function auction:ApplyDeveloperSamples()
    if self.devOriginalData then return false end
    local sample = self:BuildDeveloperSamples()
    if not sample then return false end

    local db = self:GetDB()
    self.devOriginalData = {
        bids = self.bids, signups = self.signups,
        attendance = self.attendance, attendanceMeta = self.attendanceMeta,
        selectedBoss = self.selectedBoss, selectedItem = self.selectedItem,
        selectedInstance = self.selectedInstance,
        attendancePeriodIndex = self.attendancePeriodIndex, attendanceWeek = self.attendanceWeek,
        attendanceBossFilter = self.attendanceBossFilter, attendanceView = self.attendanceView,
        statsPeriodIndex = self.statsPeriodIndex, statsView = self.statsView,
        statsBossFilter = self.statsBossFilter,
        lootLog = db.lootLog,
    }
    self.devSampleData = sample
    self.devSampleClasses = sample.classes
    self.devSampleLootLog = sample.lootLog

    self.bids = sample.bids
    self.signups = sample.signups
    self.attendance = sample.attendance
    self.attendanceMeta = sample.attendanceMeta
    self.selectedBoss = sample.selectedBoss
    self.selectedItem = sample.selectedItem
    self.selectedInstance = self.bossToInstance and self.bossToInstance[sample.selectedBoss] or nil

    if self.attendancePeriodIndex ~= nil or self.RefreshAttendance then
        self.attendancePeriodIndex = 2
        self.attendanceWeek = nil
        self.attendanceBossFilter = nil
        self.attendanceView = "players"
    end
    if self.statsPeriodIndex ~= nil or self.RefreshStats then
        self.statsPeriodIndex = 2
        self.statsView = "players"
        self.statsBossFilter = nil
    end

    self:RebuildBidData()
    self:StatsChanged()
    if self.UpdateBossDropdownText then self:UpdateBossDropdownText() end
    if self.RequestRefresh then self:RequestRefresh() end
    if self.HomeRefreshSoon then self:HomeRefreshSoon() end
    if self.RefreshAttendance and self.attendancePanel and self.attendancePanel:IsShown() then self:RefreshAttendance() end
    return true
end

function auction:ClearDeveloperSamples()
    local old = self.devOriginalData
    if not old then return false end
    self.devOriginalData = nil
    self.devSampleData = nil
    self.devSampleClasses = nil
    self.devSampleLootLog = nil

    self.bids = old.bids
    self.signups = old.signups
    self.attendance = old.attendance
    self.attendanceMeta = old.attendanceMeta
    self.selectedBoss = old.selectedBoss
    self.selectedItem = old.selectedItem
    self.selectedInstance = old.selectedInstance

    self.attendancePeriodIndex = old.attendancePeriodIndex
    self.attendanceWeek = old.attendanceWeek
    self.attendanceBossFilter = old.attendanceBossFilter
    self.attendanceView = old.attendanceView
    self.statsPeriodIndex = old.statsPeriodIndex
    self.statsView = old.statsView
    self.statsBossFilter = old.statsBossFilter

    self:RebuildBidData()
    self:StatsChanged()
    if self.UpdateBossDropdownText then self:UpdateBossDropdownText() end
    if self.RequestRefresh then self:RequestRefresh() end
    if self.HomeRefreshSoon then self:HomeRefreshSoon() end
    if self.RefreshAttendance and self.attendancePanel and self.attendancePanel:IsShown() then self:RefreshAttendance() end
    return true
end
