local auction = EPBossAuction

-- ============================================================
-- lootmaster.lua — окно выдачи добычи для лутмастера
-- ============================================================
-- Окно появляется ТОЛЬКО у ЛМ, в рейде, при открытии окна добычи
-- (LOOT_OPENED). Показывает выпавшие предметы; под каждым — топ ставок
-- (кликом выбирается победитель) и кнопки «Выдать», «Выдать себе»,
-- «Списать ЕП». Сверху — компактная строка с прогрессом и сворачиваемым блоком
-- «Инструменты ЛМ» (слева «Массовое начисление»: босс, сумма, x1/x1.25/x2;
-- справа «Посещаемость»: «Создать снимок»). Сумма подставляется из списка
-- «ЕП за боссов» (настройки -> «ЕП за боссов», bossep.lua; db.lootmaster.bossEP).
--
-- Как это работает (и почему прошлая версия не работала):
--   * В клиенте 5.4.8 GetMasterLootCandidate(слот, индекс) принимает слот:
--     список кандидатов у каждого предмета свой (кто может его получить), и
--     GiveMasterLoot(слот, индекс) берёт индекс именно из списка этого слота.
--     Поэтому кандидаты хранятся по слотам: lootCandidates[слот][имя] = индекс.
--     Индексы читаются перебором 1..MAX_RAID_MEMBERS БЕЗ остановки на первом nil:
--     пропуски бывают (игрок далеко/оффлайн/не в зоне лута).
--   * Статус «выдан» ставится ТОЛЬКО по событию LOOT_SLOT_CLEARED, а не
--     сразу после GiveMasterLoot. Если за GIVE_TIMEOUT секунд слот не
--     очистился — строка возвращается в «не выдан» с пояснением.
--   * Состояние хранится ПО СЛОТУ (а не по itemID), поэтому два одинаковых
--     предмета не мешают друг другу.
--   * «Выдать себе» — выдача без списания ЕП (предмет некому отдать или ЛМ
--     распределит его вручную): как только слот очистился, запись сразу убирается
--     из окна (в журнал выдача при этом пишется), поэтому она не переезжает в
--     окно следующего босса. Если после этого записей не осталось — окно закрывается.
--   * «Списать ЕП» доступна только после успешной выдачи и срабатывает
--     один раз на запись. Списание = EPGP:IncEPBy(имя, причина, -сумма)
--     (на сервере EPGP принимает отрицательные значения). EPGP начисляет/
--     списывает ЕП МЕЙНУ игрока — твинк, получивший предмет, списывается с мейна.
--   * Окно НЕ закрывается само, пока есть выданные, но не списанные
--     предметы: после выдачи последнего предмета Blizzard закрывает окно
--     добычи, но кнопка «Списать ЕП» остаётся доступной.
--
-- Данные:
--   auction.lootEntries — записи окна (одна на слот добычи), поля:
--     slot, itemID, link, name, icon, quantity, boss,
--     status = "open" | "giving" | "given" | "charged",
--     selected (выбранный победитель), winner (кому выдано), amount (сколько списать),
--     toSelf (выдаём себе кнопкой «Выдать себе»: после выдачи запись удаляется)
--   EPBossAuctionDB.lootLog — журнал выдач и массовых начислений (источник вкладки
--   «Статистика»), см. LootJournalAdd, LootJournalAddMass и stats.lua.
--   auction.db.lootmaster — позиция окна и ЕП за босса (bossEP, правится в окне «ЕП за боссов»).
--
-- Тест: /epbaloot test — окно с предметами выбранного босса; выдача и
-- списание только имитируются (в EPGP и в игру ничего не пишется).
-- ============================================================

-- ======================
-- Настройки (правятся здесь)
-- ======================
-- Часть значений вынесена в настройки (вкладка «Настройки» -> Loot Master, auction.db.lootset,
-- умолчания в core.lua). Здесь остались только неизменяемые.
local LOOT_TOP_BIDS_MAX   = 3     -- сколько кнопок ставок создано в строке (показ — по настройке topBids, 1-3)
local function LS() return auction.db.lootset end

-- Предметы, которые окно не показывает: [itemID] = true
auction.LOOT_IGNORED_ITEMS = {
    -- [12345] = true,
}

-- Запасная сумма массового начисления: [имя босса] = число. Используется, если
-- для босса ничего не задано в окне «ЕП за боссов» (настройки, только для ЛМ).
auction.LOOT_BOSS_EP = {
    -- ["Имя босса"] = 100,
}

-- Размеры окна: компактная верхняя строка, сворачиваемые инструменты ЛМ и
-- строки добычи. Высота строки зависит от состояния: завершённые — одной полосой.
local WIN_W, TOP_BAR_H   = 560, 54
local TOOLS_H            = 108
local SCROLL_TOP_GAP     = 6
local COL_L_X, COL_L_W   = 16, 292    -- «Массовое начисление» внутри инструментов
local COL_R_X, COL_R_W   = 330, 214   -- «Посещаемость» внутри инструментов
local ROW_W              = 524
local FULL_ROW_H         = 142
local DONE_ROW_H         = 42
local ROW_GAP            = 4
local MAX_VISIBLE_ROWS   = 3
local RIGHT_X            = 360         -- правая колонка строки: сумма и статус выбора
local BID_W              = 304
local BID_H, BID_STEP, BID_TOP = 18, 19, -52

-- Высота окна зависит от числа мест для предметов, но не от статуса строк.
-- Первые MAX_VISIBLE_ROWS строк всегда резервируют полную высоту (FULL_ROW_H):
-- после списания ЕП строка становится компактной (DONE_ROW_H), и если считать
-- видимую высоту по фактическим строкам, окно скачком уменьшается и отрезает
-- нижние предметы. Резерв по числу слотов сохраняет окно стабильным.
function auction:GetLootWindowHeight(entryCount, toolsOpen)
    local slots = math.max(1, math.min(tonumber(entryCount) or 0, MAX_VISIBLE_ROWS))
    local top = TOP_BAR_H + (toolsOpen and TOOLS_H or 0) + SCROLL_TOP_GAP
    return top + slots * (FULL_ROW_H + ROW_GAP) + 10
end

-- ======================
-- Состояние
-- ======================
auction.lootEntries      = {}
auction.lootBoss         = nil
auction.lootBossManual   = false
auction.lootTest         = false
auction.lootCandidates   = {}
auction.lootMassAwarded  = {}

-- ======================
-- Мелкие помощники
-- ======================
local function Say(msg, isError)
    DEFAULT_CHAT_FRAME:AddMessage((isError and "|cffff0000[EPBA]|r " or "|cff00ff00[EPBA]|r ")..msg)
end

local function ItemIDFromLink(link)
    if not link then return nil end
    return tonumber(string.match(link, "item:(%d+)"))
end

-- ======================
-- Игнор-список предметов и коэффициенты начисления (настройки, db.lootset)
-- ======================
function auction:LootIsIgnored(itemID)
    return self.LOOT_IGNORED_ITEMS[itemID] or (LS().ignored and LS().ignored[itemID]) or false
end

-- Принимает ID или ссылку на предмет; возвращает itemID или nil.
function auction:LootIgnoreAdd(text)
    local id = tonumber(text) or ItemIDFromLink(text)
    if not id then return nil end
    LS().ignored = LS().ignored or {}
    LS().ignored[id] = true
    return id
end

function auction:LootIgnoreRemove(text)
    local id = tonumber(text) or ItemIDFromLink(text)
    if not id or not (LS().ignored and LS().ignored[id]) then return nil end
    LS().ignored[id] = nil
    return id
end

-- Отсортированный список ID из настроек (для показа в панели).
function auction:LootIgnoredList()
    local list = {}
    for id in pairs(LS().ignored or {}) do list[#list + 1] = id end
    table.sort(list)
    return list
end

-- Разбирает строку «1, 1.25, 2» в список из 1-3 положительных чисел (иначе умолчание).
function auction:LootMassMultipliers()
    local list = {}
    for token in string.gmatch(tostring(LS().massMultipliers or ""), "[^,;%s]+") do
        local n = tonumber((string.gsub(token, ",", ".")))
        if n and n > 0 and n <= 100 and #list < 3 then list[#list + 1] = n end
    end
    if #list == 0 then list = { 1, 1.25, 2 } end
    return list
end

-- Обновляет подписи и видимость кнопок массового начисления под настройку.
function auction:LootApplyMassMultipliers(frame)
    local f = frame or self.lootFrame
    if not (f and f.massBtns) then return end
    local mults = self:LootMassMultipliers()
    for i, btn in ipairs(f.massBtns) do
        if mults[i] then
            btn:SetText("x"..tostring(mults[i]))
            btn:Show()
        else
            btn:Hide()
        end
    end
end

-- Автоблокировка ставок через N секунд после открытия добычи (если включена в настройках).
function auction:LootStartAutoLock()
    local sec = tonumber(LS().autoLockSeconds) or 0
    if sec <= 0 or self.bidsLocked or self.autoLockTimer then return end
    Say("Ставки будут заблокированы автоматически через "..sec.." сек.")
    self.autoLockTimer = self:ScheduleTimer(function()
        auction.autoLockTimer = nil
        if auction:IsLootMaster() and not auction.bidsLocked then
            auction:SetBidsLocked(true)
            auction:Send("LOCK;true", "RAID", nil, 0, "LOCK")
            auction:AnnounceToRaid("Ставки ЗАБЛОКИРОВАНЫ", "lock")
            Say("Ставки заблокированы автоматически.")
        end
    end, sec)
end

local function GetEPGP()
    return auction:GetEPGPTable()
end

local function Db()
    auction.db.lootmaster = auction.db.lootmaster or {}
    local d = auction.db.lootmaster
    d.bossEP = d.bossEP or {}
    return d
end

-- ЕП за босса: заданное в окне «ЕП за боссов», иначе запасное из LOOT_BOSS_EP, иначе nil.
function auction:GetBossEP(boss)
    if not boss then return nil end
    local v = tonumber(Db().bossEP[boss]) or tonumber(self.LOOT_BOSS_EP[boss])
    if v and v > 0 then return v end
    return nil
end

-- Записывает ЕП за босса (пусто/0 — стирает значение) и обновляет подстановку в окне добычи.
function auction:SetBossEP(boss, amount)
    if not boss then return end
    amount = math.floor(tonumber(amount) or 0)
    Db().bossEP[boss] = (amount > 0) and amount or nil
    if self.lootFrame then
        self.lootFrame.massFilledFor = nil   -- подставить заново при следующем обновлении
        if self.lootFrame:IsShown() then self:RefreshLootWindow() end
    end
end

local function ReasonFor(e)
    return e.name or GetItemInfo(e.itemID) or ("item:"..tostring(e.itemID))
end

-- Кандидаты мастер-лута для ОДНОГО слота: имя -> индекс. Перебираем все индексы, пропуски допустимы.
local function SlotCandidates(slot)
    local map = {}
    if not (slot and GetMasterLootCandidate) then return map end
    for i = 1, (MAX_RAID_MEMBERS or 40) do
        local name = GetMasterLootCandidate(slot, i)
        if name then map[name] = i end
    end
    return map
end

-- Кандидаты по слотам: { [слот] = { [имя] = индекс } } — только для ещё не выданных записей
-- (у выданных слот уже пуст).
local function BuildCandidates(entries)
    local bySlot = {}
    for _, e in ipairs(entries or {}) do
        if e.slot and not bySlot[e.slot] and (e.status == "open" or e.status == "giving") then
            bySlot[e.slot] = SlotCandidates(e.slot)
        end
    end
    return bySlot
end

-- Может ли игрок получить предмет этой записи (по данным ctx.cands, собранным BuildCandidates).
local function CanReceive(cands, e, name)
    local map = e.slot and cands[e.slot]
    return map and name and map[name] and true or false
end

-- Проверка, что EPGP может выполнить операцию. method — "IncEPBy" или "IncMassEPBy".
-- Возвращает true, epgp  или  false, "текст ошибки".
local function EPGPCheck(method, reason, amount)
    local epgp = GetEPGP()
    if not epgp then return false, "EPGP-аддон не найден" end
    if not (epgp[method] and epgp.CanIncEPBy) then
        return false, "в EPGP нет метода "..method.." / CanIncEPBy"
    end
    local ok, can = pcall(epgp.CanIncEPBy, epgp, reason, amount)
    if not ok then return false, "ошибка EPGP: "..tostring(can) end
    if not can then
        return false, "EPGP не разрешает это изменение (нет прав на офицерские заметки или неверные данные)"
    end
    return true, epgp
end

-- ======================
-- Определение босса по предметам (лут боссов уникален)
-- ======================
local function GetBossByItem()
    if auction._bossByItem then return auction._bossByItem end
    local map = {}
    for bossName, items in pairs(auction.bosses or {}) do
        for _, id in ipairs(items) do
            if map[id] and map[id] ~= bossName then
                auction:Debug("Лут-окно: предмет "..id.." есть у двух боссов: "..map[id].." и "..bossName)
            else
                map[id] = bossName
            end
        end
    end
    auction._bossByItem = map
    return map
end

-- Босс, у которого совпало больше всего выпавших предметов. Ничья — выбранный
-- в главном окне босс, если он среди претендентов. Нет совпадений — nil.
local function DetectBoss(items)
    local byItem = GetBossByItem()
    local counts, best, bestCount = {}, nil, 0
    for _, it in ipairs(items) do
        local b = byItem[it.itemID]
        if b then counts[b] = (counts[b] or 0) + 1 end
    end
    for b, c in pairs(counts) do
        if c > bestCount then best, bestCount = b, c end
    end
    if best and auction.selectedBoss and counts[auction.selectedBoss] == bestCount then
        best = auction.selectedBoss
    end
    return best
end

-- ======================
-- Ставки
-- ======================
function auction:GetLootBids(e)
    local boss, id = e.boss, e.itemID
    if not boss then return {} end
    if not (self.sortedBids[boss] and self.sortedBids[boss][id]) then
        self:UpdateSortedBids(boss, id)
    end
    return self.sortedBids[boss][id] or {}
end

local function BidOf(bids, player)
    for _, b in ipairs(bids or {}) do
        if b.player == player then return b end
    end
    return nil
end

-- Сумма списания по умолчанию = ставка выбранного победителя; пользователь может
-- её поправить. Пока победитель не менялся, ручную правку не затираем.
local function SyncAmount(e)
    local who = (e.status == "open") and e.selected or e.winner
    if who ~= e.amountFor then
        e.amountFor = who
        local b = who and BidOf(auction:GetLootBids(e), who)
        e.amount = b and (tonumber(b.amount) or 0) or 0
    end
end

-- ======================
-- Журнал выдач (основа для статистики)
-- ======================
function auction:LootJournalAdd(e)
    if self.lootTest then return end
    local bids = self:GetLootBids(e)
    local b = BidOf(bids, e.winner)
    local rec = {
        t = time(), kind = "item", boss = e.boss, itemID = e.itemID, winner = e.winner,
        bid = b and (tonumber(b.amount) or 0) or 0,
        offspec = (b and b.isOffspec) and true or false,
        bids = #bids,
        charged = false,
    }
    -- id, ЛМ, обрезка журнала и обновление вкладки «Статистика» — в stats.lua
    e.log = self:StatsAddRecord(rec)
end

-- ======================
-- Сканирование окна добычи
-- ======================
local function ScanLoot()
    local items = {}
    local num = GetNumLootItems() or 0
    local threshold = GetLootThreshold and GetLootThreshold() or 2
    local byItem = GetBossByItem()
    for slot = 1, num do
        if LootSlotHasItem(slot) then
            local link = GetLootSlotLink(slot)
            local id = ItemIDFromLink(link)
            if id and not auction:LootIsIgnored(id) then
                local icon, name, quantity, quality = GetLootSlotInfo(slot)
                quality = quality or 0
                if quality >= threshold and (byItem[id] or quality >= (LS().minQuality or 4)) then
                    table.insert(items, {
                        slot = slot, itemID = id, link = link, name = name,
                        icon = icon, quantity = quantity, quality = quality,
                    })
                end
            end
        end
    end
    return items
end

local function AssignBosses(entries)
    local byItem = GetBossByItem()
    for _, e in ipairs(entries) do
        if e.status == "open" or e.status == "giving" then
            e.boss = byItem[e.itemID] or auction.lootBoss
        end
    end
end

-- Новое окно добычи: оставляем выданные-но-не-списанные записи, остальное
-- пересобираем из слотов.
function auction:LootOnOpened()
    if not self.fullyLoaded then return end
    if self.lootTest then
        self.lootTest = false
        wipe(self.lootEntries)
    end
    if not (self:IsLootMaster() and IsInRaid()) then return end

    local scanned = ScanLoot()
    if #scanned == 0 then return end

    local keep = {}
    for _, e in ipairs(self.lootEntries) do
        if e.status == "given" then table.insert(keep, e) end
    end
    self.lootEntries = keep

    local detected = DetectBoss(scanned)
    if detected then
        self.lootBoss, self.lootBossManual = detected, false
    elseif not (self.lootBossManual and self.lootBoss) then
        self.lootBoss = self.selectedBoss
    end

    for _, it in ipairs(scanned) do
        it.status = "open"
        table.insert(self.lootEntries, it)
    end
    AssignBosses(self.lootEntries)

    self.lootCandidates = BuildCandidates(self.lootEntries)
    self:RefreshLootWindow()
    self.lootFrame:Show()
    self:LootStartAutoLock()
end

function auction:LootOnClosed()
    local keep, warn = {}, nil
    for _, e in ipairs(self.lootEntries) do
        if e.status == "given" or e.status == "charged" then
            table.insert(keep, e)
        elseif e.status == "giving" then
            warn = e
        end
    end
    if self.lootTest then return end
    self.lootEntries = keep
    if warn then
        Say("Окно добычи закрылось во время выдачи "..(warn.link or warn.name or "предмета")..": проверьте, получил ли его "..tostring(warn.pendingWinner)..".", true)
    end
    if self.lootFrame then
        if #keep == 0 then
            self.lootFrame:Hide()
        else
            self:RefreshLootWindow()
        end
    end
end

-- Слот очищен: либо наша выдача прошла, либо предмет забрали мимо аддона.
function auction:LootOnSlotCleared(slot)
    if self.lootTest then return end
    local changed, remove = false, {}
    for _, e in ipairs(self.lootEntries) do
        if e.slot == slot and (e.status == "giving" or e.status == "open") then
            local late = e.status == "open" and e.pendingWinner and e.giveTime
                and (GetTime() - e.giveTime) < (LS().lateClearWindow or 12)
            if e.status == "giving" or late then
                e.winner = e.pendingWinner
                e.status = "given"
                e.err = nil
                e.slot = nil
                SyncAmount(e)
                self:LootJournalAdd(e)
                if LS().announceGive and not e.toSelf and (IsInRaid() or IsInGroup()) then
                    local bidText = (tonumber(e.amount) or 0) > 0 and (" за "..self:FormatNumber(e.amount).." ЕП") or ""
                    SendChatMessage((e.link or e.name or "Предмет").." получает "..tostring(e.winner)..bidText, "RAID")
                end
                if e.toSelf then
                    -- Выдача себе без списания ЕП: запись больше не нужна (журнал уже записан).
                    remove[e] = true
                    Say("Выдано себе: "..(e.link or e.name or "предмет")..". Предмет убран из окна (ЕП не списывался).")
                end
            else
                remove[e] = true  -- забрали вручную (через стандартное окно)
            end
            changed = true
        end
    end
    if next(remove) then
        local keep = {}
        for _, e in ipairs(self.lootEntries) do
            if not remove[e] then table.insert(keep, e) end
        end
        self.lootEntries = keep
    end
    if changed and self.lootFrame and self.lootFrame:IsShown() then
        if #self.lootEntries == 0 then
            self.lootFrame:Hide()
        else
            self:RefreshLootWindow()
        end
    end
end

-- ======================
-- Выдача
-- ======================
-- Убирает запись из окна; если записей не осталось — закрывает окно.
function auction:LootRemoveEntry(e)
    local keep = {}
    for _, other in ipairs(self.lootEntries) do
        if other ~= e then table.insert(keep, other) end
    end
    self.lootEntries = keep
    if not self.lootFrame then return end
    if #keep == 0 then
        self.lootFrame:Hide()
    elseif self.lootFrame:IsShown() then
        self:RefreshLootWindow()
    end
end

-- toSelf = true — кнопка «Выдать себе»: без списания ЕП, запись после выдачи убирается.
function auction:LootGive(e, player, toSelf)
    if not (e and player) or e.status ~= "open" then return end

    e.selected = player
    e.userPick = true
    e.toSelf = toSelf and true or nil
    SyncAmount(e)

    if self.lootTest then
        e.winner, e.status = player, "given"
        if toSelf then
            Say("[ТЕСТ] выдано себе: "..(e.link or e.name or "предмет")..". Запись убрана из окна.")
            self:LootRemoveEntry(e)
        else
            self:RefreshLootWindow()
        end
        return
    end

    if not self:IsLootMaster() then
        Say("Вы не Loot Master.", true)
        return
    end
    -- Слот мог измениться (кто-то забрал предмет, окно открыто заново).
    local link = e.slot and GetLootSlotLink(e.slot)
    if not link or ItemIDFromLink(link) ~= e.itemID then
        Say("Слот добычи изменился — список обновлён.", true)
        self:LootOnOpened()
        return
    end
    self.lootCandidates = self.lootCandidates or {}
    self.lootCandidates[e.slot] = SlotCandidates(e.slot)
    local index = self.lootCandidates[e.slot][player]
    if not index then
        e.err = player.." сейчас не может получить предмет (далеко, оффлайн или не в рейде)"
        self:RefreshLootWindow()
        return
    end

    e.err = nil
    e.pendingWinner = player
    e.giveTime = GetTime()
    e.status = "giving"
    GiveMasterLoot(e.slot, index)
    self:RefreshLootWindow()
end

-- ======================
-- Списание ЕП
-- ======================
function auction:LootConfirmCharge(e)
    if not e or e.status ~= "given" then return end
    local amount = math.floor(tonumber(e.amount) or 0)
    if amount <= 0 then
        Say("Укажите положительную сумму списания.", true)
        return
    end
    if not self.lootTest then
        local ok, why = EPGPCheck("IncEPBy", ReasonFor(e), -amount)
        if not ok then Say("Списать нельзя: "..why, true) return end
    end
    local text = string.format("Списать %s ЕП у %s за %s?", self:FormatNumber(amount), tostring(e.winner), ReasonFor(e))
    local main = self.GetMainName and self:GetMainName(e.winner)
    if main then text = text.."\nЕП будет списан с мейна: "..main end
    local ep = self:GetPlayerEP(e.winner, true)
    if LS().blockOverCharge and not self.lootTest and ep and ep < amount then
        Say(string.format("Списать нельзя: у %s только %s ЕП, а сумма списания %s (настройка «Не списывать больше, чем есть»).",
            tostring(e.winner), self:FormatNumber(ep), self:FormatNumber(amount)), true)
        return
    end
    if ep and ep < amount then
        text = text.."\n|cffff5555Внимание: у игрока "..self:FormatNumber(ep).." ЕП — меньше суммы списания.|r"
    end
    StaticPopup_Show("EPBA_LOOT_CHARGE", text, nil, e)
end

function auction:LootDoCharge(e)
    if not e or e.status ~= "given" then return end
    local amount = math.floor(tonumber(e.amount) or 0)
    if amount <= 0 then return end

    if self.lootTest then
        Say("[ТЕСТ] списано "..self:FormatNumber(amount).." ЕП у "..tostring(e.winner))
        e.status, e.chargedAmount, e.chargedMain = "charged", amount, e.winner
        self:RefreshLootWindow()
        return
    end

    local ok, epgp = EPGPCheck("IncEPBy", ReasonFor(e), -amount)
    if not ok then Say("Списать нельзя: "..epgp, true) return end
    local success, result = pcall(epgp.IncEPBy, epgp, e.winner, ReasonFor(e), -amount)
    -- По описанию EPGP IncEPBy возвращает имя мейна; nil — игрок неизвестен EPGP.
    if not success or type(result) ~= "string" then
        Say("EPGP не выполнил списание для "..tostring(e.winner)..(success and "" or (": "..tostring(result)))..".", true)
        return
    end

    e.status, e.chargedAmount, e.chargedMain = "charged", amount, result
    if e.log then
        e.log.charged, e.log.chargedAmount, e.log.main = true, amount, result
        self:StatsChanged()
    end
    Say(string.format("Списано %s ЕП с %s за %s.", self:FormatNumber(amount), result, ReasonFor(e)))
    -- Ставка победителя больше не актуальна — убираем её у всех (ApplyBidChange рассылает SYNC).
    self:ApplyBidChange(e.boss, e.itemID, e.winner, 0, false)
    if LS().clearBidsAfterCharge and e.boss then
        -- Если в окне добычи больше нет невыданных копий этого предмета — остальные ставки на него устарели.
        local copiesLeft = false
        for _, other in ipairs(self.lootEntries) do
            if other ~= e and other.itemID == e.itemID and other.status == "open" then copiesLeft = true break end
        end
        if not copiesLeft then
            local rest = {}
            for _, b in ipairs((self.bids[e.boss] and self.bids[e.boss][e.itemID]) or {}) do rest[#rest + 1] = b.player end
            for _, player in ipairs(rest) do self:ApplyBidChange(e.boss, e.itemID, player, 0, false) end
        end
    end
    self:ScheduleTimer(function() auction:CheckAndUpdateEP() end, 2)
    self:RefreshLootWindow()
end

-- ======================
-- Массовое начисление ЕП
-- ======================
-- mult — коэффициент кнопки (1, 1.25, 2): начисляется введённая сумма × mult,
-- округлённая до целого.
function auction:LootConfirmMass(mult)
    local f = self.lootFrame
    local boss = self.lootBoss
    mult = tonumber(mult) or 1
    local base = math.floor(tonumber(f.massBox:GetText()) or 0)
    local amount = math.floor(base * mult + 0.5)
    if not boss then Say("Босс не определён — выберите его в списке.", true) return end
    if base <= 0 or amount <= 0 then Say("Укажите положительную сумму ЕП за босса.", true) return end

    local n
    if not self.lootTest then
        local ok, why = EPGPCheck("IncMassEPBy", boss, amount)
        if not ok then Say("Начислить нельзя: "..why, true) return end
        if why.GetNumMembersInAwardList then
            local okN, count = pcall(why.GetNumMembersInAwardList, why)
            if okN then n = count end
        end
    end
    local text = string.format("Начислить %s ЕП рейду?\nПричина: %s", self:FormatNumber(amount), boss)
    if mult ~= 1 then
        text = text..string.format("\nРасчёт: %s × %s", self:FormatNumber(base), tostring(mult))
    end
    if n then text = text.."\nПолучателей: "..tostring(n) end
    local last = self.lootMassAwarded[boss]
    if last and time() - last < (LS().massRepeatSeconds or 1800) then
        text = text..string.format("\n|cffff5555За этого босса уже начисляли %d мин. назад!|r", math.floor((time() - last) / 60))
    end
    StaticPopup_Show("EPBA_LOOT_MASS", text, nil, { boss = boss, amount = amount, n = n })
end

function auction:LootDoMass(data)
    if not data then return end
    if self.lootTest then
        Say("[ТЕСТ] рейду начислено "..self:FormatNumber(data.amount).." ЕП за: "..data.boss)
        return
    end
    local ok, epgp = EPGPCheck("IncMassEPBy", data.boss, data.amount)
    if not ok then Say("Начислить нельзя: "..epgp, true) return end
    local success, err = pcall(epgp.IncMassEPBy, epgp, data.boss, data.amount)
    if not success then
        Say("Ошибка EPGP при начислении: "..tostring(err), true)
        return
    end
    self.lootMassAwarded[data.boss] = time()
    self:LootJournalAddMass(data.boss, data.amount, data.n)   -- для статистики (stats.lua)
    if LS().snapshotWithMass and self.RecordAttendanceManual then   -- модуль «Посещаемость»
        pcall(self.RecordAttendanceManual, self, data.boss)   -- снимок посещаемости вместе с начислением
    end
    Say(string.format("Рейду начислено %s ЕП за: %s.", self:FormatNumber(data.amount), data.boss))
    self:ScheduleTimer(function() auction:CheckAndUpdateEP() end, 2)
end

StaticPopupDialogs["EPBA_LOOT_CHARGE"] = {
    text = "%s",
    button1 = "Списать",
    button2 = "Отмена",
    OnAccept = function(self, data) auction:LootDoCharge(data) end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}

StaticPopupDialogs["EPBA_LOOT_MASS"] = {
    text = "%s",
    button1 = "Начислить",
    button2 = "Отмена",
    OnAccept = function(self, data) auction:LootDoMass(data) end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}

-- Снимок посещаемости на выбранном боссе (кнопка «Создать снимок»). Записью и
-- сообщениями о результате (нет доступа, не в рейде, дубль за 5 минут) занимается
-- RecordAttendanceManual из модуля «Посещаемость» (EPBossAuction_Attendance). В тестовом режиме ничего не пишет.
function auction:LootSnapshot()
    local boss = self.lootBoss
    if not boss then return end
    if self.lootTest then
        self:Say("Тест: снимок посещаемости не записывается")
        return
    end
    if not self.RecordAttendanceManual then
        self:Say("Снимок посещаемости: модуль «Посещаемость» не установлен (/epba modules)", true)
        return
    end
    self:RecordAttendanceManual(boss)
end

-- ======================
-- Выбор босса
-- ======================
function auction:LootSetBoss(name)
    self.lootBoss, self.lootBossManual = name, true
    local byItem = GetBossByItem()
    for _, e in ipairs(self.lootEntries) do
        if (e.status == "open" or e.status == "giving") and not byItem[e.itemID] then
            e.boss = name
        end
    end
    self:RefreshLootWindow()
end

local function BossChoices()
    local inst = auction.lootBoss and auction.bossToInstance[auction.lootBoss]
        or auction.selectedBoss and auction.bossToInstance[auction.selectedBoss]
    local list = inst and auction.instances[inst]
    return list or auction.bossOrder
end

-- ======================
-- UI
-- ======================
local function MakeEdit(parent, w, h)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(w, h)
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlight)
    box:SetTextInsets(6, 6, 0, 0)
    box:SetMaxLetters(7)
    box:SetNumeric(true)
    box:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    auction:SkinInput(box)
    return box
end

local function MakeButton(parent, w, h, text)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h)
    b:SetText(text)
    auction:SkinButton(b)
    return b
end

local function SetBtn(btn, enabled)
    if enabled then btn:Enable() else btn:Disable() end
end

local function StyleLootBox(frame, bg, border)
    auction:Shape(frame)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    local b = border or bg
    frame:SetBackdropBorderColor(b[1], b[2], b[3], b[4] or 1)
end

local function PaintLootPrimary(btn)
    local c = auction.theme.colors
    if not btn:IsEnabled() then
        btn:SetBackdropColor(c.buttonDisabled[1], c.buttonDisabled[2], c.buttonDisabled[3], c.buttonDisabled[4])
        btn:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
        if btn._text then btn._text:SetTextColor(0.48, 0.48, 0.48) end
        return
    end
    local r, g, b = c.accent[1], c.accent[2], c.accent[3]
    if btn.hover then
        r, g, b = math.min(1, r + 0.12), math.min(1, g + 0.12), math.min(1, b + 0.12)
    end
    btn:SetBackdropColor(r, g, b, 1)
    btn:SetBackdropBorderColor(r, g, b, 1)
    if btn._text then btn._text:SetTextColor(0.08, 0.06, 0.02) end
end

local function MakePrimaryButton(parent, w, h, text)
    local b = MakeButton(parent, w, h, text)
    b.hover = false
    b._text = b.GetFontString and b:GetFontString() or nil
    b:HookScript("OnEnter", function(btn) btn.hover = true; PaintLootPrimary(btn) end)
    b:HookScript("OnLeave", function(btn) btn.hover = false; PaintLootPrimary(btn) end)
    b:HookScript("OnEnable", PaintLootPrimary)
    b:HookScript("OnDisable", PaintLootPrimary)
    PaintLootPrimary(b)
    return b
end

local function LootRowHeight(e)
    return (e and e.status == "charged") and DONE_ROW_H or FULL_ROW_H
end

local function CreateRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(ROW_W, FULL_ROW_H)
    auction:SkinPanel(row)
    local c = auction.theme.colors
    row:SetBackdropColor(c.button[1], c.button[2], c.button[3], 0.68)
    -- Не усиливаем边框: в круглой теме c.border — тонкая полупрозрачная
    -- светлая линия (alpha ~0.12). Явная alpha 0.6 давала яркие «двойные» рамки.
    row:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])

    local iconBtn = CreateFrame("Button", nil, row)
    iconBtn:SetSize(32, 32)
    iconBtn:SetPoint("TOPLEFT", 10, -8)
    iconBtn.tex = iconBtn:CreateTexture(nil, "ARTWORK")
    iconBtn.tex:SetAllPoints()
    iconBtn.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    iconBtn:SetScript("OnEnter", function(self)
        local e = row.entry
        if e and e.link then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(e.link)
            GameTooltip:Show()
        end
    end)
    iconBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.iconBtn = iconBtn

    row.itemText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.itemText:SetPoint("TOPLEFT", iconBtn, "TOPRIGHT", 8, 0)
    row.itemText:SetWidth(296)
    row.itemText:SetJustifyH("LEFT")
    row.itemText:SetWordWrap(false)

    -- Короткий статус-пилюля справа сверху: выбран / выдача / ждёт списания / готово.
    local statusBg = CreateFrame("Frame", nil, row)
    statusBg:SetSize(150, 18)
    statusBg:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -6)
    StyleLootBox(statusBg, c.panel, c.border)
    row.statusBg = statusBg
    row.statusText = statusBg:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.statusText:SetPoint("CENTER")
    row.statusText:SetWidth(140)
    row.statusText:SetJustifyH("CENTER")

    row.infoText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.infoText:SetPoint("TOPLEFT", row, "TOPLEFT", 52, -25)
    row.infoText:SetWidth(ROW_W - 64)
    row.infoText:SetJustifyH("LEFT")
    row.infoText:SetWordWrap(false)

    row.errorText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.errorText:SetPoint("TOPLEFT", row, "TOPLEFT", 52, -37)
    row.errorText:SetWidth(ROW_W - 64)
    row.errorText:SetJustifyH("LEFT")
    row.errorText:SetTextColor(1, 0.42, 0.36)

    -- Ставки: имя слева, ЕП игрока и сумма — справа. Отдельные колонки читаются
    -- с первого взгляда; выбранная строка получает акцентную подложку и галочку.
    row.bidButtons = {}
    for k = 1, LOOT_TOP_BIDS_MAX do
        local btn = CreateFrame("Button", nil, row)
        btn:SetSize(BID_W, BID_H)
        btn:SetPoint("TOPLEFT", row, "TOPLEFT", 48, BID_TOP - (k - 1) * BID_STEP)
        auction:Shape(btn)
        btn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        btn:SetBackdropColor(0, 0, 0, 0.22)
        btn:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
        btn:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)

        btn.name = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        btn.name:SetPoint("LEFT", btn, "LEFT", 6, 0)
        btn.name:SetJustifyH("LEFT")
        btn.name:SetWordWrap(false)
        btn.ep = btn:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        btn.ep:SetWidth(64)
        btn.ep:SetJustifyH("RIGHT")
        btn.ep:SetWordWrap(false)
        btn.amount = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        btn.amount:SetPoint("RIGHT", btn, "RIGHT", -22, 0)
        btn.amount:SetWidth(78)
        btn.amount:SetJustifyH("RIGHT")
        btn.amount:SetWordWrap(false)
        btn.ep:SetPoint("RIGHT", btn.amount, "LEFT", -4, 0)
        btn.name:SetPoint("RIGHT", btn.ep, "LEFT", -4, 0)
        btn.mark = btn:CreateFontString(nil, "OVERLAY")
        btn.mark:SetPoint("RIGHT", btn, "RIGHT", -5, 0)
        btn.mark:SetWidth(14)
        btn.mark:SetJustifyH("RIGHT")
        auction:SetSymbolText(btn.mark, 12, "✓", "v")
        btn.mark:Hide()

        btn:SetScript("OnClick", function(self)
            local e = row.entry
            if e and e.status == "open" and self.player then
                e.selected, e.userPick = self.player, true
                auction:RefreshLootWindow()
            end
        end)
        row.bidButtons[k] = btn
    end

    -- Правая колонка: сумма списания и ЕП выбранного игрока.
    row.amountLabel = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.amountLabel:SetPoint("TOPLEFT", row, "TOPLEFT", RIGHT_X, -43)
    row.amountLabel:SetText("Списать ЕП:")
    row.amountBox = MakeEdit(row, 92, 20)
    row.amountBox:SetPoint("TOPLEFT", row, "TOPLEFT", RIGHT_X, -57)
    row.amountBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput and row.entry then
            row.entry.amount = tonumber(self:GetText()) or 0
            row.chargeBtn:SetText(row.entry.status == "given" and ("Списать "..auction:FormatNumber(row.entry.amount).." ЕП") or "Списать ЕП")
            SetBtn(row.chargeBtn, row.entry.status == "given" and row.entry.amount > 0)
        end
    end)
    row.epText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.epText:SetPoint("TOPLEFT", row, "TOPLEFT", RIGHT_X, -80)
    row.epText:SetWidth(140)
    row.epText:SetJustifyH("LEFT")
    row.epText:SetWordWrap(false)

    -- Основное действие — акцентное. «Себе» — второстепенное, без начисления ЕП.
    row.giveBtn = MakePrimaryButton(row, 160, 24, "Выдать")
    row.giveBtn:SetPoint("BOTTOMLEFT", 10, 8)
    row.giveBtn:SetScript("OnClick", function()
        local e = row.entry
        if e then auction:LootGive(e, e.selected) end
    end)

    row.selfBtn = MakeButton(row, 150, 22, "Себе (без ЕП)")
    row.selfBtn:SetPoint("LEFT", row.giveBtn, "RIGHT", 8, 0)
    row.selfBtn:SetScript("OnClick", function()
        local e = row.entry
        if e then auction:LootGive(e, UnitName("player"), true) end
    end)

    row.chargeBtn = MakePrimaryButton(row, 250, 24, "Списать ЕП")
    row.chargeBtn:SetPoint("BOTTOMLEFT", 10, 8)
    row.chargeBtn:SetScript("OnClick", function()
        local e = row.entry
        if e then auction:LootConfirmCharge(e) end
    end)

    return row
end

local function CreateLootCloseButton(f, colors)
    local close = CreateFrame("Button", "EPBossAuctionLootCloseButton", f)
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -8, -8)
    auction:SkinButton(close)
    local function Bar(rotation)
        local t = close:CreateTexture(nil, "OVERLAY")
        t:SetSize(11, 2)
        t:SetPoint("CENTER")
        t:SetTexture("Interface\\Buttons\\WHITE8x8")
        t:SetVertexColor(colors.accent[1], colors.accent[2], colors.accent[3], 1)
        t:SetRotation(rotation)
        return t
    end
    close.a, close.b = Bar(math.rad(45)), Bar(math.rad(-45))
    close:SetScript("OnClick", function() auction:LootHideWindow() end)
    close:HookScript("OnEnter", function()
        GameTooltip:SetOwner(close, "ANCHOR_LEFT")
        GameTooltip:AddLine("Закрыть окно добычи")
        GameTooltip:AddLine("Выданные, но не списанные предметы останутся в окне до следующего открытия.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
        close.a:SetVertexColor(1, 1, 1, 1); close.b:SetVertexColor(1, 1, 1, 1)
    end)
    close:HookScript("OnLeave", function()
        GameTooltip:Hide()
        close.a:SetVertexColor(colors.accent[1], colors.accent[2], colors.accent[3], 1)
        close.b:SetVertexColor(colors.accent[1], colors.accent[2], colors.accent[3], 1)
    end)
    return close
end

function auction:CreateLootWindow()
    if self.lootFrame then return self.lootFrame end
    local c = self.theme.colors

    local f = CreateFrame("Frame", "EPBossAuctionLootFrame", UIParent)
    f:SetSize(WIN_W, 300)
    auction:SetupWindow(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetClampedToScreen(true)
    local pos = Db().pos
    f:ClearAllPoints()
    if pos and pos.left and pos.top then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.left, pos.top)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 260, 0)
    end
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(s)
        s:StopMovingOrSizing()
        local left, top = s:GetLeft(), s:GetTop()
        if left and top then Db().pos = { left = left, top = top } end
    end)
    self:SkinPanel(f)
    f:Hide()
    f.toolsOpen = false

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -10)
    title:SetText("EPBA: добыча")
    title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    f.title = title

    f.summaryText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.summaryText:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    f.summaryText:SetJustifyH("LEFT")

    CreateLootCloseButton(f, c)

    f.toolsToggle = MakeButton(f, 140, 22, "Инструменты ЛМ")
    f.toolsToggle:SetPoint("TOPRIGHT", -36, -9)
    f.toolsToggle:SetScript("OnClick", function()
        f.toolsOpen = not f.toolsOpen
        auction:RefreshLootWindow()
    end)
    f.toolsToggle:HookScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Инструменты лут-мастера")
        GameTooltip:AddLine("Массовое начисление ЕП рейду и снимок посещаемости. Раздел можно свернуть, чтобы выдача предметов занимала меньше места.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    f.toolsToggle:HookScript("OnLeave", function() GameTooltip:Hide() end)

    f.testLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.testLabel:SetPoint("RIGHT", f.toolsToggle, "LEFT", -10, 0)
    f.testLabel:SetJustifyH("RIGHT")
    f.testLabel:SetText("|cffff5555ТЕСТ: ничего не пишется|r")

    -- Сворачиваемый блок инструментов. По умолчанию свёрнут: при выдаче добычи
    -- важнее список предметов и выбранные победители.
    local tools = CreateFrame("Frame", nil, f)
    tools:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -TOP_BAR_H)
    tools:SetSize(WIN_W, TOOLS_H)
    tools:Hide()
    f.tools = tools

    local function Section(text, x, width)
        local label = tools:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", tools, "TOPLEFT", x, -4)
        label:SetText(text)
        label:SetTextColor(0.82, 0.82, 0.82)
        local line = tools:CreateTexture(nil, "ARTWORK")
        line:SetTexture(c.accent[1], c.accent[2], c.accent[3], 0.25)
        line:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
        line:SetSize(width, 1)
    end

    -- ---- Левая колонка: «Массовое начисление» ----
    Section("Массовое начисление", COL_L_X, COL_L_W)

    local H = self.uiHelpers
    local dd = H.MakeDropdown(tools, "EPBALootBossDropdown", COL_L_W - 50, COL_L_X, -24, "— выберите босса —")
    UIDropDownMenu_Initialize(dd, function(selfDD, level)
        H.LockDropdownHeight(dd)
        for _, name in ipairs(BossChoices()) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = name
            info.checked = (name == auction.lootBoss)
            info.func = function() auction:LootSetBoss(name) end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    H.LockDropdownHeight(dd)
    self:SkinDropdown(dd)
    f.bossDropdown = dd

    local epLabel = tools:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    epLabel:SetPoint("TOPLEFT", COL_L_X, -51)
    epLabel:SetText("ЕП за босса:")
    f.massBox = MakeEdit(tools, 90, 22)
    f.massBox:SetPoint("TOPLEFT", COL_L_X + 84, -47)
    f.massBox:HookScript("OnTextChanged", function() auction:LootUpdateMassHint() end)
    f.massHint = tools:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.massHint:SetPoint("LEFT", f.massBox, "RIGHT", 8, 0)
    f.massHint:SetWidth(COL_L_W - 84 - 90 - 8)
    f.massHint:SetJustifyH("LEFT")
    f.massHint:SetTextColor(0.6, 0.6, 0.6)

    f.massBtns = {}
    local btnW, btnGap = 92, 7
    for i = 1, 3 do
        local btn = MakeButton(tools, btnW, 24, "x1")
        btn:SetPoint("TOPLEFT", COL_L_X + (i - 1) * (btnW + btnGap), -77)
        btn:SetScript("OnClick", function() auction:LootConfirmMass(auction:LootMassMultipliers()[i]) end)
        btn:HookScript("OnEnter", function(b)
            GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("Начислить рейду сумму × "..tostring(auction:LootMassMultipliers()[i] or 1), 1, 1, 1)
            GameTooltip:AddLine("Сумма берётся из поля «ЕП за босса», причина — имя босса. Перед начислением будет подтверждение.", 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        btn:HookScript("OnLeave", function() GameTooltip:Hide() end)
        f.massBtns[i] = btn
    end
    auction:LootApplyMassMultipliers(f)

    -- ---- Правая колонка: «Посещаемость» ----
    Section("Посещаемость", COL_R_X, COL_R_W)

    f.snapBtn = MakeButton(tools, COL_R_W, 24, "Создать снимок")
    f.snapBtn:SetPoint("TOPLEFT", COL_R_X, -24)
    f.snapBtn:SetScript("OnClick", function() auction:LootSnapshot() end)
    f.snapBtn:HookScript("OnEnter", function(btn)
        GameTooltip:SetOwner(btn, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Записать посещаемость на боссе", 1, 1, 1)
        GameTooltip:AddLine("Сохраняет текущий состав рейда как килл выбранного босса (вкладка Attendance).", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    f.snapBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)

    local snapHint = tools:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    snapHint:SetPoint("TOPLEFT", COL_R_X, -53)
    snapHint:SetWidth(COL_R_W)
    snapHint:SetJustifyH("LEFT")
    snapHint:SetTextColor(0.6, 0.6, 0.6)
    snapHint:SetText("Записывает состав рейда как килл босса, выбранного слева.")

    local scroll = CreateFrame("ScrollFrame", "EPBossAuctionLootScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -(TOP_BAR_H + SCROLL_TOP_GAP))
    scroll:SetPoint("BOTTOMRIGHT", -10, 12)
    local scrollBar = _G["EPBossAuctionLootScrollScrollBar"]
    if scrollBar then self:SkinScrollBar(scrollBar) end
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(ROW_W, 1)
    scroll:SetScrollChild(content)
    f.scroll, f.content, f.rows = scroll, content, {}

    f:SetScript("OnUpdate", function(s, elapsed)
        s.acc = (s.acc or 0) + elapsed
        if s.acc < 0.25 then return end
        s.acc = 0
        local now, changed = GetTime(), false
        for _, e in ipairs(auction.lootEntries) do
            if e.status == "giving" and now - (e.giveTime or now) > (LS().giveTimeout or 4) then
                e.status = "open"
                e.err = "Выдача не подтверждена: нет места в сумке или игрок далеко"
                changed = true
            end
        end
        if changed then auction:RefreshLootWindow() end
    end)

    self.lootFrame = f
    return f
end

local function FillRow(row, e, ctx)
    row.entry = e
    local status = e.status
    local isOpen = status == "open"
    local compact = status == "charged"

    row.iconBtn.tex:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    row.itemText:SetText((e.link or e.name or ("Предмет #"..e.itemID))
        .. ((e.quantity and e.quantity > 1) and (" x"..e.quantity) or ""))

    local bids = e._bids or {}
    local topN = math.max(1, math.min(LOOT_TOP_BIDS_MAX, tonumber(LS().topBids) or 3))
    local showBids = isOpen and not e.reserved

    -- Короткий статус-бейдж + пояснение под названием.
    local badge, badgeText, bg, border
    local info
    if status == "giving" then
        badge, badgeText, bg, border = "Выдача…", {0.95, 0.82, 0.35}, {0.32, 0.27, 0.12, 1}, {0.95, 0.82, 0.35, 0.55}
        info = "Выдаётся: "..tostring(e.pendingWinner)
    elseif status == "given" then
        badge, badgeText, bg, border = "Ждёт списания", {0.95, 0.82, 0.35}, {0.30, 0.24, 0.10, 1}, {0.95, 0.82, 0.35, 0.55}
        info = "|cffffd580Выдан: "..tostring(e.winner).."|r  •  ЕП ещё не списаны"
    elseif status == "charged" then
        badge, badgeText, bg, border = "Готово", {0.55, 0.95, 0.60}, {0.12, 0.23, 0.14, 1}, {0.55, 0.95, 0.60, 0.45}
        info = "|cff8bea93Выдан: "..tostring(e.winner).."; списано "..auction:FormatNumber(e.chargedAmount or 0)
            .." ЕП с "..tostring(e.chargedMain).."|r"
    elseif e.reserved then
        badge, badgeText, bg, border = "Резерв", {0.90, 0.72, 0.30}, {0.24, 0.20, 0.10, 1}, {0.80, 0.62, 0.10, 0.55}
        info = "|cffffd200Предмет продан, ставки закрыты|r"
    elseif e.selected then
        badge, badgeText, bg, border = "Выбран победитель", {0.90, 0.78, 0.35}, {0.24, 0.20, 0.10, 1}, {0.80, 0.62, 0.10, 0.55}
        info = "|cff999999"..tostring(e.boss or "босс не определён").."|r"
    else
        badge, badgeText, bg, border = "Ожидает выбора", {0.75, 0.75, 0.75}, {0.13, 0.13, 0.13, 1}, {1, 1, 1, 0.10}
        info = "|cff999999"..tostring(e.boss or "босс не определён").."|r"
    end
    if isOpen and not e.reserved and #bids > topN then
        info = info.."  •  ещё ставок: "..(#bids - topN)
    end
    if isOpen and e.err then
        info = "|cffff6b66"..e.err.."|r"
    end
    row.statusText:SetText(badge)
    row.statusText:SetTextColor(badgeText[1], badgeText[2], badgeText[3])
    row.statusBg:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
    row.statusBg:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
    row.infoText:SetText(info)
    row.errorText:SetText("")

    -- Строка «завершено» — одна компактная полоса без лишних контролов.
    if compact then
        row.amountLabel:Hide()
        row.amountBox:Hide()
        row.epText:Hide()
        row.giveBtn:Hide(); row.selfBtn:Hide(); row.chargeBtn:Hide()
        for k = 1, LOOT_TOP_BIDS_MAX do row.bidButtons[k]:Hide(); row.bidButtons[k].player = nil end
        row.infoText:SetPoint("TOPLEFT", row, "TOPLEFT", 52, -24)
        return
    end
    row.amountLabel:Show()
    row.amountBox:Show()
    row.epText:Show()
    row.infoText:SetPoint("TOPLEFT", row, "TOPLEFT", 52, -25)

    -- Ставки
    local shownWinner = isOpen and e.selected or (e.winner or e.pendingWinner)
    for k = 1, LOOT_TOP_BIDS_MAX do
        local btn = row.bidButtons[k]
        local b = (showBids and k <= topN) and bids[k] or nil
        if b then
            btn.player = b.player
            btn:Show()
            btn:EnableMouse(true)
            local ep = auction:GetPlayerEP(b.player, false)
            local nameText = string.format("%d. %s%s", k, auction:FormatColoredName(b.player), b.isOffspec and "  |cff999999офф|r" or "")
            if not ctx.test and not CanReceive(ctx.cands, e, b.player) then
                nameText = nameText.."  |cffff5555вне лута|r"
            end
            btn.name:SetText(nameText)
            local amountText = auction:FormatNumber(tonumber(b.amount) or 0).." ЕП"
            btn.amount:SetText(amountText)
            btn.ep:SetText("ЕП "..auction:FormatNumber(ep))
            local low = ep < (tonumber(b.amount) or 0)
            if low then
                btn.amount:SetTextColor(1, 0.55, 0.55)
                btn.ep:SetTextColor(1, 0.55, 0.55)
            else
                btn.amount:SetTextColor(0.95, 0.93, 0.86)
                btn.ep:SetTextColor(0.62, 0.62, 0.62)
            end
            if b.player == shownWinner then
                btn:SetBackdropColor(ctx.accent[1], ctx.accent[2], ctx.accent[3], 0.32)
                btn.mark:Show()
            else
                btn:SetBackdropColor(0, 0, 0, 0.22)
                btn.mark:Hide()
            end
        else
            btn.player = nil
            btn:Hide()
        end
    end

    -- Сумма списания и ЕП выбранного игрока
    local box = row.amountBox
    local editable = (status == "open" or status == "given")
    if not box:HasFocus() then
        box:SetText(tostring(math.floor(tonumber(e.amount) or 0)))
    end
    box:EnableMouse(editable)
    box:SetAlpha(editable and 1 or 0.5)
    if not editable then box:ClearFocus() end

    local who = shownWinner
    if who then
        local main = auction.GetMainName and auction:GetMainName(who)
        local mainText = ""
        if main and main ~= who then mainText = "\n|cff999999мейн: "..main.."|r" end
        row.epText:SetText("ЕП: "..auction:FormatNumber(auction:GetPlayerEP(who, false))..mainText)
    else
        row.epText:SetText("")
    end

    -- Кнопки: до выдачи — «Выдать» и вторичное «Себе», после выдачи — только
    -- акцентное «Списать N ЕП». Так шаги не смешиваются визуально.
    local canGive = isOpen and not e.reserved and e.selected and (ctx.test or CanReceive(ctx.cands, e, e.selected)) and true or false
    local canSelf = isOpen and (ctx.test or CanReceive(ctx.cands, e, ctx.me)) and true or false

    if isOpen then
        row.giveBtn:Show(); row.selfBtn:Show(); row.chargeBtn:Hide()
        row.giveBtn:SetText("Выдать")
        SetBtn(row.giveBtn, canGive)
        SetBtn(row.selfBtn, canSelf)
        row.selfBtn:SetText("Себе (без ЕП)")
    elseif status == "giving" then
        row.giveBtn:Show(); row.selfBtn:Hide(); row.chargeBtn:Hide()
        row.giveBtn:SetText("Выдача...")
        SetBtn(row.giveBtn, false)
    elseif status == "given" then
        row.giveBtn:Hide(); row.selfBtn:Hide(); row.chargeBtn:Show()
        local amount = math.floor(tonumber(e.amount) or 0)
        row.chargeBtn:SetText("Списать "..auction:FormatNumber(amount).." ЕП")
        SetBtn(row.chargeBtn, amount > 0)
    else
        row.giveBtn:Hide(); row.selfBtn:Hide(); row.chargeBtn:Hide()
    end
end

function auction:RefreshLootWindow()
    local f = self:CreateLootWindow()
    local entries = self.lootEntries
    local me = UnitName("player")
    local test = self.lootTest
    local cands = test and {} or (self.lootCandidates or {})
    local c = self.theme.colors

    -- Модель: ставки, резерв, выбранный победитель (без дублирования между копиями)
    local taken = {}
    for _, e in ipairs(entries) do
        e._bids = self:GetLootBids(e)
        e.reserved = (e.boss and self.IsReserved and self:IsReserved(e.boss, e.itemID)) and true or false
        taken[e.itemID] = taken[e.itemID] or {}
        local t = taken[e.itemID]
        if e.status == "open" then
            if e.reserved then
                e.selected = nil
            else
                local sel = e.selected
                local valid = sel and BidOf(e._bids, sel) and true or false
                if not valid or (t[sel] and not e.userPick) then
                    sel = nil
                    for _, b in ipairs(e._bids) do
                        if not t[b.player] then sel = b.player break end
                    end
                    e.selected, e.userPick = sel, false
                end
                if sel then t[sel] = true end
            end
            SyncAmount(e)
        else
            local w = e.winner or e.pendingWinner
            if w then t[w] = true end
            if e.status == "given" then SyncAmount(e) end
        end
    end

    -- Верхняя строка: состояние и счётчик, инструменты сворачиваются.
    if test then f.testLabel:Show() else f.testLabel:Hide() end
    f.tools:SetShown(f.toolsOpen and true or false)
    f.toolsToggle:SetText(f.toolsOpen and "Скрыть инструменты" or "Инструменты ЛМ")
    local top = TOP_BAR_H + (f.toolsOpen and TOOLS_H or 0) + SCROLL_TOP_GAP

    local openCount, givenCount, chargedCount, pendingCount = 0, 0, 0, 0
    for _, e in ipairs(entries) do
        if e.status == "open" or e.status == "giving" then openCount = openCount + 1
        elseif e.status == "given" then givenCount = givenCount + 1; pendingCount = pendingCount + 1
        elseif e.status == "charged" then givenCount = givenCount + 1; chargedCount = chargedCount + 1 end
    end
    local summary = string.format("Выдано %d из %d", givenCount, #entries)
    if pendingCount > 0 then summary = summary.."  •  ждут списания: "..pendingCount end
    if openCount > 0 then summary = summary.."  •  в работе: "..openCount end
    f.summaryText:SetText(summary)

    UIDropDownMenu_SetText(f.bossDropdown, self.lootBoss or "— выберите босса —")
    if f.massFilledFor ~= self.lootBoss then
        f.massFilledFor = self.lootBoss
        local v = self:GetBossEP(self.lootBoss)
        f.massBox:SetText(v and tostring(v) or "")
    end
    self:LootUpdateMassHint()
    for _, btn in ipairs(f.massBtns) do SetBtn(btn, self.lootBoss ~= nil) end
    SetBtn(f.snapBtn, self.lootBoss ~= nil)

    -- Строки: высота зависит от состояния, поэтому координаты считаем накопительно.
    local ctx = { test = test, cands = cands, me = me, accent = c.accent }
    local y = 0
    for i, e in ipairs(entries) do
        local row = f.rows[i]
        if not row then
            row = CreateRow(f.content)
            f.rows[i] = row
        end
        local rowH = LootRowHeight(e)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, -y)
        row:SetSize(ROW_W, rowH)
        FillRow(row, e, ctx)
        row:Show()
        y = y + rowH + ROW_GAP
    end
    for i = #entries + 1, #f.rows do
        f.rows[i].entry = nil
        f.rows[i]:Hide()
    end

    f.content:SetHeight(math.max(1, y - ROW_GAP))
    f.scroll:ClearAllPoints()
    f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -top)
    f.scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 12)
    -- Статус строк меняет их высоту (charged -> DONE_ROW_H), но не высоту окна:
    -- иначе после списания ЕП окно сжималось и обрезало нижние предметы.
    f:SetHeight(self:GetLootWindowHeight(#entries, f.toolsOpen))
end
-- Серая подпись справа от поля суммы: откуда взято число.
function auction:LootUpdateMassHint()
    local f = self.lootFrame
    if not f or not f.massHint then return end
    local text = ""
    if self.lootBoss then
        local configured = self:GetBossEP(self.lootBoss)
        local typed = tonumber(f.massBox:GetText())
        if not configured then
            text = "не задано в настройках"
        elseif typed == configured then
            text = "из списка «ЕП за боссов»"
        else
            text = "изменено вручную"
        end
    end
    f.massHint:SetText(text)
end

function auction:LootHideWindow()
    if not self.lootFrame then return end
    -- Закрыли окно — списанные записи больше не нужны; выданные, но не списанные, остаются.
    local keep = {}
    for _, e in ipairs(self.lootEntries) do
        if e.status ~= "charged" then table.insert(keep, e) end
    end
    self.lootEntries = keep
    self.lootFrame:Hide()
end

-- ======================
-- События
-- ======================
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("LOOT_OPENED")
ev:RegisterEvent("LOOT_CLOSED")
ev:RegisterEvent("LOOT_SLOT_CLEARED")
ev:RegisterEvent("UPDATE_MASTER_LOOT_LIST")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == "EPBossAuction" then
            auction:GetLootLog()   -- создаёт журнал в EPBossAuctionDB, если его ещё нет
        end
    elseif event == "LOOT_OPENED" then
        auction:LootOnOpened()
    elseif event == "LOOT_CLOSED" then
        auction:LootOnClosed()
    elseif event == "LOOT_SLOT_CLEARED" then
        auction:LootOnSlotCleared(arg1)
    elseif event == "UPDATE_MASTER_LOOT_LIST" then
        if auction.lootFrame and auction.lootFrame:IsShown() and not auction.lootTest then
            auction.lootCandidates = BuildCandidates(auction.lootEntries)
            auction:RefreshLootWindow()
        end
    end
end)

-- ======================
-- Тестовый режим и команда
-- ======================
function auction:ShowLootTestWindow()
    local boss = self.selectedBoss or (self.bossOrder and self.bossOrder[1])
    local list = boss and self.bosses[boss]
    if not list or #list == 0 then
        Say("Для теста выберите в главном окне босса с предметами.", true)
        return
    end
    wipe(self.lootEntries)
    self.lootTest = true
    self.lootBoss, self.lootBossManual = boss, false
    for i = 1, math.min(#list, 4) do
        local id = list[i]
        local name, link, quality, _, _, _, _, _, _, icon = GetItemInfo(id)
        table.insert(self.lootEntries, {
            itemID = id, name = name or ("Предмет #"..id), link = link, icon = icon,
            quantity = 1, quality = quality, status = "open", boss = boss,
        })
    end
    self:RefreshLootWindow()
    self.lootFrame:Show()
    Say("Тестовое окно: выдача и списание имитируются, EPGP не трогается.")
end


-- ======================
-- Выдано, но не списано (после /reload, вылета, выхода)
-- ======================
-- Окно добычи живёт в памяти, а журнал (lootLog) сохраняется. Записи «выдано, charged=false»
-- за последние PENDING_CHARGE_DAYS дней с положительной ставкой можно вернуть в окно
-- со статусом «Выдан» — дальше работает обычная кнопка «Списать ЕП».
auction.PENDING_CHARGE_DAYS = 3

function auction:LootPendingFromLog()
    local me, list = UnitName("player"), {}
    local since = time() - self.PENDING_CHARGE_DAYS * 86400
    for _, r in ipairs(self:GetLootLog()) do
        if (r.kind == "item" or r.kind == nil) and r.charged ~= true and r.lm == me
           and r.winner and r.itemID and (tonumber(r.bid) or 0) > 0 and (tonumber(r.t) or 0) >= since then
            local shown = false
            for _, e in ipairs(self.lootEntries) do
                if e.log == r then shown = true break end
            end
            if not shown then list[#list + 1] = r end
        end
    end
    return list
end

function auction:LootRestorePending()
    if not self:IsLootMaster() then Say("Списание доступно только лутмастеру.", true) return end
    local list = self:LootPendingFromLog()
    if #list == 0 then Say("Несписанных выдач нет.") return end
    for _, r in ipairs(list) do
        local name, link, quality, _, _, _, _, _, _, icon = GetItemInfo(r.itemID)
        table.insert(self.lootEntries, {
            itemID = r.itemID, name = name or ("Предмет #"..r.itemID), link = link, icon = icon,
            quantity = 1, quality = quality, status = "given", boss = r.boss,
            winner = r.winner, amount = tonumber(r.bid) or 0, log = r,
        })
    end
    self:RefreshLootWindow()
    self.lootFrame:Show()
    Say("Возвращено несписанных выдач: "..#list..". Проверьте суммы и нажмите «Списать ЕП».")
end

-- Напоминание ЛМ при входе (раз за сессию): сколько выдач не списано.
function auction:LootRemindPending()
    if self.pendingRemindDone or not self:IsLootMaster() then return end
    self.pendingRemindDone = true
    local n = #self:LootPendingFromLog()
    if n > 0 then
        Say("Выдано, но не списано ЕП: "..n..". Команда /epbaloot pending вернёт их в окно списания.", true)
    end
end

SLASH_EPBA_LOOT1 = "/epbaloot"
SlashCmdList["EPBA_LOOT"] = function(msg)
    msg = string.lower(msg or "")
    if msg == "test" then
        auction:ShowLootTestWindow()
    elseif msg == "hide" then
        auction:LootHideWindow()
    elseif msg == "pending" then
        auction:LootRestorePending()
    elseif #auction.lootEntries > 0 then
        auction:RefreshLootWindow()
        auction.lootFrame:Show()
    else
        Say("Нет добычи для выдачи. Команды: /epbaloot test, /epbaloot hide, /epbaloot pending")
    end
end
