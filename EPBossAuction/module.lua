local auction = EPBossAuction

-- ============================================================
-- module.lua — реестр модулей и колбэков ядра
-- ============================================================
-- Ядро (папка EPBossAuction) — ставки, сеть, окно, EPGP, лут-мастер, настройки. Остальное — модули,
-- каждый в своей папке аддона со своим .toc и `## Dependencies: EPBossAuction`:
--   EPBossAuction_Attendance  Посещаемость (офицеры)
--   EPBossAuction_Stats       Статистика (офицеры)
--   EPBossAuction_Reserve     редактор резерва (офицеры); сам резерв и запрет ставок — в ядре
--   EPBossAuction_BiS         конструктор BiS-листов
--   EPBossAuction_Games       мини-игры (шахматы и другие)
-- Лаунчер ставит модуль только тогда, когда игрок установил его сам, и дальше обновляет;
-- поэтому ядро обязано работать без любого из модулей, а о доступных модулях рассказывать
-- (окно «Модули», /epba modules, одноразовая подсказка в чате).
--
-- Как подключается модуль (последний файл в .toc модуля):
--
--   EPBossAuction:RegisterModule("attendance", {
--       api      = EPBossAuction.MODULE_API,   -- версия API модулей, под которую написан модуль
--       title    = "Посещаемость",
--       version  = GetAddOnMetadata("EPBossAuction_Attendance", "Version"),
--       defaults = { attendance = { byMain = true } },   -- секции настроек (auction.db), опционально
--       onLoad   = function(db) end,    -- прочитать свои данные из EPBossAuctionDB (db), опционально
--       onSave   = function(db) end,    -- записать свои данные в db (зовётся из SaveData), опционально
--       callbacks = { EVENT = function(...) end },     -- подписки на события ядра, опционально
--       tabs     = { { key = ..., label = ..., ... } },     -- вкладки главного окна (см. tabs.lua)
--   })
--
-- Регистрироваться надо в КОНЦЕ списка файлов модуля: к этому моменту ядро уже загрузило
-- данные, и onLoad/вкладки создаются сразу, поэтому все функции модуля должны быть определены.
-- Данные модулей лежат в той же SavedVariable EPBossAuctionDB (своей у модулей нет);
-- ядро при сохранении не трогает чужие ключи, так что данные не пропадают, если модуль
-- удалили, и подхватываются, когда его поставят снова.
-- ============================================================

-- Версия API модулей. Растёт, когда меняется RegisterModule/RegisterTab/колбэки несовместимо.
-- Ядро и модули обновляются лаунчером независимо, поэтому модуль, написанный под другое API,
-- не загружается и пишет в чат, что именно обновить.
auction.MODULE_API = 1

auction.modules = {}          -- key -> def (загруженные модули)
auction.moduleProblems = {}   -- key -> текст, почему модуль не загрузился

-- ======================
-- Колбэки
-- ======================
-- События ядра для модулей: SAVE_DATA(db), LOOTLOG_CHANGED, COMBAT_START, COMBAT_END,
-- PLAYER_LOGOUT, WORLD_ENTER_SYNC, WINDOW_RESIZED, MODULE_LOADED(key).
-- Ошибка в колбэке одного модуля не мешает остальным: она уходит в обычный обработчик ошибок WoW.
local callbacks = {}

function auction:RegisterCallback(event, fn, owner)
    if type(event) ~= "string" or type(fn) ~= "function" then return end
    local list = callbacks[event]
    if not list then list = {}; callbacks[event] = list end
    list[#list + 1] = { fn = fn, owner = owner }
end

function auction:Fire(event, ...)
    local list = callbacks[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i].fn, ...)
        if not ok then geterrorhandler()(err) end
    end
end

-- ======================
-- Регистрация и запуск модулей
-- ======================
local pending = {}   -- модули, зарегистрированные раньше, чем ядро загрузило данные

local function InitModule(self, def)
    local ok, err = pcall(function()
        if def.defaults then
            for section, d in pairs(def.defaults) do
                self.db[section] = self:MergeDefaults(self.db[section], d)
            end
        end
        if def.onLoad then def.onLoad(self:GetDB()) end
        if def.onSave then self:RegisterCallback("SAVE_DATA", def.onSave, def) end
        if def.callbacks then
            for event, fn in pairs(def.callbacks) do self:RegisterCallback(event, fn, def) end
        end
        if def.tabs then
            for _, tab in ipairs(def.tabs) do self:RegisterTab(tab) end
        end
    end)
    if not ok then
        self.moduleProblems[def.key] = "ошибка при запуске: "..tostring(err)
        self:Say("Модуль «"..(def.title or def.key).."» не запустился: "..tostring(err), true)
        return false
    end
    self.modules[def.key] = def
    self:Fire("MODULE_LOADED", def.key)
    return true
end

-- Модули, заменённые другими: ключ -> что сказать игроку. Старая папка может остаться в AddOns
-- и без этого дала бы вторую вкладку рядом с новой.
local REPLACED_MODULES = {
    chess = "шахматы переехали в «Мини-игры»: удалите папку EPBossAuction_Chess и установите EPBossAuction_Games",
}

function auction:RegisterModule(key, def)
    if type(key) ~= "string" or type(def) ~= "table" then return false end
    if self.modules[key] then return false end
    for _, p in ipairs(pending) do if p.key == key then return false end end
    def.key = key
    if REPLACED_MODULES[key] then
        self.moduleProblems[key] = REPLACED_MODULES[key]
        self:Say("Модуль «"..(def.title or key).."» не загружен: "..self.moduleProblems[key], true)
        return false
    end
    if def.api ~= self.MODULE_API then
        self.moduleProblems[key] = "модуль написан под API "..tostring(def.api)..", а ядро даёт API "
            ..self.MODULE_API.." — обновите EPBossAuction и модуль через лаунчер"
        self:Say("Модуль «"..(def.title or key).."» не загружен: "..self.moduleProblems[key], true)
        return false
    end
    if self.fullyLoaded then return InitModule(self, def) end
    pending[#pending + 1] = def
    return true
end

-- Зовётся из events.lua, когда ядро загрузило настройки и данные: запускает модули, успевшие
-- зарегистрироваться раньше.
function auction:FlushModules()
    local list = pending
    pending = {}
    for _, def in ipairs(list) do InitModule(self, def) end
end

function auction:IsModuleLoaded(key)
    return self.modules[key] ~= nil
end

-- ======================
-- Известные модули
-- ======================
-- who: "все" или "офицеры". hasData(db) — есть ли в EPBossAuctionDB данные, которые без модуля
-- не видны (для подсказки после обновления ядра).
auction.knownModules = {
    { key = "attendance", folder = "EPBossAuction_Attendance", title = "Посещаемость", who = "офицеры",
      desc = "История посещаемости рейдов, отчёты, ручная запись, синхронизация между офицерами.",
      hasData = function(db) return type(db.attendance) == "table" and #db.attendance > 0 end },
    { key = "stats", folder = "EPBossAuction_Stats", title = "Статистика", who = "офицеры",
      desc = "Кто и что получил из добычи, сколько ЕП списано. Журнал выдач ведётся и без модуля.",
      hasData = function(db) return type(db.lootLog) == "table" and #db.lootLog > 0 end },
    { key = "reserve", folder = "EPBossAuction_Reserve", title = "Резерв (редактор)", who = "офицеры",
      desc = "Вкладка управления резервом предметов. Сам резерв и запрет ставок на него работают и без модуля." },
    { key = "bis", folder = "EPBossAuction_BiS", title = "BiS-листы", who = "все",
      desc = "Конструктор BiS-листов по классам и специализациям, заметки, экспорт и обмен ссылками в чате.",
      hasData = function(db) return type(db.bis) == "table" and type(db.bis.lists) == "table" and next(db.bis.lists) ~= nil end },
    { key = "games", folder = "EPBossAuction_Games", title = "Мини-игры", who = "все",
      desc = "Игры с другими игроками EPBossAuction (шахматы)." },
}

-- Одна строка в чат о модулях, которых нет, но которые игроку были бы нужны: у него остались
-- их данные, либо он офицер (вкладки офицерских модулей раньше были в аддоне сами). По
-- каждому модулю — один раз (EPBossAuctionDB.moduleNotice).
function auction:CheckModuleNotice()
    local db = self:GetDB()
    if type(db.moduleNotice) ~= "table" then db.moduleNotice = {} end
    local lines = {}
    for _, m in ipairs(self.knownModules) do
        if not self.modules[m.key] and not self.moduleProblems[m.key] and not db.moduleNotice[m.key] then
            local hasData = m.hasData and m.hasData(db)
            if hasData or (m.who == "офицеры" and self:HasOfficerAccess()) then
                lines[#lines + 1] = m.title..(hasData and " (ваши данные сохранены)" or "")
                db.moduleNotice[m.key] = true
            end
        end
    end
    if #lines > 0 then
        self:Say("Часть возможностей вынесена в отдельные модули, они не установлены: "..table.concat(lines, ", ")
            ..". Установите их в лаунчере (список — /epba modules).")
    end
end

-- Состояние модуля для окна «Модули»: text, r, g, b.
function auction:GetModuleStatus(m)
    local def = self.modules[m.key]
    if def then
        return "установлен"..(def.version and (" ("..def.version..")") or ""), 0.3, 0.9, 0.3
    end
    if self.moduleProblems[m.key] then return self.moduleProblems[m.key], 1, 0.5, 0.2 end
    local name, _, _, loadable, reason = GetAddOnInfo(m.folder)
    if name then
        return "установлен, но не загружен"..(reason and (": "..tostring(reason)) or ""), 1, 0.5, 0.2
    end
    return "не установлен", 0.6, 0.6, 0.6
end

-- ======================
-- Окно «Модули»
-- ======================
local ROW_H = 64

function auction:ShowModulesWindow()
    local known = self.knownModules
    if not self.modulesFrame then
        local c = self.theme.colors
        local frame = CreateFrame("Frame", "EPBossAuctionModulesFrame", UIParent)
        frame:SetSize(520, 96 + #known * ROW_H)
        frame:SetPoint("CENTER")
        self:SetupWindow(frame)
        self:SkinPanel(frame)
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
        tinsert(UISpecialFrames, "EPBossAuctionModulesFrame")

        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -14)
        title:SetText("Модули EPBossAuction")
        title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])

        local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hint:SetPoint("TOPLEFT", 18, -40)
        hint:SetWidth(484)
        hint:SetJustifyH("LEFT")
        hint:SetTextColor(0.6, 0.6, 0.6)
        hint:SetText("Модули ставятся отдельно, через лаунчер (ищите по названию папки). Ядро работает и без них, "..
            "а данные модулей сохраняются в аддоне и подхватываются после установки.")

        frame.rows = {}
        for i, m in ipairs(known) do
            local row = {}
            local y = -72 - (i - 1) * ROW_H
            row.name = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.name:SetPoint("TOPLEFT", 18, y)
            row.name:SetText(m.title.."  |cff999999("..m.who..")|r")
            row.status = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            row.status:SetPoint("TOPRIGHT", -18, y)
            row.desc = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.desc:SetPoint("TOPLEFT", 18, y - 16)
            row.desc:SetWidth(484)
            row.desc:SetJustifyH("LEFT")
            row.desc:SetText(m.desc.."\nПапка: |cffffd100"..m.folder.."|r")
            frame.rows[i] = row
        end

        local close = CreateFrame("Button", nil, frame)
        close:SetSize(110, 22)
        close:SetPoint("BOTTOM", 0, 14)
        close:SetText("Закрыть")
        close:SetNormalFontObject(GameFontNormal)
        self:SkinButton(close)
        close:SetScript("OnClick", function() frame:Hide() end)
        self.modulesFrame = frame
    end
    for i, m in ipairs(known) do
        local text, r, g, b = self:GetModuleStatus(m)
        local row = self.modulesFrame.rows[i]
        row.status:SetText(text)
        row.status:SetTextColor(r, g, b)
    end
    self.modulesFrame:Show()
end
