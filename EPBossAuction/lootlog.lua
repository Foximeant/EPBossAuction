local auction = EPBossAuction

-- Журнал выдач остаётся в ядре: окно добычи должно записывать его,
-- даже если отдельный модуль статистики не установлен.
auction.LOOTLOG_MAX_RECORDS = 2000
auction.statsRevision = auction.statsRevision or 0

function auction:GetLootLog()
    local db = self:GetDB()
    if type(db.lootLog) ~= "table" then db.lootLog = {} end
    return db.lootLog
end

function auction:NewLootLogID()
    return string.format("%x-%04x", time(), math.random(0, 0xFFFF))
end

function auction:StatsChanged()
    self.statsRevision = (self.statsRevision or 0) + 1
    if self.Fire then self:Fire("LOOTLOG_CHANGED") end
end

function auction:StatsAddRecord(rec)
    if type(rec) ~= "table" then return nil end
    local log = self:GetLootLog()
    rec.id = rec.id or self:NewLootLogID()
    rec.lm = rec.lm or UnitName("player")
    log[#log + 1] = rec
    while #log > self.LOOTLOG_MAX_RECORDS do table.remove(log, 1) end
    self:StatsChanged()
    return rec
end

function auction:LootJournalAddMass(boss, amount, n)
    if self.lootTest then return end
    self:StatsAddRecord({
        kind = "mass",
        t = time(),
        boss = boss,
        amount = tonumber(amount) or 0,
        n = tonumber(n),
    })
end
