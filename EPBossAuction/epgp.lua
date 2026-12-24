local auction = EPBossAuction

-- ======================
-- Режим разработчика: виртуальный EPGP
-- ======================
-- Включается галочкой «Режим разработчика» в настройках. Позволяет проверять
-- интерфейс и сценарии без установленного EPGP: у всех игроков есть
-- виртуальный запас ЕП, начисления и списания меняют только эту таблицу в
-- памяти и никуда не сохраняются/не отправляются. При выключении режима
-- lookup снова идёт в настоящий EPGP-аддон.
local DEV_MOCK_EP = 10000

function auction:GetDevEPGP()
    if self.devEPGPData then return self.devEPGPData end
    local mock = { players = {}, defaultEP = DEV_MOCK_EP }

    function mock:GetEPGP(name)
        if not name or name == "" then return nil end
        local d = self.players[name]
        local ep, main = self.defaultEP, nil
        if type(d) == "table" then
            ep = tonumber(d.ep or d.EP) or ep
            main = d.main
        elseif type(d) == "number" then
            ep = d
        end
        return ep, 0, main
    end

    function mock:IncEPBy(name, reason, delta)
        if not name or name == "" then return nil end
        local d = self.players[name]
        local main = (type(d) == "table" and d.main) or name
        local cur = self.players[main]
        local ep
        if type(cur) == "table" then ep = tonumber(cur.ep or cur.EP) or self.defaultEP
        else ep = tonumber(cur) or self.defaultEP end
        ep = math.max(0, math.floor(ep + (tonumber(delta) or 0)))
        self.players[main] = { ep = ep, gp = 0 }
        if main == UnitName("player") then
            auction.myEP = ep
        elseif auction.SetCachedPlayerEP then
            auction:SetCachedPlayerEP(main, ep)
        end
        if name ~= main and auction.SetCachedPlayerEP then auction:SetCachedPlayerEP(name, ep) end
        return main
    end

    function mock:CanIncEPBy(reason, amount) return true end

    function mock:IncMassEPBy(reason, amount)
        local names, seen = {}, {}
        local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
        for i = 1, n do
            local name = GetRaidRosterInfo and GetRaidRosterInfo(i)
            if not name and UnitName then name = UnitName("raid"..i) or UnitName("party"..i) end
            if name and not seen[name] then
                seen[name] = true
                names[#names + 1] = name
            end
        end
        if #names == 0 then names[1] = UnitName("player") end
        for _, name in ipairs(names) do self:IncEPBy(name, reason, amount) end
        return true
    end

    function mock:GetNumMembersInAwardList()
        local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
        return math.max(1, n)
    end

    function mock:Update() end

    self.devEPGPData = mock
    return mock
end

-- Единая точка выбора источника ЕП. В обычном режиме — установленный EPLedger
-- (или другой EPGP-совместимый аддон),
-- в режиме разработчика — виртуальная таблица выше.
function auction:GetEPGPTable()
    if self:IsDeveloperMode() then return self:GetDevEPGP() end
    return EPLedger or EPGP or EPGP_Auction or CEPGP or EPGPCore
end

-- ============================================================
-- epgp.lua — мост к внешнему EPGP-аддону
-- ============================================================
-- EPBossAuction сам не считает EP/GP — эти цифры берутся из
-- ДРУГОГО установленного у игрока аддона (EPLedger, EPGP, EPGP_Auction,
-- CEPGP или EPGPCore — под разными именами по факту один и тот же
-- класс аддонов). Т.к. у них может отличаться API, код пробует
-- по очереди несколько способов получить EP игрока:
--   1) epgpTable:GetEPGP(playerName) — основной, современный способ
--   2) epgpTable.db.profile.players[playerName].EP — прямой доступ
--      к SavedVariables EPGP, если метода GetEPGP нет
--   3) epgpTable:GetEP(playerName) — старый/альтернативный метод
-- Если ни один не сработал — EP считается неизвестным, игроку
-- показывается предупреждение в чат (см. DoUpdateMyEP/ForceEPUpdate).
--
-- Твинки: если EPGP-аддон возвращает поле "main" (это твинк такого-то
-- мейна), EP берётся у мейна, а не у самого твинка — так у альтов
-- показывается тот же банк EP, что и у основного персонажа.
--
-- GetMainName(имя) — мейн игрока (для вкладки Attendance, учёт по мейнам).
--
-- FindEPGP() — отладочная функция (сканирует _G в поисках подходящих
-- таблиц), в обычной работе аддона не вызывается.
-- ============================================================

-- Точка входа для получения своего EP: находит установленный EPGP-аддон,
-- при наличии метода Update() дёргает его принудительное обновление,
-- затем через 1 сек (даём EPGP время пересчитаться) вызывает DoUpdateMyEP.
-- Если EPGP-аддон вообще не найден — сразу пишет об этом в текст ЕП в окне.
function auction:UpdateMyEP()
    -- myEP НЕ обнуляем: до получения нового значения остаётся прежнее, иначе на
    -- каждом загрузочном экране максимальная ставка на 1-2 сек падала бы до 0.
    self.myEP = tonumber(self.myEP) or 0
    local epgpTable = self:GetEPGPTable()
    if not epgpTable then
        self:Debug("EPGP аддон не найден!")
        if self.frame and self.frame:IsShown() then
            self.myEPText:SetText("Ваш ЕП: EPGP не найден")
        end
        return
    end
    self:Debug("Найден EPGP аддон, получаем EP...")
    local playerName = UnitName("player")
    self:Debug("Игрок: "..playerName)
    if epgpTable.Update then
        epgpTable:Update()
        self:Debug("Принудительное обновление EPGP")
    end
    self:ScheduleTimer(function()
        self:DoUpdateMyEP(epgpTable, playerName)
    end, 1)
end

-- Единая функция получения EP игрока из внешнего EPGP-аддона (см. шапку файла).
-- Порядок: GetEPGP -> db.profile.players -> GetEP. Твинки: берётся EP мейна.
-- Возвращает число или nil, если игрок в EPGP не найден (это НЕ то же самое,
-- что EP = 0: nil означает «данных нет», 0 — «в EPGP есть, EP нулевой»).
function auction:ResolveEP(epgpTable, playerName)
    if not epgpTable or not playerName or playerName == "" then return nil end
    if epgpTable.GetEPGP then
        local ep, gp, main = epgpTable:GetEPGP(playerName)
        if ep then
            if type(main) == "string" and main ~= "" then
                local mainEP = epgpTable:GetEPGP(main)
                return tonumber(mainEP) or tonumber(ep) or 0
            end
            return tonumber(ep) or 0
        end
    end
    if epgpTable.db and epgpTable.db.profile and epgpTable.db.profile.players then
        local playerData = epgpTable.db.profile.players[playerName]
        if playerData then
            if playerData.main and playerData.main ~= "" then
                local mainData = epgpTable.db.profile.players[playerData.main]
                return tonumber(mainData and mainData.EP or playerData.EP) or 0
            end
            return tonumber(playerData.EP) or 0
        end
    end
    if epgpTable.GetEP then
        local ep = epgpTable:GetEP(playerName)
        if ep then return tonumber(ep) or 0 end
    end
    return nil
end

-- Фактическое получение EP (вызывается из UpdateMyEP через 1 сек). Если игрока
-- нет в EPGP — прежний myEP не затирается, игроку пишем об этом в чат и в окно.
function auction:DoUpdateMyEP(epgpTable, playerName)
    local ep = self:ResolveEP(epgpTable, playerName)
    if ep then
        self.myEP = ep
        self.myEPNotFound = false
        self:Debug("ИТОГОВЫЙ EP: "..ep)
        if self.frame and self.frame:IsShown() then
            self.myEPText:SetText("Ваш ЕП: "..self:FormatNumber(self.myEP))
        end
        return
    end
    self.myEPNotFound = true
    self:Debug("НЕ УДАЛОСЬ НАЙТИ EP для игрока "..playerName)
    if not self.myEPWarned then
        self.myEPWarned = true   -- один раз за сессию, не на каждом загрузочном экране
        DEFAULT_CHAT_FRAME:AddMessage("|cffff0000[EPBA]|r Не удалось получить ваш EP. Проверьте работу EPGP.")
    end
    if self.frame and self.frame:IsShown() then
        self.myEPText:SetText("Ваш ЕП: не найден в EPGP")
    end
end

-- Запускает периодический опрос EP (каждые self.epUpdateInterval секунд,
-- задаётся в core.lua) через CheckAndUpdateEP. Пересоздаёт таймер, если
-- вызвана повторно (например, при относоге аддона) — предыдущий отменяется.
function auction:StartEPUpdates()
    if self.epUpdateTimer then
        self:CancelTimer(self.epUpdateTimer)
    end
    local function updateFunc()
        auction:CheckAndUpdateEP()
        auction.epUpdateTimer = auction:ScheduleTimer(updateFunc, auction.epUpdateInterval)
    end
    self.epUpdateTimer = self:ScheduleTimer(updateFunc, self.epUpdateInterval)
    self:Debug("Запущено периодическое обновление EP (интервал "..self.epUpdateInterval.." сек)")
end

-- Троттлинг для периодического обновления (вызывается таймером из
-- StartEPUpdates): не даёт запустить ForceEPUpdate чаще раза в 2 сек и не
-- запускает второй параллельный запрос, пока предыдущий не завершился
-- (self.epUpdatePending). При успехе обновляет отображение EP и перепроверяет
-- текущую введённую ставку против нового лимита.
function auction:CheckAndUpdateEP()
    if self.epUpdatePending then return end
    self.epUpdatePending = true

    local now = GetTime()
    if now - self.lastEPUpdate < 2 then
        self.epUpdatePending = false
        return
    end

    self:ForceEPUpdate(function(success, newEP)
        if success then
            self:UpdateEPDisplay()
            self:CheckCurrentBidAgainstEP()
        end
        self.lastEPUpdate = GetTime()
        self.epUpdatePending = false
    end)
end

-- Перерисовывает текст "Ваш ЕП" и поле ставки, подсвечивая их красным,
-- если введённая сейчас ставка превышает текущий максимально допустимый
-- лимит (self:GetMaxBidAmount). Ничего не делает, если окно закрыто.
function auction:UpdateEPDisplay()
    if self.frame and self.frame:IsShown() and self.myEPText then
        self.myEPText:SetText("Ваш ЕП: "..self:FormatNumber(self.myEP))
        self:UpdateMaxBidDisplay()

        local currentBid = tonumber(self.bidBox:GetText()) or 0
        local isOffspec = self.offspecCheckbox and self.offspecCheckbox:GetChecked() or false
        local maxBid = self:GetMaxBidAmount(isOffspec)

        if currentBid > 0 and currentBid > maxBid then
            self.myEPText:SetTextColor(1, 0, 0)
            self.bidBox:SetTextColor(1, 0, 0)
        else
            self.myEPText:SetTextColor(1, 1, 1)
            self.bidBox:SetTextColor(1, 1, 1)
        end
    end
end

-- Заглушка-проверка: сейчас ничего не делает (подсветка уже покрыта в
-- UpdateEPDisplay), оставлена как точка расширения, если понадобится
-- отдельное поведение именно при обновлении EP (а не при вводе ставки).
function auction:CheckCurrentBidAgainstEP()
    local currentBid = tonumber(self.bidBox:GetText()) or 0
    if currentBid > 0 and currentBid > self.myEP then
        -- не выводим сообщение, только подсветка
    end
end

-- Немедленное (не по таймеру) обновление EP с колбэком callback(success,
-- newEP) по завершении. Защищено от повторного запуска флагом
-- self.isUpdatingEP, пока предыдущий вызов не завершился. Использует ту же
-- логику перебора API, что и DoUpdateMyEP, но продублированную инлайново
-- (исторически) и с колбэком вместо прямой записи в UI.
function auction:ForceEPUpdate(callback)
    -- Уже идёт обновление: не отбрасываем вызов, а ставим колбэк в очередь —
    -- он сработает по завершении (раньше ставка при этом молча терялась).
    -- Если флаг завис (>5 сек, например после ошибки), считаем его устаревшим.
    if self.isUpdatingEP and (GetTime() - (self.epUpdateStarted or 0)) < 5 then
        self:Debug("ForceEPUpdate уже выполняется, колбэк поставлен в очередь")
        if callback then
            self.epCallbacks = self.epCallbacks or {}
            table.insert(self.epCallbacks, callback)
        end
        return
    end
    self.isUpdatingEP = true
    self.epUpdateStarted = GetTime()
    self.epCallbacks = { callback }

    self:Debug("Принудительное обновление EP...")
    local epgpTable = self:GetEPGPTable()
    -- Сбрасывает флаг ДО вызова колбэков: ошибка в колбэке не должна оставить
    -- isUpdatingEP = true (иначе все следующие ставки молча отклонялись бы).
    local function finish(success, ep)
        local list = self.epCallbacks or {}
        self.epCallbacks = nil
        self.isUpdatingEP = false
        for _, cb in ipairs(list) do
            local ok, err = pcall(cb, success, ep)
            if not ok then self:Debug("ForceEPUpdate: ошибка колбэка: "..tostring(err)) end
        end
    end
    if not epgpTable then
        finish(false, 0)
        return
    end
    if epgpTable.Update then
        epgpTable:Update()
    end
    local playerName = UnitName("player")
    self:ScheduleTimer(function()
        local ok, newEP = pcall(function()
            local resolved = auction:ResolveEP(epgpTable, playerName)
            local newEP = resolved
            if resolved == nil then
                -- игрока нет в EPGP: оставляем прежнее значение, не затираем нулём
                newEP = tonumber(auction.myEP) or 0
                auction.myEPNotFound = true
            else
                auction.myEPNotFound = false
            end
            auction.myEP = newEP
            auction.lastEPUpdate = GetTime()

            auction:RefreshPlayerEPCache()

            if auction.frame and auction.frame:IsShown() then
                auction.myEPText:SetText("Ваш ЕП: "..auction:FormatNumber(newEP))
                auction:UpdateMaxBidDisplay()
                auction:UpdateBidRowColors()
            end
            return newEP
        end)
        if ok then
            auction:Debug("Принудительное обновление завершено, EP="..newEP)
            finish(true, newEP)
        else
            auction:Debug("ForceEPUpdate: ошибка обновления: "..tostring(newEP))
            finish(false, auction.myEP)
        end
    end, 0.5)
end

-- Отладочная команда (/epgpfind): сканирует все глобальные переменные в
-- поисках таблиц, чьё имя похоже на EPGP-аддон, и печатает в чат, какие
-- методы (GetEPGP/GetEP/db.profile.players) у них есть. Полезно, когда на
-- сервере стоит незнакомая версия EPGP и непонятно, через какой метод
-- этот файл должен получать EP — не вызывается в обычной работе аддона.
function auction:FindEPGP()
    self:Debug("=== ПОИСК EPGP АДДОНА ===")
    local found = false
    for k, v in pairs(_G) do
        if type(k) == "string" and (k:find("EPLedger") or k:find("EPGP") or k:find("Auction") or k:find("CEPGP")) then
            self:Debug("Найдена глобальная переменная: "..k)
            if type(v) == "table" then
                self:Debug("  Тип: таблица")
                if v.GetEPGP then
                    self:Debug("  Есть метод GetEPGP - ОСНОВНОЙ")
                    local playerName = UnitName("player")
                    local ep, gp, main = v:GetEPGP(playerName)
                    self:Debug("    Тест GetEPGP для "..playerName..": EP="..tostring(ep)..", GP="..tostring(gp)..", main="..tostring(main))
                end
                if v.GetEP then
                    self:Debug("  Есть метод GetEP")
                    local ep = v:GetEP(UnitName("player"))
                    self:Debug("    Тест GetEP: "..tostring(ep))
                end
                if v.db and v.db.profile and v.db.profile.players then
                    self:Debug("    Есть база данных игроков")
                end
                found = true
            end
        end
    end
    if not found then
        self:Debug("EPGP аддон не найден!")
        DEFAULT_CHAT_FRAME:AddMessage("|cffff0000[EPBA]|r EPGP аддон не найден!")
    end
    self:Debug("========================")
end

-- Мейн игрока по данным EPGP-аддона: если playerName — твинк, возвращает имя
-- его мейна, иначе nil (в том числе когда EPGP-аддона нет). Нужен вкладке
-- Attendance (attendance.lua), чтобы считать посещаемость по мейнам. Использует
-- те же два способа, что и получение EP: поле "main" в ответе GetEPGP и
-- db.profile.players[имя].main. Ответ кэшируется на 5 минут (в том числе
-- "не твинк"), ошибки EPGP-аддона не пробрасываются (pcall).
function auction:GetMainName(playerName)
    if not playerName or playerName == "" then return nil end

    self.mainNameCache = self.mainNameCache or {}
    local now = GetTime()
    local cached = self.mainNameCache[playerName]
    if cached and now - cached.t < 300 then
        return cached.main or nil
    end

    local main
    local epgpTable = self:GetEPGPTable()
    if epgpTable then
        if epgpTable.GetEPGP then
            local ok, _, _, m = pcall(function() return epgpTable:GetEPGP(playerName) end)
            if ok and type(m) == "string" and m ~= "" and m ~= playerName then main = m end
        end
        if not main and epgpTable.db and epgpTable.db.profile and epgpTable.db.profile.players then
            local data = epgpTable.db.profile.players[playerName]
            if data and type(data.main) == "string" and data.main ~= "" and data.main ~= playerName then
                main = data.main
            end
        end
    end

    self.mainNameCache[playerName] = { main = main or false, t = now }
    return main
end
