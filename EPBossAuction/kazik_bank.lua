-- ============================================================
-- kazik_bank.lua - банк МикелинаКоин
-- WoW 3.3.5a / Lua 5.1
--
-- Все изменения баланса проходят через этот модуль.
-- На первом этапе банк локальный: сетевой авторитетный обмен
-- будет подключён отдельно, до этого реальные ставки отключены.
-- ============================================================

local auction = EPBossAuction
if not auction or not auction.kazik then return end

local kazik = auction.kazik
kazik.bank = kazik.bank or {}
local bank = kazik.bank

bank.MAX_BALANCE = 2000000000
bank.MAX_LEDGER_ENTRIES = 500
bank.MAX_REASON_LENGTH = 160

local function IsPositiveInteger(value)
    return type(value) == "number"
        and value == math.floor(value)
        and value > 0
        and value <= bank.MAX_BALANCE
end

function bank:Initialize(saved)
    saved = type(saved) == "table" and saved or {}
    if type(saved.balances) ~= "table" then saved.balances = {} end
    if type(saved.ledger) ~= "table" then saved.ledger = {} end

    self.data = saved
    self.data.nextTransactionId = math.max(
        1, math.floor(tonumber(self.data.nextTransactionId) or 1)
    )

    -- Удаляем некорректные записи, не пытаясь исправлять баланс догадками.
    for playerKey, balance in pairs(self.data.balances) do
        if type(playerKey) ~= "string"
            or type(balance) ~= "number"
            or balance ~= math.floor(balance)
            or balance < 0
            or balance > self.MAX_BALANCE then
            self.data.balances[playerKey] = nil
        end
    end

    local cleanLedger = {}
    for _, entry in ipairs(self.data.ledger) do
        if type(entry) == "table"
            and type(entry.id) == "number"
            and type(entry.player) == "string"
            and type(entry.delta) == "number"
            and type(entry.balanceAfter) == "number" then
            table.insert(cleanLedger, entry)
        end
    end
    while #cleanLedger > self.MAX_LEDGER_ENTRIES do
        table.remove(cleanLedger, 1)
    end
    self.data.ledger = cleanLedger
end

function bank:Save()
    if not self.data or not kazik.saved then return false end
    kazik.saved.bank = self.data
    return true
end

function bank:GetBalance(playerKey)
    playerKey = kazik:NormalizePlayerKey(playerKey)
    if not playerKey or not self.data then return 0 end
    return tonumber(self.data.balances[playerKey]) or 0
end

function bank:GetMyBalance()
    return self:GetBalance(kazik:GetPlayerKey("player"))
end

function bank:GetStats()
    local total, accounts = 0, 0
    if not self.data then return { totalSupply = 0, accounts = 0 } end
    for _, balance in pairs(self.data.balances) do
        if type(balance) == "number" and balance > 0 then
            total = total + balance
            accounts = accounts + 1
        end
    end
    return { totalSupply = total, accounts = accounts }
end

function bank:GetLedger(limit)
    local result = {}
    if not self.data then return result end

    limit = math.max(1, math.min(tonumber(limit) or 50, self.MAX_LEDGER_ENTRIES))
    local first = math.max(1, #self.data.ledger - limit + 1)
    for i = first, #self.data.ledger do
        table.insert(result, self.data.ledger[i])
    end
    return result
end

function bank:CanManage()
    return kazik:IsReady() and kazik:IsOwner()
end

function bank:ApplyDelta(playerKey, delta, reason, operation)
    if not self:CanManage() then
        return false, "Банк недоступен: полномочия хозяйки ещё не настроены."
    end

    playerKey = kazik:NormalizePlayerKey(playerKey)
    if not playerKey then
        return false, "Не удалось определить персонажа."
    end

    if type(delta) ~= "number" or delta ~= math.floor(delta) or delta == 0 then
        return false, "Изменение должно быть целым числом."
    end
    if math.abs(delta) > self.MAX_BALANCE then
        return false, "Сумма превышает допустимый предел."
    end

    reason = tostring(reason or "Без комментария")
    if #reason > self.MAX_REASON_LENGTH then
        reason = reason:sub(1, self.MAX_REASON_LENGTH)
    end

    local current = self:GetBalance(playerKey)
    local nextBalance = current + delta
    if nextBalance < 0 then
        return false, "Недостаточно МикелинаКоин."
    end
    if nextBalance > self.MAX_BALANCE then
        return false, "Баланс превысит допустимый предел."
    end

    self.data.balances[playerKey] = nextBalance

    local entry = {
        id = self.data.nextTransactionId,
        time = time and time() or 0,
        player = playerKey,
        operation = tostring(operation or "adjust"),
        delta = delta,
        balanceAfter = nextBalance,
        reason = reason,
        operator = kazik:GetPlayerKey("player") or "unknown",
    }
    self.data.nextTransactionId = self.data.nextTransactionId + 1
    table.insert(self.data.ledger, entry)

    while #self.data.ledger > self.MAX_LEDGER_ENTRIES do
        table.remove(self.data.ledger, 1)
    end

    self:Save()
    if auction.RequestSaveData then auction:RequestSaveData() end
    return true, nextBalance, entry
end

function bank:Credit(playerKey, amount, reason)
    if not IsPositiveInteger(amount) then
        return false, "Начисление должно быть положительным целым числом."
    end
    return self:ApplyDelta(playerKey, amount, reason, "credit")
end

function bank:Debit(playerKey, amount, reason)
    if not IsPositiveInteger(amount) then
        return false, "Списание должно быть положительным целым числом."
    end
    return self:ApplyDelta(playerKey, -amount, reason, "debit")
end

function bank:Adjust(playerKey, newBalance, reason)
    if type(newBalance) ~= "number"
        or newBalance ~= math.floor(newBalance)
        or newBalance < 0
        or newBalance > self.MAX_BALANCE then
        return false, "Новый баланс должен быть целым числом от 0 до допустимого предела."
    end

    local current = self:GetBalance(playerKey)
    local delta = newBalance - current
    if delta == 0 then return true, current end
    return self:ApplyDelta(playerKey, delta, reason, "admin_adjust")
end
