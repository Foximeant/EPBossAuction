local auction = EPBossAuction

-- ============================================================
-- lootlog.lua — журнал выдач и массовых начислений ЕП (ядро)
-- ============================================================
-- Журнал — EPBossAuctionDB.lootLog. Его ведёт клиент Лутмастера (окно добычи, lootmaster.lua:
-- «Выдать» и «Списать ЕП»). Читает и показывает журнал модуль «Статистика»
-- (EPBossAuction_Stats); если модуль не установлен, журнал всё равно пишется и ждёт.
-- Записи: { id, t, lm, kind = "item"/"mass", boss, ... } — подробности формата см. в
-- модуле «Статистика» (stats.lua).
-- ============================================================

-- Сколько записей хранить (старые вытесняются).
auction.STATS_MAX_RECORDS = 2000

-- Растёт при любом изменении журнала (задел под кэши).
auction.statsRevision = 0

-- Таблица журнала (создаётся, если её нет).
function auction:GetLootLog()
    -- В «Режиме разработчика» показываем псевдожурнал, не трогая реальный
    -- EPBossAuctionDB.lootLog (он остаётся нетронутым до выключения режима и
    -- используется как сохранение при SaveData).
    if self.devSampleLootLog and self:IsDeveloperMode() then return self.devSampleLootLog end
    local db = self:GetDB()
    if type(db.lootLog) ~= "table" then db.lootLog = {} end
    return db.lootLog
end

-- Уникальный id записи: время и 16 бит случайности.
function auction:NewLootLogID()
    return string.format("%x-%04x", time(), math.random(0, 0xFFFF))
end

-- Что-то изменилось в журнале: обновляем вкладку «Статистика» (если модуль установлен и вкладка открыта).
function auction:StatsChanged()
    self.statsRevision = (self.statsRevision or 0) + 1
    self:Fire("LOOTLOG_CHANGED")
end

-- Добавляет запись в конец журнала (проставляет id и ЛМ), обрезает до
-- STATS_MAX_RECORDS. Возвращает саму запись.
function auction:StatsAddRecord(rec)
    local log = self:GetLootLog()
    rec.id = rec.id or self:NewLootLogID()
    rec.lm = rec.lm or UnitName("player")
    log[#log + 1] = rec
    while #log > self.STATS_MAX_RECORDS do table.remove(log, 1) end
    self:StatsChanged()
    return rec
end

-- Массовое начисление ЕП рейду (зовёт lootmaster.lua после успешного IncMassEPBy).
-- Тестовый режим окна добычи в журнал не пишет.
function auction:LootJournalAddMass(boss, amount, n)
    if self.lootTest then return end
    self:StatsAddRecord({
        kind = "mass", t = time(), boss = boss,
        amount = tonumber(amount) or 0, n = tonumber(n),
    })
end

-- Полная очистка журнала на этом клиенте.
function auction:ClearLootLog()
    local log = self:GetLootLog()
    for i = #log, 1, -1 do log[i] = nil end
    self:StatsChanged()
    self:Say("Статистика: журнал выдач очищен")
end

-- Подтверждение очистки.
function auction:ConfirmClearLootLog()
    local n = #self:GetLootLog()
    StaticPopupDialogs["EPBA_CLEAR_LOOTLOG"] = {
        text = "Удалить журнал выдач на этом клиенте ("..n.." зап.)?\nСтатистика по ним пропадёт, вернуть её нельзя.",
        button1 = "Удалить", button2 = "Отмена",
        OnAccept = function() auction:ClearLootLog() end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
    StaticPopup_Show("EPBA_CLEAR_LOOTLOG")
end
