local auction = EPBossAuction

-- ============================================================
-- comm.lua — сетевой протокол аддона
-- ============================================================
-- Весь обмен идёт через auction:Send (исходящая очередь, ниже) -> SendAddonMessage(auction.prefix, ...) по
-- каналам RAID/GUILD/WHISPER. Входящие сообщения приходят в
-- events.lua (CHAT_MSG_ADDON) и передаются сюда в HandleMessage,
-- которая по первому слову до ";" находит функцию Handle_<CMD>
-- и вызывает её как auction:Handle_<CMD>(rest, sender) — поэтому
-- добавить новую команду = просто написать функцию с таким именем,
-- регистрировать её отдельно не нужно.
--
-- Формат сообщения: "КОМАНДА;параметр1;параметр2;..."
--
-- Роли:
--   ЛМ (Loot Master, определяется через IsLootMaster() = реальный
--   мастер-лут в GetLootMethod()) — источник истины по ставкам.
--   Обычные участники — только читают и шлют BID лутеру.
--
-- Таблица команд (кто шлёт -> кто обрабатывает):
--   LM              рейд <- ЛМ            "я лутер, вот я"
--   LM_REQUEST      ЛМ <- игрок           "кто у нас лутер?"
--   LM_RESPONSE     игрок <- ЛМ           ответ на LM_REQUEST
--   HELLO           ЛМ <- игрок           "пришли мне данные по боссу X"
--   HELLO_ACK       игрок <- ЛМ           подтверждение получения HELLO
--   CHECK_VERSION   ЛМ <- игрок           "какие у тебя версии данных?"
--   VERSIONS        игрок <- ЛМ           ответ на CHECK_VERSION
--   BID             ЛМ <- игрок           игрок делает/снимает ставку
--   BIDOK           игрок <- ЛМ           подтверждение принятой ставки
--   SYNC            рейд <- ЛМ            полные данные по предмету + версия
--   SYNC_COMPLETE   рейд/игрок <- ЛМ      "синхронизация завершена"
--   LOCK            рейд <- ЛМ            блокировка/разблокировка ставок
--   LOCKED          игрок <- ЛМ           "ставки сейчас заблокированы"
--   END             рейд <- ЛМ            очистка ставок по одному боссу
--   END_ALL         рейд <- ЛМ            очистка ставок по всем боссам
--   SIGNUP          рейд <- любой         явка на босса (хочу бить/отдохнуть)
--   MY_VERSION      гильдия <- любой      версия аддона (для уведомления об обновлении)
--   ATT_REQ/ATT_REC/ATT_DONE  синхронизация истории посещаемости между офицерами,
--                   см. attendance_sync.lua
--   RES/RES_END/RES_ONE/RESERVED/RES_UPD/RES_REQ/RES_REC/RES_DONE  резерв предметов, см. reserve.lua
--   BIS_REQ/BIS_DATA/BIS_NONE  передача BiS-листа по ссылке из чата (шёпотом), см. bis_share.lua
-- ============================================================

local function GetSafeItemInfo(itemID)
    if not itemID then return "неизвестный предмет" end
    local name = GetItemInfo(itemID)
    if name and name ~= "" then return name end
    return "предмет "..tostring(itemID)
end

-- ======================
-- Исходящая очередь (защита ЛМ от мута за флуд)
-- ======================
-- Сервер банит за отправку ~5 сообщений в очень короткий срок, и аддонные
-- сообщения считаются. Поэтому ВСЕ исходящие сообщения идут через
-- auction:Send(), а не прямым SendAddonMessage. Очередь работает как
-- "ведро с жетонами": можно отправить OUT_BURST сообщений подряд, дальше —
-- не чаще одного раза в OUT_INTERVAL секунд (в любом окне в 1 секунду уходит
-- не больше 4 сообщений). Пока жетоны есть, сообщение уходит МГНОВЕННО, без
-- задержки — поэтому одиночная ставка и её SYNC не замедляются.
-- Если сообщений больше, чем можно, срочное идёт раньше несрочного:
--   0 STATE   состояние, которое видит весь рейд (SYNC, LOCK, END, LM)
--   1 REPLY   личные ответы по ставке (BIDOK, LOCKED), SIGNUP
--   2 WELCOME данные новичкам и по запросу (HELLO/версии, резерв)
--   3 BULK    фоновая синхронизация (посещаемость, версии аддона)
-- key — ключ слияния: если сообщение с таким ключом ещё не ушло, новое ЗАМЕНЯЕТ
-- его (и поднимает в более срочную очередь), а не ставится вторым. msg может
-- быть функцией: она вызывается в момент реальной отправки и возвращает
-- свежий текст (или nil — тогда отправка пропускается), так что устаревшие
-- данные никогда не уйдут. ttl — через сколько секунд ожидания сообщение
-- считается ненужным и выбрасывается.
auction.OUT_BURST = 3
auction.OUT_INTERVAL = 0.6
auction.outStats = { sent = 0, dropped = 0, maxQueue = 0, maxWait = 0 }

function auction:Send(msg, channel, target, prio, key, ttl)
    prio = prio or 2
    self.outQueues = self.outQueues or { [0] = {}, {}, {}, {} }
    self.outKeyed = self.outKeyed or {}
    local now = GetTime()
    local entry = key and self.outKeyed[key]
    if entry then
        entry.msg, entry.channel, entry.target = msg, channel, target
        entry.expires = ttl and (now + ttl) or nil
        if prio < entry.prio then
            local queue = self.outQueues[entry.prio]
            for i, e in ipairs(queue) do
                if e == entry then table.remove(queue, i) break end
            end
            entry.prio = prio
            table.insert(self.outQueues[prio], entry)
        end
    else
        entry = { msg = msg, channel = channel, target = target, prio = prio,
                  key = key, queued = now, expires = ttl and (now + ttl) or nil }
        table.insert(self.outQueues[prio], entry)
        if key then self.outKeyed[key] = entry end
    end
    self:PumpOutbox()
end

-- Достаёт следующее сообщение: сначала срочные очереди; просроченные
-- (ttl) выбрасывает. allowLow = false — только приоритеты 0 и 1 (фоновые
-- сообщения оставляют один жетон про запас, см. PumpOutbox).
function auction:OutboxPop(allowLow)
    for prio = 0, (allowLow and 3 or 1) do
        local queue = self.outQueues[prio]
        while #queue > 0 do
            local e = table.remove(queue, 1)
            if e.key and self.outKeyed[e.key] == e then self.outKeyed[e.key] = nil end
            if e.expires and GetTime() > e.expires then
                self.outStats.dropped = self.outStats.dropped + 1
            else
                return e
            end
        end
    end
    return nil
end

function auction:OutboxPending()
    local q = self.outQueues
    if not q then return 0 end
    return #q[0] + #q[1] + #q[2] + #q[3]
end

-- Отправляет из очереди столько, сколько позволяют жетоны, и при остатке
-- планирует себя на момент появления следующего жетона.
function auction:PumpOutbox()
    local now = GetTime()
    local tokens = (self.outTokens or self.OUT_BURST) + (now - (self.outStamp or now)) / self.OUT_INTERVAL
    if tokens > self.OUT_BURST then tokens = self.OUT_BURST end
    self.outStamp = now

    local pending = self:OutboxPending()
    if pending > self.outStats.maxQueue then self.outStats.maxQueue = pending end

    while tokens >= 1 do
        -- Один жетон держим про запас для срочного (ставки, SYNC, LOCK): фоновые
        -- и "приветственные" сообщения тратят жетоны только пока их хотя бы два,
        -- поэтому живая ставка во время фоновой рассылки уходит без ожидания.
        local e = self:OutboxPop(tokens >= 2)
        if not e then break end
        local text = e.msg
        if type(text) == "function" then
            local ok, result = pcall(text)
            if not ok then
                -- ошибка при сборке сообщения не должна пройти молча: пишем в
                -- Debug и отдаём обработчику ошибок (его ловит diag)
                self:Debug("Send: ошибка формирования сообщения: "..tostring(result))
                if geterrorhandler then geterrorhandler()(result) end
            end
            text = ok and result or nil
        end
        if text then
            local ok, err = pcall(SendAddonMessage, self.prefix, text, e.channel, e.target)
            if not ok then self:Debug("Send: ошибка отправки: "..tostring(err)) end
            tokens = tokens - 1
            local stats = self.outStats
            stats.sent = stats.sent + 1
            local waited = now - e.queued
            if waited > stats.maxWait then stats.maxWait = waited end
        end
    end
    self.outTokens = tokens

    if self:OutboxPending() > 0 and not self.outTimerSet then
        self.outTimerSet = true
        local q = self.outQueues
        local needed = (#q[0] + #q[1] > 0) and 1 or 2     -- сколько жетонов нужно следующему сообщению
        local wait = math.max(0.05, (needed - tokens) * self.OUT_INTERVAL)
        self:ScheduleTimer(function()
            self.outTimerSet = false
            self:PumpOutbox()
        end, wait)
    end
end

-- Отправляет message адресно текущему ЛМ (WHISPER), если он известен
-- (self.lastLM) и это не я сам; иначе — веерно в RAID (на случай, если ЛМ
-- ещё не определён). Возвращает true/false — ушло ли адресно или веерно.
function auction:SendToLootMaster(message, prio, key)
    if not message or message == "" then return false end
    prio = prio or 0    -- по умолчанию срочно (BID); запросы данных передают 2

    local playerName = UnitName("player")
    if self.lastLM and self.lastLM ~= "" and self.lastLM ~= playerName then
        self:Send(message, "WHISPER", self.lastLM, prio, key)
        return true
    end

    self:Send(message, "RAID", nil, prio, key)
    return false
end

-- Главная точка входа в сетевую логику при входе в мир (вызывается из
-- events.lua). Через 2 сек (даём раид-ростеру подгрузиться): если я ЛМ и
-- есть ставки — рассылаю SyncAllToRaid, если ставок нет — просто "я
-- лутер"; если я не ЛМ — запрашиваю данные у лутера. В любом случае —
-- обновляю свой EP и рассылаю версию аддона в гильдию.
function auction:HandleWorldEnter()
    self:Debug("=== ОБРАБОТКА ВХОДА В МИР ===")
    self:Debug("fullyLoaded = "..tostring(self.fullyLoaded))
    self:Debug("Текущий игрок: "..UnitName("player"))
    local bidCount = 0
    for bossName, bossBids in pairs(self.bids) do
        for itemID, bidsForItem in pairs(bossBids) do
            bidCount = bidCount + #bidsForItem
        end
    end
    self:Debug("Текущие ставки в памяти: "..bidCount)
    -- Сетевая пересинхронизация — раз в WORLD_RESYNC_COOLDOWN сек: PLAYER_ENTERING_WORLD
    -- приходит на КАЖДОМ загрузочном экране (портал, вход в инст), а данные в памяти
    -- от этого не теряются. После /reload таймер обнуляется — синхронизация пройдёт.
    local now = GetTime()
    local skipNet = self.lastWorldSyncAt and (now - self.lastWorldSyncAt) < self.WORLD_RESYNC_COOLDOWN
    if not skipNet then self.lastWorldSyncAt = now end
    self:ScheduleTimer(function()
        self:Debug("=== ТАЙМЕР СРАБОТАЛ ===")
        if skipNet then
            self:Debug("Сетевая синхронизация пропущена (кулдаун)")
        elseif self:IsLootMaster() then
            self:Debug("Я ЛУТЕР")
            local bidCount = 0
            for bossName, bossBids in pairs(self.bids) do
                for itemID, bidsForItem in pairs(bossBids) do
                    bidCount = bidCount + #bidsForItem
                end
            end
            self:Debug("Ставок в памяти: "..bidCount)
            if bidCount > 0 then
                if self.selectedBoss then
                    self:Debug("Восстанавливаем выбранного босса: "..self.selectedBoss)
                    self:UpdateBossDropdownText()
                    self:RequestRefresh()
                end
                self:ScheduleTimer(function()
                    self:SyncAllToRaid()
                end, 3)
            else
                self:Debug("НЕТ СТАВОК, просто сообщаем что мы лутер")
                self:Send("LM", "RAID", nil, 0, "LM")
            end
        else
            self:Debug("Я НЕ ЛУТЕР")
            if IsInRaid() or IsInGroup() then
                self:RequestDataFromLM()
            end
        end
        self:UpdateMyEP()
        self:LootRemindPending()   -- ЛМ: напомнить о выданных, но не списанных (lootmaster.lua)
        self:BroadcastMyVersion()
        self:Fire("WORLD_ENTER_SYNC")       -- модули: посещаемость — автосинхронизация раз за сессию (через 25 сек)
        self:ScheduleReserveAutoSync()      -- то же для резерва, через 30 сек (reserve.lua)
        if not self.moduleNoticeDone then   -- подсказка о неустановленных модулях: раз за сессию, когда гильдия уже загрузилась
            self.moduleNoticeDone = true
            self:ScheduleTimer(function() auction:CheckModuleNotice() end, 8)
        end
    end, 2)

    self:Debug("===============================")
end

-- Рассылка/приём версии аддона — предупреждение, если у кого-то в гильдии версия новее.
-- Только гильдия (не рейд/группа) — это гильдейский аддон.
function auction:BroadcastMyVersion()
    if not IsInGuild() then return end
    -- Один раз за сессию: HandleWorldEnter вызывается на каждом загрузочном
    -- экране (зона/инст), а гильдии достаточно узнать версию при входе.
    if self.versionBroadcasted then return end
    self.versionBroadcasted = true
    self:Send("MY_VERSION;"..self.version, "GUILD", nil, 3, "MY_VERSION")
end

-- Приём чужой версии аддона (в комнате уже есть отдельный заголовок про MY_VERSION выше).
function auction:Handle_MY_VERSION(rest, sender)
    local remoteVersion = rest
    if not remoteVersion or remoteVersion == "" then return end
    if self:CompareVersions(remoteVersion, self.version) > 0 then
        if not self.updateNoticeShown or self:CompareVersions(remoteVersion, self.updateNoticeShown) > 0 then
            self.updateNoticeShown = remoteVersion
            DEFAULT_CHAT_FRAME:AddMessage("|cffff0000[EPBA]|r Доступна новая версия аддона: "..remoteVersion.." (у вас "..self.version.."). Обновите EPBossAuction!")
            local updateURL = GetAddOnMetadata and GetAddOnMetadata("EPBossAuction", "X-Sirus-Update")
            if updateURL and updateURL ~= "" then
                DEFAULT_CHAT_FRAME:AddMessage("|cffff0000[EPBA]|r Ссылка: "..updateURL)
            end
            -- Помимо чата — ещё и маленькое окно-напоминание (StaticPopup), чтобы
            -- не потерялось среди остального чата во время рейда. Ссылка — в
            -- копируемом поле (WoW не умеет открывать браузер из Lua).
            self:ShowNewVersionPopup(remoteVersion, updateURL)
        end
    end
end

-- Небольшое окно-уведомление о новой версии (вызывается из Handle_MY_VERSION,
-- не чаще раза за более новую версию — троттлинг там же, через
-- self.updateNoticeShown). Само окно строит ShowNewVersionFrame (ниже).
-- Ссылка в копируемом поле: WoW не даёт открыть браузер из аддона, поэтому
-- текст выделяется для Ctrl+C, а изменить его нельзя.
function auction:ShowNewVersionPopup(remoteVersion, updateURL)
    -- «Окно о новой версии» выключено в настройках: чат-уведомление остаётся.
    if self.db.general.showUpdatePopup == false then
        self.pendingUpdatePopup = nil
        return
    end
    -- Окно — один раз на версию навсегда (между сессиями и /reload):
    -- последняя показанная версия лежит в SavedVariables. Чат-уведомление
    -- (Handle_MY_VERSION) от этого не зависит и приходит раз за сессию.
    local saved = self:GetDB().updateNoticeVersion
    if saved and self:CompareVersions(remoteVersion, saved) <= 0 then
        self.pendingUpdatePopup = nil
        return
    end
    -- В бою окно не показываем, чтобы оно не вылезло посреди боя и не закрыло
    -- интерфейс. Откладываем до выхода из боя (PLAYER_REGEN_ENABLED -> FlushPendingUpdatePopup). Если
    -- за время боя придёт версия новее, она заменит отложенную.
    if InCombatLockdown() or UnitAffectingCombat("player") then
        self.pendingUpdatePopup = { version = remoteVersion, url = updateURL }
        return
    end
    self.pendingUpdatePopup = nil
    self:GetDB().updateNoticeVersion = remoteVersion
    self:ShowNewVersionFrame(remoteVersion, updateURL)
end

-- Окно о новой версии: обычное окно аддона (SetupWindow/SkinPanel/SkinButton),
-- а не StaticPopup, чтобы оно было в теме остальных окон. Строится один раз
-- (self.newVersionFrame), при каждом показе обновляются версия и ссылка.
-- Поле со ссылкой — только для копирования (auction:CreateCopyField из
-- contacts.lua, правка текста откатывается). Фокус в поле сам не ставится:
-- клик по нему выделяет текст, а клавиатура до клика остаётся у игры.
function auction:ShowNewVersionFrame(remoteVersion, updateURL)
    local hasURL = updateURL and updateURL ~= ""
    if not self.newVersionFrame then
        local c = self.theme.colors
        local frame = CreateFrame("Frame", "EPBossAuctionNewVersionFrame", UIParent)
        frame:SetSize(440, 190)
        frame:SetPoint("CENTER")
        self:SetupWindow(frame)
        self:SkinPanel(frame)
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
        tinsert(UISpecialFrames, "EPBossAuctionNewVersionFrame") -- закрытие по Esc

        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -16)
        title:SetText("Доступна новая версия")
        title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])

        local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        text:SetPoint("TOP", title, "BOTTOM", 0, -10)
        text:SetWidth(400)
        frame.text = text

        -- Якорь-пустышка для поля со ссылкой
        local anchor = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        anchor:SetPoint("TOPLEFT", 20, -80)
        anchor:SetText("")
        frame.urlLabel, frame.urlBox = self:CreateCopyField(frame, "Ссылка на обновление:", anchor, 0)

        local closeButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        closeButton:SetSize(120, 24)
        closeButton:SetPoint("BOTTOM", 0, 16)
        closeButton:SetText("Понятно")
        self:SkinButton(closeButton)
        closeButton:SetScript("OnClick", function() frame:Hide() end)

        self.newVersionFrame = frame
    end

    local frame = self.newVersionFrame
    frame.text:SetText("EPBossAuction |cffffd200"..tostring(remoteVersion).."|r (у вас сейчас "..tostring(self.version)..")")
    if hasURL then
        frame.urlBox:SetValue(updateURL)
        frame.urlLabel:Show()
        frame.urlBox:Show()
        frame:SetHeight(190)
    else
        frame.urlLabel:Hide()
        frame.urlBox:Hide()
        frame:SetHeight(120)
    end
    frame:Show()
end

-- Показывает отложенное (из-за боя) уведомление о новой версии. Вызывается
-- из events.lua по PLAYER_REGEN_ENABLED; небольшая задержка, чтобы окно не
-- выскочило в момент лута/сбора после килла. Если бой начался снова —
-- ShowNewVersionPopup сам отложит его заново.
function auction:FlushPendingUpdatePopup()
    if not self.pendingUpdatePopup or self.updatePopupTimer then return end
    self.updatePopupTimer = self:ScheduleTimer(function()
        self.updatePopupTimer = nil
        local pending = self.pendingUpdatePopup
        if pending then
            self:ShowNewVersionPopup(pending.version, pending.url)
        end
    end, 3)
end

-- Анонс в рейд-варн (или в рейд-чат, если нет прав на варн) — только если включено в настройках
-- kind: "lock" (блокировка/разблокировка ставок) или "clear" (очистка таблицы) —
-- у каждого своя галочка в настройках Loot Master.
function auction:AnnounceToRaid(message, kind)
    local g = self.db and self.db.general
    if not g then return end
    if kind == "lock" then
        if not g.announceLock then return end
    elseif kind == "clear" then
        if not g.announceClear then return end
    else
        return
    end
    if not (IsInRaid() or IsInGroup()) then return end
    local channel = "RAID"
    if IsInRaid() and self:IsRaidLeaderOrAssistant() then
        channel = "RAID_WARNING"
    end
    SendChatMessage("[EPBA] "..message, channel)
end

-- Полная рассылка ВСЕХ имеющихся ставок по всем боссам в рейд (только
-- ЛМ). Темп отправки задаёт исходящая очередь (auction:Send, приоритет
-- "данные новичкам"); в конце ставится SYNC_COMPLETE.
function auction:SyncAllToRaid()
    if not self:IsLootMaster() then 
        self:Debug("Не лутер, синхронизация отменена")
        return 
    end
    self:Send("LM", "RAID", nil, 0, "LM")
    local syncCount = 0
    for bossName, bossBids in pairs(self.bids) do
        for itemID, bidsForItem in pairs(bossBids) do
            if #bidsForItem > 0 then
                self:SendSyncImmediate(bossName, itemID, 2, true)
                syncCount = syncCount + 1
            end
        end
    end
    if syncCount == 0 then
        self:Debug("Нет ставок для синхронизации")
        return
    end
    self:Debug("В очередь отправки поставлено предметов: "..syncCount)
    self:Send("SYNC_COMPLETE", "RAID", nil, 3, "SYNC_COMPLETE")
end

-- Тонкая обёртка над QueueSync (force сейчас не используется, оставлена для совместимости вызовов).
function auction:SendSync(bossName, itemID, force)
    self:QueueSync(bossName, itemID)
end

-- Ставит предмет в очередь на рассылку SYNC с debounce 0.2 сек
-- (FlushSyncQueue) — если ставки на один и тот же предмет меняются
-- несколько раз подряд (например, серия отмен/переставок), в сеть уйдёт
-- один SYNC, а не по одному на каждое изменение.
function auction:QueueSync(bossName, itemID)
    self.syncQueue = self.syncQueue or {}
    local key = bossName .. ":" .. itemID
    self.syncQueue[key] = true
    if not self.syncTimer then
        self.syncTimer = self:ScheduleTimer(function()
            self:FlushSyncQueue()
        end, 0.2)
    end
end

-- Отправляет SendSyncImmediate по всем предметам, накопленным в очереди QueueSync, и очищает её.
function auction:FlushSyncQueue()
    for key in pairs(self.syncQueue) do
        local bossName, itemID = key:match("([^:]+):(.+)")
        if bossName and itemID then
            self:SendSyncImmediate(bossName, tonumber(itemID))
        end
    end
    wipe(self.syncQueue)
    self.syncTimer = nil
end

-- Немедленно (без debounce) рассылает SYNC по одному предмету в RAID:
-- увеличивает dataVersion, собирает все ставки в строку вида
-- "игрок:сумма:офф-спек,...". Не сохраняет данные сама — это на таймере
-- автосейва (см. core.lua InitAutoSave).
function auction:SendSyncImmediate(bossName, itemID, prio, noBump)
    if not bossName or not itemID then return end
    local bidsForItem = self.bids[bossName] and self.bids[bossName][itemID]
    if not bidsForItem then 
        self:Debug("Нет ставок для отправки: "..bossName.." "..itemID)
        return 
    end
    -- Текст собирается в момент реальной отправки (см. auction:Send), поэтому
    -- в рейд всегда уходит самое свежее состояние предмета, а несколько
    -- изменений подряд сливаются в один SYNC (ключ "SYNC:босс:предмет").
    -- noBump — не увеличивать версию данных (простая пересылка того же).
    self:Send(function()
        local bids = self.bids[bossName] and self.bids[bossName][itemID]
        if not bids then return nil end
        local currentVersion = noBump and self:GetDataVersion(bossName, itemID) or self:IncrementDataVersion(bossName, itemID)
        local message, sent = self:BuildSyncMessage(bossName, itemID, bids, currentVersion)
        self:Debug("Отправка SYNC2 для босса "..bossName..": "..GetSafeItemInfo(itemID).." ("..sent.."/"..#bids.." ставок, "..#message.." байт), версия "..currentVersion)
        return message
    end, "RAID", nil, prio or 0, "SYNC:"..bossName..":"..itemID)
end

-- Компактный формат SYNC2 (вместо SYNC, который не влезал в 255 байт при
-- кириллических никах):
--   SYNC2;<босс>;<itemID>;<версия>;<ник>:<сумма>[*],...[;<сколько не влезло>]
-- <босс> — номер в auction.bossOrder (короче имени); если босса там нет —
-- само имя. "*" после суммы = офф-спек. Ставки идут по убыванию суммы;
-- если все не помещаются в SYNC_MAX_BYTES, отправляются самые крупные, а
-- число остальных пишется последним полем. У ЛМ остаются все ставки.
-- Старый формат SYNC принимается (Handle_SYNC), но больше не отправляется.
auction.SYNC_MAX_BYTES = 255   -- лимит клиента: префикс + табуляция + сообщение

function auction:GetBossRef(bossName)
    if not self._bossIndex then
        self._bossIndex = {}
        for i, name in ipairs(self.bossOrder or {}) do self._bossIndex[name] = i end
    end
    return self._bossIndex[bossName] or bossName
end

function auction:ResolveBossRef(ref)
    local n = tonumber(ref)
    if n then return self.bossOrder and self.bossOrder[n] end
    return ref
end

-- Возвращает (сообщение, сколько ставок вошло).
function auction:BuildSyncMessage(bossName, itemID, bids, version)
    local sorted = {}
    for _, bid in ipairs(bids) do sorted[#sorted + 1] = bid end
    table.sort(sorted, function(a, b)
        if a.amount ~= b.amount then return a.amount > b.amount end
        return tostring(a.player) < tostring(b.player)
    end)
    local head = "SYNC2;"..self:GetBossRef(bossName)..";"..itemID..";"..version..";"
    -- запас: префикс + табуляция + ";<число>" для счётчика невлезших
    local budget = self.SYNC_MAX_BYTES - #self.prefix - 1 - #head - 5
    local parts, used = {}, 0
    for _, bid in ipairs(sorted) do
        local str = bid.player..":"..bid.amount..(bid.isOffspec and "*" or "")
        local cost = #str + (#parts > 0 and 1 or 0)
        if used + cost > budget then break end
        parts[#parts + 1] = str
        used = used + cost
    end
    local message = head..table.concat(parts, ",")
    local omitted = #sorted - #parts
    if omitted > 0 then message = message..";"..omitted end
    return message, #parts
end

-- Запрос своих данных у текущего ЛМ (не-ЛМ вызывает при входе в мир и
-- при обнаружении нового ЛМ): шлёт LM_REQUEST + CHECK_VERSION + HELLO
-- (с именем выбранного босса, если есть). Через 8 сек проверяет по
-- флагам receivedSync/receivedAck, дошёл ли ответ — только для Debug-лога.
function auction:RequestDataFromLM()
    if self:IsLootMaster() then 
        self:Debug("Я лутер, запрос игнорируется")
        return 
    end
    self:Debug("Запрос данных у лутера")
    self.receivedItems = {}
    self:MarkReconcile(self.selectedBoss)
    self.receivedSync = false
    self.receivedAck = false
    self:SendToLootMaster("LM_REQUEST", 2, "LM_REQUEST")
    self:SendToLootMaster("CHECK_VERSION", 2, "CHECK_VERSION")
    local bossParam = ""
    if self.selectedBoss then
        bossParam = ";"..self.selectedBoss
    end
    self:SendToLootMaster("HELLO"..bossParam, 2, "HELLO")
    self:ScheduleTimer(function()
        if not self.receivedSync and not self.receivedAck then
            self:Debug("Не удалось получить данные от лутера")
        else
            self:Debug("Данные успешно получены")
        end
    end, 8)
end

-- ======================
-- Явка на босса (хочу бить / отдохнуть)
-- ======================
function auction:BroadcastSignup(bossName, category, playerName, state)
    local msg = "SIGNUP;"..bossName..";"..category..";"..playerName..";"..(state and "1" or "0")
    -- ключ: пара быстрых нажатий подряд сольётся в одно сообщение с последним состоянием
    self:Send(msg, "RAID", nil, 1, "SIGNUP:"..bossName..":"..category..":"..playerName)
end

-- Приём чужой явки — просто применяет присланное состояние (ApplySignup), без проверки прав отправителя (явка не требует роли ЛМ).
function auction:Handle_SIGNUP(rest, sender)
    local bossName, category, playerName, stateStr = rest:match("([^;]+);([^;]+);([^;]+);([^;]+)")
    if not (bossName and category and playerName and stateStr) then
        self:Debug("Ошибка парсинга SIGNUP: "..rest)
        return
    end
    self:ApplySignup(bossName, category, playerName, stateStr == "1")
end

-- ======================
-- Обработчики сообщений
-- ======================
function auction:HandleMessage(msg, sender)
    if not msg or msg == "" then return end
    local cmd, rest = msg:match("^([%w_]+);?(.*)")
    if not cmd then
        self:Debug("Не удалось определить команду из: "..msg)
        return
    end
    local handler = self["Handle_"..cmd]
    if handler then
        handler(self, rest, sender)
    else
        self:Debug("Неизвестная команда: "..cmd)
    end
end

-- Ставка от игрока (только ЛМ обрабатывает). amount == 0 значит "отказ от ставки".
function auction:Handle_BID(rest, sender)
    if not self:IsLootMaster() then 
        self:Debug("Игнорируем BID, я не лутер")
        return 
    end
    if self.bidsLocked then
        self:Debug("Блокировка активна, ставка отклонена")
        self:Send("LOCKED", "WHISPER", sender, 1, "LOCKED:"..sender, 5)
        return
    end
    local bossName, itemID, playerName, amount, isOffspec = rest:match("([^;]+);([^;]+);([^;]+);([^;]+);(.*)")
    if not (bossName and itemID and playerName and amount) then 
        bossName, itemID, playerName, amount = rest:match("([^;]+);([^;]+);([^;]+);([^;]+)")
        isOffspec = "false"
    end
    if not (bossName and itemID and playerName and amount) then 
        self:Debug("Ошибка парсинга BID: "..rest)
        return 
    end
    itemID = tonumber(itemID)
    amount = tonumber(amount)
    if not itemID or not amount then
        self:Debug("Ошибка парсинга BID (не число): "..rest)
        return
    end
    local isOffspecBool = (isOffspec == "true")

    -- Резерв: на предмет, проданный заранее, ставки не принимаются (снять свою ставку, amount = 0, можно).
    if amount and amount > 0 and self:IsReserved(bossName, itemID) then
        self:Debug("Ставка от "..playerName.." на зарезервированный предмет "..itemID.." отклонена")
        self:Send("RESERVED;"..bossName..";"..itemID, "WHISPER", sender, 1, "RESERVED:"..sender..":"..bossName..":"..itemID, 5)
        return
    end
    
    self:Debug("Обработка BID: "..playerName.." "..amount.." на "..bossName.." "..itemID.." (офф-спек: "..tostring(isOffspecBool)..")")
    if amount == 0 then
        if self.bids[bossName] and self.bids[bossName][itemID] then
            for i, bid in ipairs(self.bids[bossName][itemID]) do
                if bid.player == playerName then
                    table.remove(self.bids[bossName][itemID], i)
                    break
                end
            end
        end
        self:UpdateSortedBids(bossName, itemID)
        self:UpdateBidCaches(bossName, itemID)
        self:QueueSync(bossName, itemID)
        if bossName == self.selectedBoss then
            if not self:RefreshRowForItem(itemID) then
                self:RequestRefresh()
            end
        end
        self:FavoritesBidsChanged(bossName, itemID)
        self:CheckIfOutbid(bossName, itemID)
        self:Debug("Отказ от ставки обработан")
        return
    end
    self.bids[bossName] = self.bids[bossName] or {}
    self.bids[bossName][itemID] = self.bids[bossName][itemID] or {}
    local existingBid
    for _, bid in ipairs(self.bids[bossName][itemID]) do
        if bid.player == playerName then
            existingBid = bid
            break
        end
    end
    if existingBid then
        existingBid.amount = amount
        existingBid.isOffspec = isOffspecBool
    else
        table.insert(self.bids[bossName][itemID], {player = playerName, amount = amount, isOffspec = isOffspecBool})
    end
    self:UpdateSortedBids(bossName, itemID)
    self:UpdateBidCaches(bossName, itemID)
    self:QueueSync(bossName, itemID)
    if bossName == self.selectedBoss then
        if not self:RefreshRowForItem(itemID) then
            self:RequestRefresh()
        end
    end
    self:FavoritesBidsChanged(bossName, itemID)
    self:CheckIfOutbid(bossName, itemID)
    -- BIDOK только очищает поле ввода у ставившего (само состояние приходит в SYNC2), поэтому
    -- при заторе в очереди его можно выбросить (ttl 4 сек)
    self:Send("BIDOK;"..amount..";"..playerName..";"..bossName..";"..itemID, "WHISPER", sender, 1, "BIDOK:"..sender..":"..bossName..":"..itemID, 4)
    self:Debug("Ставка обработана, отправлен SYNC")
end

-- Приём полных данных по предмету от ЛМ (см. подробный разбор "or
-- senderIsLM" чуть ниже, у самой проверки версии).
function auction:Handle_SYNC(rest, sender)
    -- Старый формат (до 3.5.2): SYNC;босс;itemID;игрок:сумма:флаг,...;версия
    local parts = { strsplit(";", rest) }
    local bossName = parts[1]
    local itemID = tonumber(parts[2])
    local bidsPart = parts[3] or ""
    local version = tonumber(parts[4]) or 0
    if not bossName or not itemID then
        self:Debug("Ошибка парсинга SYNC: "..rest)
        return 
    end
    local newBids = {}
    for bidStr in bidsPart:gmatch("([^,]+)") do
        local p = { strsplit(":", bidStr) }
        local amount = tonumber(p[2])
        if p[1] and amount then
            table.insert(newBids, {player = p[1], amount = amount, isOffspec = (p[3] == "1")})
        end
    end
    self:ApplySync(bossName, itemID, newBids, version, sender)
end

-- Новый формат: SYNC2;босс;itemID;версия;игрок:сумма[*],...[;невлезло]
function auction:Handle_SYNC2(rest, sender)
    local parts = { strsplit(";", rest) }
    local bossName = self:ResolveBossRef(parts[1])
    local itemID = tonumber(parts[2])
    local version = tonumber(parts[3]) or 0
    local bidsPart = parts[4] or ""
    if not bossName or not itemID then
        self:Debug("Ошибка парсинга SYNC2: "..rest)
        return
    end
    local newBids = {}
    for bidStr in bidsPart:gmatch("([^,]+)") do
        local player, amountStr = bidStr:match("^(.-):([%d%.]+)%*?$")
        local amount = tonumber(amountStr)
        if player and player ~= "" and amount then
            table.insert(newBids, {player = player, amount = amount, isOffspec = (bidStr:sub(-1) == "*")})
        end
    end
    self:ApplySync(bossName, itemID, newBids, version, sender, tonumber(parts[5]))
end

-- Применяет принятый список ставок (общая часть SYNC и SYNC2).
-- omitted — сколько ставок отправитель не поместил в сообщение (только SYNC2).
function auction:ApplySync(bossName, itemID, newBids, version, sender, omitted)
    self:Debug("Получен SYNC для босса "..bossName..": "..itemID.." версия "..version.." от "..sender..(omitted and (" (ещё ставок: "..omitted..")") or ""))
    self.receivedSync = true
    local isLootMaster = self:IsLootMaster()
    local senderIsLM = (sender == self.lastLM)
    if isLootMaster then
        self:Debug("Я лутер, игнорирую SYNC от "..sender)
        return
    elseif not senderIsLM then
        self:Debug("Игнорируем SYNC от не-Loot Master: "..tostring(sender).." (ожидался "..tostring(self.lastLM)..")")
        return
    end
    local lastVersion = self:GetLastVersion(bossName, itemID)
    -- ВАЖНО: "or senderIsLM" — осознанное решение, не баг. Раньше были проблемы
    -- с версированием (застревание на старой версии при обрывах синхронизации),
    -- поэтому текущему ЛМ (senderIsLM) данные принимаются безусловно, даже если
    -- версия не выше нашей — источник истины важнее номера версии. Не убирать
    -- это условие "ради чистоты" без понимания, почему оно тут появилось.
    if version > lastVersion or senderIsLM then
        if version <= lastVersion and senderIsLM then
            self:Debug("Принимаем данные от лутера с версией "..version.." (моя версия "..lastVersion..")")
        end
        self:SetLastVersion(bossName, itemID, version)
        self.receivedItems[itemID] = true
        self.bids[bossName] = self.bids[bossName] or {}
        self.bids[bossName][itemID] = newBids
        self:UpdateSortedBids(bossName, itemID)
        self:UpdateBidCaches(bossName, itemID)
        if self.selectedBoss == bossName then
            if not self:RefreshRowForItem(itemID) then
                self:RequestRefresh()
            end
        end
        self:FavoritesBidsChanged(bossName, itemID)
        self:CheckIfOutbid(bossName, itemID)
        self:Debug("SYNC для босса "..bossName.." обработан, ставок: "..#newBids)
    else
        self:Debug("Игнорируем SYNC с версией "..version.." <= "..lastVersion)
    end
end

-- Запрос данных от игрока (только ЛМ отвечает): либо по конкретному боссу
-- (rest = имя босса), либо "_ACK" — это подтверждение, не запрос.
function auction:Handle_HELLO(rest, sender)
    if rest == "_ACK" then
        self:Debug("Получено HELLO_ACK, обрабатываем как подтверждение")
        self.receivedAck = true
        return
    end
    local requestedBoss = rest
    if requestedBoss == "" then requestedBoss = nil end
    self:Debug("Получен HELLO от "..sender.." для босса "..(requestedBoss or "всех"))
    if not self:IsLootMaster() then 
        self:Debug("Игнорируем HELLO, я не лутер")
        return 
    end
    self:QueueLMReply("hello", sender, requestedBoss)
end

-- ЛМ отвечает на HELLO / LM_REQUEST / CHECK_VERSION НЕ каждому по отдельности,
-- а одним общим ответом в рейд: запросы, пришедшие за LM_REPLY_DELAY секунд,
-- копятся и обрабатываются разом (FlushLMReplies). Иначе при сборе рейда или
-- смене ЛМ 25 игроков одновременно спрашивают ЛМ, и он отвечает каждому
-- несколькими сообщениями — на этом сервер и мутит. Теперь число сообщений
-- зависит от числа предметов с ставками, а не от числа игроков.
local LM_REPLY_DELAY = 1.0

function auction:QueueLMReply(kind, name, boss)
    if not self:IsLootMaster() then return end
    local p = self.lmReplyPending
    if not p then
        p = { hello = {} }
        self.lmReplyPending = p
    end
    if kind == "hello" then
        p.hello[name] = boss or false
    elseif kind == "lm" then
        p.lm = true
    elseif kind == "versions" then
        p.versions = true
    end
    if not self.lmReplyTimer then
        self.lmReplyTimer = true
        self:ScheduleTimer(function() self:FlushLMReplies() end, LM_REPLY_DELAY)
    end
end

function auction:FlushLMReplies()
    local p = self.lmReplyPending
    self.lmReplyPending = nil
    self.lmReplyTimer = nil
    if not p or not self:IsLootMaster() then return end

    if p.lm then
        self:Send("LM_RESPONSE;"..UnitName("player"), "RAID", nil, 2, "LM_RESPONSE")
    end

    if p.versions then
        -- список версий по предметам; в одно сообщение влезает не всё — лишнее
        -- отбрасываем (ЛМ-данные клиенты всё равно принимают безусловно)
        local msg = "VERSIONS"
        local limit = self.SYNC_MAX_BYTES - #self.prefix - 1
        for versionKey, version in pairs(self.dataVersions) do
            local part = ";"..versionKey..":"..version
            if #msg + #part > limit then break end
            msg = msg..part
        end
        self:Send(msg, "RAID", nil, 2, "VERSIONS")
    end

    if next(p.hello) then
        local bosses = {}
        for name, requested in pairs(p.hello) do
            if requested then
                bosses[requested] = true
            elseif self.selectedBoss then
                bosses[self.selectedBoss] = true
            else
                for bossName in pairs(self.bids) do bosses[bossName] = true end
            end
        end
        local sentAny = false
        for bossName in pairs(bosses) do
            for itemID, bidsForItem in pairs(self.bids[bossName] or {}) do
                if #bidsForItem > 0 then
                    self:SendSyncImmediate(bossName, itemID, 2, true)
                    sentAny = true
                end
            end
        end
        -- Игрокам, спросившим босса, по которому у ЛМ ничего нет, — персональный END
        -- (чтобы они сбросили устаревшее у себя; рейду END слать нельзя — он
        -- очищает и явку)
        for name, requested in pairs(p.hello) do
            if requested then
                local hasData = false
                for _, bidsForItem in pairs(self.bids[requested] or {}) do
                    if #bidsForItem > 0 then hasData = true break end
                end
                if not hasData then
                    self:Send("END;"..requested, "WHISPER", name, 2, "END:"..requested..":"..name)
                end
            end
        end
        self:QueueReserveBroadcast()   -- списку резерва нужна одна рассылка на всех
        self:Send(function() return "LOCK;"..tostring(self.bidsLocked) end, "RAID", nil, 2, "LOCK")
        self:Send("HELLO_ACK", "RAID", nil, 3, "HELLO_ACK")
        if sentAny then self:Send("SYNC_COMPLETE", "RAID", nil, 3, "SYNC_COMPLETE") end
    end
end

-- Подтверждение от ЛМ, что мой HELLO дошёл — выставляет self.receivedAck (только для Debug-диагностики зависшей синхронизации).
function auction:Handle_HELLO_ACK(rest, sender)
    self.receivedAck = true
    self:Debug("Получено подтверждение HELLO_ACK от "..sender)
    -- Сверка: ЛМ присылает SYNC только по предметам, где есть ставки. Ставки,
    -- сохранённые у меня с прошлой сессии, но которых у ЛМ уже нет, нужно убрать.
    -- Запас 1.5 сек — на случай, если часть SYNC придёт уже после ACK.
    if self.reconcileBoss and sender == self.lastLM and not self:IsLootMaster() then
        local boss = self.reconcileBoss
        self.reconcileBoss = nil
        self:ScheduleTimer(function() self:ReconcileBossBids(boss) end, 1.5)
    end
end

-- Готовит сверку ставок босса перед отправкой HELLO ЛМ. Без имени босса сверку
-- не делаем (ЛМ в этом случае шлёт данные по своему выбранному боссу, а какой
-- он — клиенту неизвестно).
function auction:MarkReconcile(bossName)
    if bossName and self.bosses[bossName] then
        self.reconcileBoss = bossName
        self.receivedItems = {}
    else
        self.reconcileBoss = nil
    end
end

-- Убирает локальные ставки по предметам босса, которых ЛМ не прислал в ответ на
-- HELLO. Страховка от потерянных сообщений: если от ЛМ не пришло НИ ОДНОГО
-- предмета этого босса — ничего не трогаем (пустой босс обрабатывает персональный END).
function auction:ReconcileBossBids(bossName)
    if self:IsLootMaster() or not self.bosses[bossName] then return end
    local list = self.bosses[bossName]
    local gotAny = false
    for _, itemID in ipairs(list) do
        if self.receivedItems[itemID] then gotAny = true break end
    end
    if not gotAny then return end
    local bossBids = self.bids[bossName]
    if not bossBids then return end
    local removed = 0
    for _, itemID in ipairs(list) do
        if not self.receivedItems[itemID] and bossBids[itemID] and #bossBids[itemID] > 0 then
            bossBids[itemID] = {}
            self:UpdateSortedBids(bossName, itemID)
            self:UpdateBidCaches(bossName, itemID)
            removed = removed + 1
        end
    end
    if removed > 0 then
        self:Debug("Сверка: убрано устаревших ставок по предметам: "..removed.." ("..bossName..")")
        if self.selectedBoss == bossName then self:RequestRefresh() end
    end
end

-- --- Поиск лутера (кто ЛМ) ---
function auction:Handle_LM(rest, sender)
    self:Debug("Получено LM от "..sender)
    if not self:IsLootMaster() then
        self.lastLM = sender
        self:MarkReconcile(self.selectedBoss)
        local bossParam = ""
        if self.selectedBoss then
            bossParam = ";"..self.selectedBoss
        end
        self:Send("HELLO"..bossParam, "WHISPER", sender, 2, "HELLO")
    end
end

-- Кто-то спрашивает "кто лутер?" (WHISPER мне) — если это я, отвечаю LM_RESPONSE.
function auction:Handle_LM_REQUEST(rest, sender)
    self:Debug("Получен LM_REQUEST от "..sender)
    if self:IsLootMaster() then
        self:QueueLMReply("lm")
    end
end

-- Ответ на мой LM_REQUEST — sender и есть ЛМ, запоминаем как self.lastLM (та же логика доверия, что и в Handle_LM).
function auction:Handle_LM_RESPONSE(rest, sender)
    local lmName = rest
    self.lastLM = lmName ~= "" and lmName or sender
    self:Debug("Лутер найден: "..lmName)
end

-- --- Версии ДАННЫХ по предметам (не путать с версией самого аддона —
-- за неё отвечают MY_VERSION/BroadcastMyVersion выше). Тут version — это
-- счётчик изменений конкретного bossName:itemID, растёт при каждой ставке,
-- нужен только чтобы отличить свежие данные от устаревших при синхронизации ---
function auction:Handle_CHECK_VERSION(rest, sender)
    self:Debug("Получен CHECK_VERSION от "..sender)
    if self:IsLootMaster() then
        self:QueueLMReply("versions")
    end
end

-- Ответ ЛМ на мой CHECK_VERSION — список версий данных по предметам, кладёт их в self.dataVersions через NormalizeVersionTable.
function auction:Handle_VERSIONS(rest, sender)
    self:Debug("Получены версии от лутера: "..rest)
    local needUpdate = false
    for bossVersion in rest:gmatch("([^;]+)") do
        local bossName, itemID, version = bossVersion:match("^(.*):(%d+):(%d+)$")
        if bossName and itemID and version then
            itemID = tonumber(itemID)
            version = tonumber(version)
            local myVersion = self:GetLastVersion(bossName, itemID)
            if version > myVersion then
                needUpdate = true
                self:Debug("Босс "..bossName..": версия лутера "..version.." > моей "..myVersion)
            end
        end
    end
    if needUpdate then
        self:MarkReconcile(self.selectedBoss)
        local bossParam = ""
        if self.selectedBoss then
            bossParam = ";"..self.selectedBoss
        end
        self:SendToLootMaster("HELLO"..bossParam, 2, "HELLO")
    end
end

-- Подтверждение от ЛМ, что моя ставка принята — печатает в чат подтверждение игроку.
function auction:Handle_BIDOK(rest, sender)
    local amount, playerName, bossName, itemID = rest:match("([^;]+);([^;]+);([^;]+);([^;]+)")
    if not amount then amount = rest end
    if not self:IsLootMaster() then
        --DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[EPBA]|r Ставка "..amount.." от "..playerName.." принята")
    end
    if auction.bidBox then
        auction.bidBox:SetText("")
    end
    if auction.favBidBox then auction.favBidBox:SetText("") end   -- поле ставки на вкладке «Избранное»
end

-- Сигнал "синхронизация от ЛМ завершена" — просто финальный Debug-лог/флаг, данные уже применены по ходу отдельных SYNC.
function auction:Handle_SYNC_COMPLETE(rest, sender)
    self.receivedSync = true
    self:Debug("Синхронизация завершена")
end

-- Применяет очистку ставок+явки по боссу, ПРИШЕДШУЮ ИЗВНЕ (Handle_END/
-- Handle_END_ALL) — в отличие от ClearBossLocal в ui.lua (которым сам ЛМ
-- инициирует очистку), эта версия не увеличивает dataVersion, только
-- зеркалит уже принятое решение ЛМ.
function auction:ClearBossLocal_Remote(bossName)
    self.bids[bossName] = {}
    self:ResetOutbidNotified(bossName)   -- после очистки новое перебитие снова должно уведомить
    self.signups = self.signups or {}
    self.signups[bossName] = nil
    if self.bosses[bossName] then
        for _, itemID in ipairs(self.bosses[bossName]) do
            self:UpdateSortedBids(bossName, itemID)
            self:UpdateBidCaches(bossName, itemID)
            local key = self:GetVersionKey(bossName, itemID)
            if key then
                self.lastVersions[key] = nil
                if not self:IsLootMaster() then
                    self.dataVersions[key] = nil
                end
            end
        end
    end
end

-- Приём очистки ставок по одному боссу (rest = имя босса) — от ЛМ, без проверки отправителя.
function auction:Handle_END(rest, sender)
    local bossName = rest
    self:ClearBossLocal_Remote(bossName)
    if self.selectedBoss == bossName then
        self:RequestRefresh()
        self:RefreshSignupButtons()
    end
    self:RequestSaveData()
  end

-- Приём очистки ставок по всем боссам сразу — от ЛМ, без проверки отправителя.
function auction:Handle_END_ALL(rest, sender)
    for bossName in pairs(self.bosses) do
        self:ClearBossLocal_Remote(bossName)
    end
    if self.selectedBoss then
        self:RequestRefresh()
        self:RefreshSignupButtons()
    end
    self:RequestSaveData()
end

-- Приём блокировки/разблокировки ставок от ЛМ (rest = "true"/"false") — обновляет self.bidsLocked и чекбокс в UI.
function auction:Handle_LOCK(rest, sender)
    self:Debug("LOCK получен, rest='"..tostring(rest).."'")
    local cleanRest = rest:gsub("%s+", "")
    local state = (cleanRest == "true")
    self:Debug("state="..tostring(state))
    if self:IsLootMaster() then
        self:Debug("Я лутер, игнорирую свой LOCK")
        return
    end
    self:SetBidsLocked(state)
end

-- Ответ от ЛМ на мою попытку сделать ставку во время блокировки — просто печатает предупреждение в чат.
function auction:Handle_LOCKED(rest, sender)
    if not self:IsLootMaster() then
        DEFAULT_CHAT_FRAME:AddMessage("|cffff0000[EPBA]|r Ставки заблокированы лутером!")
    end
end

-- ======================
-- Проверка, перебита ли ставка текущего игрока
-- ======================
function auction:CheckIfOutbid(bossName, itemID)
    local playerName = UnitName("player")
    if not playerName then return end
    
    local key = bossName .. ":" .. itemID
    local maxBid = self.maxBidCache[key] or 0
    local myBid = self.myBidCache[key] or 0

    -- Одно уведомление на одно перебитие: флаг outbidNotified[key] живёт, пока игрок не
    -- вернёт лидерство (или ставок на предмет не останется), и больше нигде не сбрасывается.
    -- Повторные SYNC/ставки других игроков по этому предмету молчат.
    if maxBid == 0 or (myBid > 0 and myBid >= maxBid) then
        self.outbidNotified[key] = nil   -- ставок нет (таблицу очистили) либо я снова лидирую
        return
    end
    if myBid == 0 then
        -- У меня нет ставки (сам снял, либо в SYNC её временно не оказалось): не перебит,
        -- но флаг не трогаем, иначе следующий SYNC с моей ставкой уведомил бы повторно.
        return
    end

    self.outbidThrottle = self.outbidThrottle or {}
    local now = GetTime()
    if self.outbidThrottle[key] and now - self.outbidThrottle[key] < 2 then
        return
    end
    self.outbidThrottle[key] = now

    if not self.outbidNotified[key] then
        self.outbidNotified[key] = true
        local itemName = self:GetCachedItemName(itemID, bossName)
        local topPlayer = "???"
        local bids = self.bids[bossName] and self.bids[bossName][itemID]
        if bids then
            for _, bid in ipairs(bids) do
                if bid.amount == maxBid then
                    topPlayer = bid.player
                    break
                end
            end
        end
        local message = string.format("Вашу ставку на %s перебил %s (%s EP)!", itemName, topPlayer, self:FormatNumber(maxBid))
        local mode = self.db.general.outbidNotify or "screen"   -- screen | chat | both | none
        if mode == "screen" or mode == "both" then
            UIErrorsFrame:AddMessage(message, 1.0, 0.5, 0.0, 5)
        end
        if mode == "chat" or mode == "both" then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff8000[EPBA]|r "..message)
        end
        self:PlayOutbidSound()
    end
end
