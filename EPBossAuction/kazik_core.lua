-- ============================================================
-- kazik_core.lua - внутреннее ядро The Silver Fang
-- WoW 3.3.5a / Lua 5.1
--
-- Модуль намеренно не создаёт кнопку, slash-команду или иной вход.
-- Точка входа будет добавлена отдельным обновлением.
-- ============================================================

local auction = EPBossAuction
if not auction then return end

auction.kazik = auction.kazik or {}
local kazik = auction.kazik

kazik.name = "The Silver Fang"
kazik.version = 1
kazik.initialized = false

-- Полное имя персонажа-владельца в формате "Имя@ИгровойМир".
-- Оставлено пустым до настройки персонажа Илну.
-- Пока значение пустое, банковские операции заблокированы.
kazik.config = kazik.config or {}
if type(kazik.config.owner) ~= "string" then
    kazik.config.owner = ""
end

function kazik:GetPlayerKey(unit)
    unit = unit or "player"
    local name = UnitName(unit)
    if not name or name == "" then return nil end

    local realm = GetRealmName and GetRealmName() or ""
    if not realm or realm == "" then
        return string.lower(name)
    end

    return string.lower(name .. "@" .. realm)
end

function kazik:NormalizePlayerKey(value)
    if type(value) ~= "string" then return nil end
    value = value:gsub("^%s+", ""):gsub("%s+$", "")
    if value == "" or #value > 96 then return nil end
    return string.lower(value)
end

function kazik:IsOwner()
    local owner = self:NormalizePlayerKey(self.config.owner)
    local player = self:GetPlayerKey("player")
    return owner ~= nil and player ~= nil and owner == player
end

function kazik:IsReady()
    return self.initialized == true
        and self:NormalizePlayerKey(self.config.owner) ~= nil
end

function kazik:Initialize()
    if self.initialized then return true end

    local db = auction:GetDB()
    if type(db.kazik) ~= "table" then
        db.kazik = {}
    end

    local saved = db.kazik
    if type(saved.bank) ~= "table" then saved.bank = {} end
    if type(saved.bank.balances) ~= "table" then saved.bank.balances = {} end
    if type(saved.bank.ledger) ~= "table" then saved.bank.ledger = {} end
    if type(saved.bank.nextTransactionId) ~= "number" then
        saved.bank.nextTransactionId = 1
    end

    self.saved = saved
    self.initialized = true

    if self.bank and self.bank.Initialize then
        self.bank:Initialize(saved.bank)
    end

    auction:Debug("The Silver Fang: внутреннее ядро загружено")
    return true
end

function kazik:Save()
    if not self.initialized or not self.saved then return false end
    if self.bank and self.bank.Save then
        self.bank:Save()
    end
    return true
end
