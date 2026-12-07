local auction = EPBossAuction

-- API модулей EPBossAuction для клиента WoW 3.3.5a (Interface 30300).
-- При несовместимом API модуль не запускается: ядро и отдельные папки
-- обновляются независимо через лаунчер.
auction.MODULE_API = 1
auction.modules = {}
auction.moduleProblems = {}

local callbacks = {}
local pending = {}

function auction:RegisterCallback(event, fn, owner)
    if type(event) ~= "string" or type(fn) ~= "function" then return false end
    local list = callbacks[event]
    if not list then
        list = {}
        callbacks[event] = list
    end
    list[#list + 1] = { fn = fn, owner = owner }
    return true
end

function auction:Fire(event, ...)
    local list = callbacks[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i].fn, ...)
        if not ok and type(geterrorhandler) == "function" then
            geterrorhandler()(err)
        end
    end
end

local function InitModule(self, def)
    local ok, err = pcall(function()
        if def.defaults then
            for section, defaults in pairs(def.defaults) do
                self.db[section] = self:MergeDefaults(self.db[section], defaults)
            end
        end
        if def.onLoad then def.onLoad(self:GetDB()) end
        if def.onSave then self:RegisterCallback("SAVE_DATA", def.onSave, def) end
        if def.callbacks then
            for event, fn in pairs(def.callbacks) do
                self:RegisterCallback(event, fn, def)
            end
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

function auction:RegisterModule(key, def)
    if type(key) ~= "string" or type(def) ~= "table" then return false end
    if self.modules[key] or self.moduleProblems[key] then return false end
    for _, item in ipairs(pending) do
        if item.key == key then return false end
    end

    def.key = key
    if def.api ~= self.MODULE_API then
        local message = "модуль рассчитан на API "..tostring(def.api)
            ..", ядро предоставляет API "..tostring(self.MODULE_API)
            ..". Обновите ядро и модуль через лаунчер."
        self.moduleProblems[key] = message
        self:Say("Модуль «"..(def.title or key).."» не загружен: "..message, true)
        return false
    end

    if self.fullyLoaded then return InitModule(self, def) end
    pending[#pending + 1] = def
    return true
end

function auction:FlushModules()
    local list = pending
    pending = {}
    for _, def in ipairs(list) do InitModule(self, def) end
end

function auction:IsModuleLoaded(key)
    return self.modules[key] ~= nil
end

auction.knownModules = {
    {
        key = "attendance", folder = "EPBossAuction_Attendance",
        title = "Посещаемость", who = "офицеры",
        desc = "История посещаемости рейдов, ручная запись и синхронизация между офицерами.",
        hasData = function(db)
            return type(db.attendance) == "table" and #db.attendance > 0
        end,
    },
    {
        key = "stats", folder = "EPBossAuction_Stats",
        title = "Статистика", who = "офицеры",
        desc = "История выдач, расходы ЕП и отчёты. Журнал выдач ведётся ядром и без модуля.",
        hasData = function(db)
            return type(db.lootLog) == "table" and #db.lootLog > 0
        end,
    },
    {
        key = "reserve", folder = "EPBossAuction_Reserve",
        title = "Резерв (редактор)", who = "офицеры",
        desc = "Вкладка редактирования резерва. Проверка резерва и блокировка ставок работают в ядре.",
    },
    {
        key = "bis", folder = "EPBossAuction_BiS",
        title = "BiS-листы", who = "все",
        desc = "Конструктор BiS-листов по классам и специализациям, заметки, экспорт и обмен.",
        hasData = function(db)
            return type(db.bis) == "table" and type(db.bis.lists) == "table"
                and next(db.bis.lists) ~= nil
        end,
    },
    {
        key = "minigames", folder = "EPBossAuction_MiniGames",
        title = "Мини-Игры", who = "все",
        desc = "Общий каталог игровых модулей: шахматы, карточные игры и другие мини-игры.",
    },
    {
        key = "chess", folder = "EPBossAuction_Chess",
        title = "Шахматы", who = "все",
        desc = "Шахматные партии один на один с игроками EPBossAuction.",
    },
    {
        key = "durak", folder = "EPBossAuction_Durak",
        title = "Подкидной дурак", who = "все",
        desc = "Классический подкидной дурак с колодой 36 карт и игрой до шести участников.",
    },
}

function auction:CheckModuleNotice()
    local db = self:GetDB()
    if type(db.moduleNotice) ~= "table" then db.moduleNotice = {} end
    local missing = {}

    for _, mod in ipairs(self.knownModules) do
        -- В 3.3.5a GetAddOnInfo принимает индекс аддона, а не его имя.
        local installed = false
        if type(GetNumAddOns) == "function" and type(GetAddOnInfo) == "function" then
            for index = 1, GetNumAddOns() do
                local addonName = GetAddOnInfo(index)
                if addonName == mod.folder then installed = true break end
            end
        end
        if not installed and not self.modules[mod.key] and not self.moduleProblems[mod.key]
            and not db.moduleNotice[mod.key] then
            local hasData = mod.hasData and mod.hasData(db)
            if hasData or (mod.who == "офицеры" and self:HasOfficerAccess()) then
                missing[#missing + 1] = mod.title..(hasData and " (данные сохранены)" or "")
                db.moduleNotice[mod.key] = true
            end
        end
    end

    if #missing > 0 then
        self:Say("Не установлены дополнительные модули: "..table.concat(missing, ", ")
            ..". Их можно установить отдельно через лаунчер. Список: /epbamodules.")
    end
end

local function FindAddon(folder)
    if type(GetNumAddOns) ~= "function" or type(GetAddOnInfo) ~= "function" then
        return nil
    end
    for i = 1, GetNumAddOns() do
        local name, title, notes, enabled, loadable, reason = GetAddOnInfo(i)
        if name == folder then
            return true, enabled, loadable, reason
        end
    end
    return false
end

function auction:GetModuleStatus(mod)
    local def = self.modules[mod.key]
    if def then
        return "загружен"..(def.version and (" ("..def.version..")") or ""), 0.3, 0.9, 0.3
    end
    if self.moduleProblems[mod.key] then
        return self.moduleProblems[mod.key], 1, 0.5, 0.2
    end

    local installed, enabled, loadable, reason = FindAddon(mod.folder)
    if installed then
        if not enabled then return "установлен, но отключён", 1, 0.5, 0.2 end
        if loadable == false then
            return "не загружен"..(reason and (": "..tostring(reason)) or ""), 1, 0.5, 0.2
        end
        return "установлен, но не загружен", 1, 0.5, 0.2
    end
    return "не установлен", 0.6, 0.6, 0.6
end

local MODULE_ROW_HEIGHT = 64

function auction:ShowModulesWindow()
    local known = self.knownModules
    if not self.modulesFrame then
        local frame = CreateFrame("Frame", "EPBossAuctionModulesFrame", UIParent)
        frame:SetSize(540, 96 + #known * MODULE_ROW_HEIGHT)
        frame:SetPoint("CENTER")
        if self.SetupWindow then self:SetupWindow(frame) end
        if self.SkinPanel then self:SkinPanel(frame) end
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
        if type(UISpecialFrames) == "table" then
            table.insert(UISpecialFrames, "EPBossAuctionModulesFrame")
        end

        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -14)
        title:SetText("Модули EPBossAuction")
        if self.theme and self.theme.colors and self.theme.colors.accent then
            local c = self.theme.colors.accent
            title:SetTextColor(c[1], c[2], c[3])
        end

        local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hint:SetPoint("TOPLEFT", 18, -40)
        hint:SetWidth(504)
        hint:SetJustifyH("LEFT")
        hint:SetText("Дополнительные функции распространяются отдельными папками аддонов. "
            .."Устанавливайте и обновляйте их через лаунчер. Ядро работает без модулей, "
            .."а сохранённые данные не удаляются при удалении модуля.")

        frame.rows = {}
        for i, mod in ipairs(known) do
            local row = {}
            local y = -76 - (i - 1) * MODULE_ROW_HEIGHT
            row.name = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.name:SetPoint("TOPLEFT", 18, y)
            row.name:SetText(mod.title.."  |cff999999("..mod.who..")|r")

            row.status = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            row.status:SetPoint("TOPRIGHT", -18, y)

            row.desc = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.desc:SetPoint("TOPLEFT", 18, y - 16)
            row.desc:SetWidth(504)
            row.desc:SetJustifyH("LEFT")
            row.desc:SetText(mod.desc.."\nПапка: |cffffd100"..mod.folder.."|r")
            frame.rows[i] = row
        end

        local close = CreateFrame("Button", nil, frame)
        close:SetSize(110, 22)
        close:SetPoint("BOTTOM", 0, 14)
        close:SetText("Закрыть")
        close:SetNormalFontObject(GameFontNormal)
        if self.SkinButton then self:SkinButton(close) end
        close:SetScript("OnClick", function() frame:Hide() end)
        self.modulesFrame = frame
    end

    for i, mod in ipairs(known) do
        local status, r, g, b = self:GetModuleStatus(mod)
        local row = self.modulesFrame.rows[i]
        row.status:SetText(status)
        row.status:SetTextColor(r, g, b)
    end
    self.modulesFrame:Show()
end


-- Окно статуса установленных дополнительных модулей.
SLASH_EPBA_MODULES1 = "/epbamodules"
SlashCmdList["EPBA_MODULES"] = function()
    if auction.ShowModulesWindow then auction:ShowModulesWindow() end
end
