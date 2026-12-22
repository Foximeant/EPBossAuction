local auction = EPBossAuction

-- ============================================================
-- options.lua — вкладка «Настройки» главного окна
-- ============================================================
-- Настройки живут во вкладке окна аддона (шестерёнка в колонке вкладок слева
-- от окна; то же: «Меню» -> «Настройки», /epbaoptions). Все изменения
-- применяются сразу и сохраняются — кнопок «Применить»/«Закрыть» нет.
-- Панель Interface Options осталась как «заглушка» с кнопкой, которая
-- открывает эту вкладку (чтобы настройки находились и там).
--
-- Четыре страницы (кнопки вверху панели), на каждой две колонки и своя
-- вертикальная прокрутка (content-фрейм внутри `page`, высоту задаёт FinishPage):
--   «Окно»                  окно (масштаб, прозрачность, закрепление, бой),
--                           оформление (форма/цвета), миникарта
--   «Таблица»               внешний вид таблицы, сортировка/фильтры, «Мои предметы»
--   «Ставки и уведомления»  подтверждение и автоблокировка ставок, перебитие/звук,
--                           служебные сообщения аддона, рейд-варн
--   «Loot Master»           окно выдачи, массовое начисление, игнорируемые предметы,
--                           выдача/списание, «ЕП за боссов» (виден всем, bossep.lua)
--   внизу (на всех страницах) «Режим отладки», «Модули» и «Сбросить настройки»
-- Минимальная ставка и коэффициент офф-спека здесь не выводятся: это
-- константы в core.lua (auction.MIN_BID, auction.OFFSPEC_MULTIPLIER),
-- их проверяет клиент каждого игрока.
--
-- Только выпадающие списки, галочки и кнопки — без ползунков. Ползунок
-- масштаба внутри масштабируемого окна дёргается под курсором, а таблицу
-- ставок удобнее настраивать готовыми вариантами («Компактная/Обычная/
-- Крупная»), чем четырьмя числами.
--
-- Как добавить настройку:
--   1. ключ и значение по умолчанию — в auction.defaults (core.lua);
--   2. виджет — в CreateSettingsPanel ниже (Check / Dropdown / Button):
--      каждая функция сама регистрирует виджет в auction.settingsControls, поэтому значение подхватится при открытии
--      вкладки и после «Сбросить настройки»;
--   3. если настройка меняет вид окна на лету — допиши применение в
--      auction:ApplySettings (core.lua).
-- ============================================================

-- ======================
-- Справочники значений
-- ======================
local COL_W = 286            -- ширина колонки
local LEFT_X, RIGHT_X = 14, 322
local LABEL_W = 112          -- ширина подписи слева от выпадающего списка
local ROW_CHECK = 24         -- высота строки с галочкой
local ROW_DROP = 28          -- высота строки с выпадающим списком / полем
local SECTION_GAP = 12       -- промежуток перед заголовком следующего раздела

local SCALE_VALUES   = { 0.7, 0.8, 0.9, 1.0, 1.1, 1.2, 1.3, 1.4, 1.5 }       -- как minScale..maxScale
local ALPHA_VALUES   = { 1.0, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3 }
local TOP_BIDS_VALUES = { 1, 2, 3, 4, 5 }

-- Готовые размеры таблицы: высота строки и размер шрифта (имён и ставок).
local TABLE_SIZES = {
    { key = "compact", text = "Компактная", rowHeight = 18, fontSize = 11 },
    { key = "normal",  text = "Обычная",    rowHeight = 20, fontSize = 12 },
    { key = "large",   text = "Крупная",    rowHeight = 26, fontSize = 14 },
}

local COLOR_MODES = {
    { value = "gold",    text = "Светлый" },
    { value = "quality", text = "По редкости" },
}

-- Привязка тултипа в таблице. В списке — самые полезные варианты; остальные
-- значения (из старых настроек) остаются рабочими и показываются по имени.
local ANCHOR_NAMES = {
    CURSOR = "У курсора", RIGHT = "Справа", LEFT = "Слева", TOP = "Сверху", BOTTOM = "Снизу",
    TOPRIGHT = "Сверху справа", TOPLEFT = "Сверху слева",
    BOTTOMRIGHT = "Снизу справа", BOTTOMLEFT = "Снизу слева",
}
local ANCHORS = {
    { value = "CURSOR", text = ANCHOR_NAMES.CURSOR },
    { value = "RIGHT",  text = ANCHOR_NAMES.RIGHT },
    { value = "LEFT",   text = ANCHOR_NAMES.LEFT },
    { value = "TOP",    text = ANCHOR_NAMES.TOP },
    { value = "BOTTOM", text = ANCHOR_NAMES.BOTTOM },
}

-- Звук при перебитой ставке. Первый — файл из папки аддона (значение по
-- умолчанию), остальные — стандартные звуки клиента.
local SOUNDS = {
    { value = "Interface\\AddOns\\EPBossAuction\\sounds\\bid.ogg", text = "Звук аддона" },
    { value = "Sound\\Interface\\RaidWarning.wav",                 text = "Рейд-предупреждение" },
    { value = "Sound\\Interface\\ReadyCheck.wav",                  text = "Проверка готовности" },
    { value = "Sound\\Interface\\AlarmClockWarning3.wav",          text = "Будильник" },
}

-- ======================
-- Мелкие помощники
-- ======================

-- Процент для подписи: 0.5 -> "50%".
local function Pct(value)
    return math.floor((tonumber(value) or 0) * 100 + 0.5) .. "%"
end

-- Ближайшее к value значение из списка чисел (текущий масштаб после Ctrl+колесо
-- может быть 0.8999999 — в списке он должен отметиться как 0.9).
local function Near(list, value)
    value = tonumber(value) or list[1]
    local best, bestDiff = list[1], math.huge
    for _, v in ipairs(list) do
        local diff = math.abs(v - value)
        if diff < bestDiff then best, bestDiff = v, diff end
    end
    return best
end

-- Сохраняет и применяет настройки к открытым фреймам (общая точка выхода
-- любого изменения на этой вкладке).
local function Commit()
    auction:ApplySettings()
    auction:SaveSettings()
end

-- Текущий размер таблицы: ключ готового варианта или "custom" (значения из
-- старых ползунков, которых нет в списке).
local function CurrentTableSize()
    local t = auction.db.table
    for _, size in ipairs(TABLE_SIZES) do
        if t.rowHeight == size.rowHeight and t.itemFontSize == size.fontSize and t.bidFontSize == size.fontSize then
            return size.key
        end
    end
    return "custom"
end

-- ======================
-- Сброс настроек
-- ======================
StaticPopupDialogs["EPBA_RESET_SETTINGS"] = {
    text = "Сбросить все настройки EPBA к значениям по умолчанию?\n\nСписок «Мои предметы» и данные аддона не затрагиваются.",
    button1 = "Да", button2 = "Отмена",
    OnAccept = function() auction:ResetSettingsToDefaults() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

-- Возвращает окно, таблицу, миникарту и звук к значениям по умолчанию.
-- Остальное в auction.db (окно добычи db.lootmaster, учёт «по мейнам» на
-- вкладках Attendance/Статистика, список db.watchlist) не трогает — прежняя
-- кнопка «По умолчанию» заменяла auction.db целиком и стирала и их.
function auction:ResetSettingsToDefaults()
    local db = self.db
    for _, group in ipairs({ "general", "table", "minimap", "window", "lootset" }) do
        db[group] = self:DeepCopy(self.defaults[group])
    end
    self.minimapButtonPosition = db.minimap.position
    if self.frame then
        self.frame:ClearAllPoints()
        self.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    self:ApplySettings()
    if self.UpdateScrollFrameSize then self:UpdateScrollFrameSize() end
    self:SaveSettings()
    self:RefreshSettings()
    DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[EPBA]|r Настройки сброшены к значениям по умолчанию")
end

-- Перечитывает auction.db и выставляет текущие значения во все виджеты
-- вкладки. Вызывается при открытии вкладки (OnShow), при сбросе и когда
-- масштаб поменялся не из этой вкладки (Ctrl+колесо, /epbazoom+).
-- Виджеты при этом НЕ вызывают свои обработчики (SetChecked/SetText их не
-- запускают), поэтому ничего не рассылается в рейд.
function auction:RefreshSettings()
    if not self.settingsControls then return end
    for _, control in ipairs(self.settingsControls) do
        if control.refresh then control.refresh() end
    end
end

-- ======================
-- Открытие вкладки
-- ======================
-- Открывает главное окно сразу на вкладке «Настройки» (кнопка «Меню» ->
-- «Настройки», /epbaoptions, кнопка в Interface Options).
function auction:OpenOptions()
    if not self.frame then return end
    if not self.frame:IsShown() then self.frame:Show() end
    self:ShowMainTab("settings")
end

-- ======================
-- Построение вкладки
-- ======================
-- Строит вкладку «Настройки» в главном окне и «заглушку» в Interface Options.
-- Вызывается один раз из events.lua (ADDON_LOADED) после CreateUI.
function auction:CreateOptionsPanel()
    if self.settingsPanel then return end
    self:CreateSettingsPanel(self.frame)
    self:CreateInterfaceOptionsStub()
    self:Debug("Вкладка настроек создана")
end

function auction:CreateSettingsPanel(frame)
    local H = self.uiHelpers
    local colors = self.theme.colors

    local panel = CreateFrame("Frame", "EPBossAuctionSettingsPanel", frame)
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -45)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 16)
    self:SkinPanel(panel)
    panel:Hide()
    panel:SetScript("OnShow", function() auction:RefreshSettings() end)
    self.settingsPanel = panel
    self.settingsControls = {}

    local controls = self.settingsControls

    -- ---- Страницы (вкладки внутри «Настроек») ----
    -- Все виджеты строятся на текущей странице `page` (рамка поверх panel); внизу
    -- панели (отладка/сброс) остаются на самой panel и видны всегда.
    local PAGES = {
        { key = "window", text = "Окно", width = 80 },
        { key = "table",  text = "Таблица", width = 96 },
        { key = "bids",   text = "Ставки и уведомления", width = 180 },
        { key = "loot",   text = "Loot Master", width = 120 },
    }
    -- Каждая вкладка — отдельный ScrollFrame с content-фреймом внутри:
    -- настройки остаются в два столбца и растут вниз, а вкладка прокручивается.
    -- Колонки и виджеты строятся на content-фрейме (переменная page ниже).
    local pageFrames, pageContents, tabButtons = {}, {}, {}
    local page
    local SETTINGS_CONTENT_W = RIGHT_X + COL_W + 6
    for _, def in ipairs(PAGES) do
        local scrollName = "EPBossAuctionSettings" .. def.key .. "Scroll"
        local sf = CreateFrame("ScrollFrame", scrollName, panel, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -36)
        sf:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 40)
        local sb = _G[scrollName .. "ScrollBar"]
        if sb then auction:SkinScrollBar(sb) end
        local content = CreateFrame("Frame", nil, sf)
        content:SetSize(SETTINGS_CONTENT_W, 1)
        sf:SetScrollChild(content)
        sf:Hide()
        pageFrames[def.key] = sf
        pageContents[def.key] = content
    end
    local function ShowPage(key)
        if not pageFrames[key] then key = "window" end
        auction.settingsPageKey = key
        for pkey, f in pairs(pageFrames) do
            if pkey == key then f:Show() else f:Hide() end
        end
        for pkey, b in pairs(tabButtons) do b:SetAlpha(pkey == key and 1 or 0.55) end
    end

    -- ---- Колонки: курсор y движется вниз по мере добавления виджетов ----
    -- Вкладки и полоса прокрутки находятся на panel; внутри content начинаем
    -- почти от самого верха (8 px отступ).
    local function NewColumn(x) return { x = x, y = -8, first = true } end

    -- Задаёт высоту content по самой нижней колонке (нужна для прокрутки).
    local function FinishPage(leftCol, rightCol)
        page:SetHeight(math.max(1, -leftCol.y, -rightCol.y) + 18)
    end

    local function LS() return auction.db.lootset end

    -- Заголовок раздела: золотой текст и тонкая линия под ним.
    local function Header(col, text)
        if not col.first then col.y = col.y - SECTION_GAP end
        col.first = false
        local label = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("TOPLEFT", page, "TOPLEFT", col.x, col.y)
        label:SetText(text)
        label:SetTextColor(colors.accent[1], colors.accent[2], colors.accent[3])
        local line = page:CreateTexture(nil, "ARTWORK")
        line:SetTexture(colors.accent[1], colors.accent[2], colors.accent[3], 0.35)
        line:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
        line:SetSize(COL_W, 1)
        col.y = col.y - 24
        return label, line
    end

    -- Серый поясняющий текст (в несколько строк).
    local function Hint(col, text, height)
        local fs = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", page, "TOPLEFT", col.x, col.y)
        fs:SetWidth(COL_W)
        fs:SetJustifyH("LEFT")
        fs:SetTextColor(0.6, 0.6, 0.6)
        fs:SetText(text)
        col.y = col.y - (height or 26)
        return fs
    end

    -- Подсказка при наведении (заголовок золотой, пояснение зелёное — как у кнопок шапки).
    local function AttachTip(widget, title, text)
        if not text then return end
        widget:HookScript("OnEnter", function(w)
            GameTooltip:SetOwner(w, "ANCHOR_RIGHT")
            GameTooltip:AddLine(title)
            GameTooltip:AddLine(text, 0.5, 1, 0.5, true)
            GameTooltip:Show()
        end)
        widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end

    -- Регистрация виджета: refresh читает значение из db (RefreshSettings).
    local function Register(refresh)
        table.insert(controls, { refresh = refresh })
    end

    -- Галочка. get() -> bool, set(bool) пишет в db.
    local function Check(col, name, label, get, set, tip)
        local box = CreateFrame("CheckButton", name, page, "UICheckButtonTemplate")
        box:SetSize(20, 20)
        box:SetPoint("TOPLEFT", page, "TOPLEFT", col.x, col.y)
        box:SetHitRectInsets(0, -(COL_W - 24), 0, 0)
        local text = _G[name .. "Text"]
        text:SetFontObject(GameFontHighlight)
        text:ClearAllPoints()
        text:SetPoint("LEFT", box, "RIGHT", 6, 0)
        text:SetWidth(COL_W - 30)
        text:SetJustifyH("LEFT")
        text:SetText(label)
        auction:SkinCheckbox(box)
        box:HookScript("OnClick", function(b)
            local state = b:GetChecked() and true or false
            H.SetCheckboxChecked(b, state)
            set(state)
        end)
        AttachTip(box, label, tip)
        col.y = col.y - ROW_CHECK
        Register(function() H.SetCheckboxChecked(box, get()) end)
        return box
    end

    -- Выпадающий список с подписью слева. items = { {value=, text=}, ... },
    -- get() -> текущее value, set(value) пишет в db; fallback — подпись, если
    -- текущего значения нет в списке; textOf (необязательно) — своя подпись.
    local function Dropdown(col, name, label, items, get, set, fallback, textOf)
        local caption = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        caption:SetPoint("TOPLEFT", page, "TOPLEFT", col.x, col.y - 5)
        caption:SetWidth(LABEL_W)
        caption:SetJustifyH("LEFT")
        caption:SetText(label)

        local function CurrentText()
            if textOf then return textOf() end
            local value = get()
            for _, item in ipairs(items) do
                if item.value == value then return item.text end
            end
            return fallback or "—"
        end

        local dropdown = H.MakeDropdown(page, name, COL_W - LABEL_W - 50, col.x + LABEL_W, col.y, CurrentText())
        UIDropDownMenu_Initialize(dropdown, function()
            H.LockDropdownHeight(dropdown)
            local current = get()
            for _, item in ipairs(items) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = item.text
                info.checked = (current == item.value)
                info.func = function()
                    set(item.value)
                    UIDropDownMenu_SetText(dropdown, CurrentText())
                end
                UIDropDownMenu_AddButton(info)
            end
        end)
        H.LockDropdownHeight(dropdown)
        auction:SkinDropdown(dropdown)
        col.y = col.y - ROW_DROP
        Register(function() UIDropDownMenu_SetText(dropdown, CurrentText()) end)
        return dropdown
    end

    -- Кнопка (в стиле остальных кнопок аддона). x — смещение от левого края колонки.
    local function Button(col, text, width, onClick, xOffset, keepRow)
        local button = H.MakeButton(auction, page, text, width, col.x + (xOffset or 0), col.y, onClick)
        if not keepRow then col.y = col.y - ROW_DROP end
        return button
    end

    -- Однострочное поле ввода с подписью слева. set(text) вызывается по Enter и при потере фокуса.
    local function TextInput(col, name, label, width, get, set, tip, maxLetters)
        local caption = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        caption:SetPoint("TOPLEFT", page, "TOPLEFT", col.x, col.y - 5)
        caption:SetWidth(LABEL_W)
        caption:SetJustifyH("LEFT")
        caption:SetText(label)

        local box = CreateFrame("EditBox", name, page, "InputBoxTemplate")
        box:SetSize(width, 20)
        box:SetPoint("TOPLEFT", page, "TOPLEFT", col.x + LABEL_W + 6, col.y - 3)
        box:SetAutoFocus(false)
        box:SetMaxLetters(maxLetters or 40)
        box:SetScript("OnEnterPressed", function(self) set(self:GetText()); self:ClearFocus() end)
        box:SetScript("OnEscapePressed", function(self) self:SetText(get()); self:ClearFocus() end)
        box:SetScript("OnEditFocusLost", function(self) set(self:GetText()) end)
        auction:SkinInput(box)
        AttachTip(box, label, tip)
        col.y = col.y - ROW_DROP
        Register(function() box:SetText(get()) end)
        return box
    end

    -- =====================================================
    -- ВКЛАДКА 1: ОКНО (окно, оформление, миникарта)
    -- =====================================================
    page = pageContents.window
    left, right = NewColumn(LEFT_X), NewColumn(RIGHT_X)

    Header(left, "Окно")
    Dropdown(left, "EPBASetScaleDropdown", "Масштаб:",
        (function()
            local list = {}
            for _, v in ipairs(SCALE_VALUES) do table.insert(list, { value = v, text = Pct(v) }) end
            return list
        end)(),
        function() return Near(SCALE_VALUES, auction.windowScale) end,
        function(value) auction:SetWindowScale(value); Commit() end,
        nil, function() return Pct(auction.windowScale) end)

    Dropdown(left, "EPBASetAlphaDropdown", "Прозрачность:",
        (function()
            local list = {}
            for _, v in ipairs(ALPHA_VALUES) do table.insert(list, { value = v, text = Pct(v) }) end
            return list
        end)(),
        function() return Near(ALPHA_VALUES, auction.db.window.alpha) end,
        function(value) auction.db.window.alpha = value; Commit() end,
        nil, function() return Pct(auction.db.window.alpha) end)

    Check(left, "EPBASetLockWindow", "Закрепить окно (запретить перемещение)",
        function() return auction.db.window.locked == true end,
        function(state) auction.db.window.locked = state; Commit() end,
        "Окно нельзя будет перетащить. Масштаб (Ctrl+колесо мыши) и размер (правый нижний угол) менять по-прежнему можно.")

    Check(left, "EPBASetHideInCombat", "Прятать окно в бою",
        function() return auction.db.window.hideInCombat == true end,
        function(state) auction.db.window.hideInCombat = state; Commit() end,
        "При входе в бой окно скроется и вернётся после боя.")

    Button(left, "Сбросить позицию", 136, function()
        if not auction.frame then return end
        auction.db.window.point, auction.db.window.relativePoint = "CENTER", "CENTER"
        auction.db.window.x, auction.db.window.y = 0, 0
        auction.frame:ClearAllPoints()
        auction.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        Commit()
    end, 0, true)
    Button(left, "Сбросить размер", 136, function()
        if not auction.frame then return end
        auction.db.window.width = auction.defaults.window.width
        auction.db.window.height = auction.defaults.window.height
        auction.frame:SetSize(auction.db.window.width, auction.db.window.height)
        if auction.UpdateScrollFrameSize then auction:UpdateScrollFrameSize() end
        Commit()
    end, 144)

    Header(right, "Оформление")
    Dropdown(right, "EPBASetShapeDropdown", "Форма:",
        { { value = "round", text = "Скруглённая" }, { value = "square", text = "Квадратная" } },
        function() return auction.db.general.shape or "round" end,
        function(value)
            if auction.db.general.shape == value then return end
            auction.db.general.shape = value
            Commit()
            StaticPopup_Show("EPBA_RELOAD_THEME")
        end, "Скруглённая")
    Dropdown(right, "EPBASetPaletteDropdown", "Цвета:",
        (function()
            local list = {}
            for _, key in ipairs(auction.PALETTE_ORDER) do
                table.insert(list, { value = key, text = auction.PALETTE_LABELS[key] })
            end
            return list
        end)(),
        function() return auction.db.general.palette or "dark" end,
        function(value)
            if auction.db.general.palette == value then return end
            auction.db.general.palette = value
            Commit()
            StaticPopup_Show("EPBA_RELOAD_THEME")
        end, "Тёмная")
    Hint(right, "Форма и цвета применяются после перезагрузки интерфейса.", 24)

    Header(right, "Миникарта")
    Check(right, "EPBASetShowMinimap", "Показывать кнопку у миникарты",
        function() return auction.db.minimap.show ~= false end,
        function(state) auction.db.minimap.show = state; Commit() end)
    Button(right, "Сбросить позицию кнопки", 180, function()
        auction.db.minimap.position = { angle = 0 }
        auction.minimapButtonPosition = auction.db.minimap.position
        Commit()
    end)

    FinishPage(left, right)

    -- =====================================================
    -- ВКЛАДКА 2: ТАБЛИЦА (вид, сортировка, фильтры, мои предметы)
    -- =====================================================
    page = pageContents.table
    left, right = NewColumn(LEFT_X), NewColumn(RIGHT_X)

    Header(left, "Внешний вид таблицы")
    Dropdown(left, "EPBASetTableSize", "Размер таблицы:",
        (function()
            local list = {}
            for _, size in ipairs(TABLE_SIZES) do table.insert(list, { value = size.key, text = size.text }) end
            return list
        end)(),
        CurrentTableSize,
        function(key)
            for _, size in ipairs(TABLE_SIZES) do
                if size.key == key then
                    local t = auction.db.table
                    t.rowHeight, t.itemFontSize, t.bidFontSize = size.rowHeight, size.fontSize, size.fontSize
                    Commit()
                    return
                end
            end
        end,
        "Своя")

    Dropdown(left, "EPBASetColorMode", "Цвет названий:", COLOR_MODES,
        function() return auction.db.table.itemColorMode or "gold" end,
        function(value) auction.db.table.itemColorMode = value; Commit() end,
        "Светлый")

    Dropdown(left, "EPBASetTopBids", "Ставок в строке:",
        (function()
            local list = {}
            for _, v in ipairs(TOP_BIDS_VALUES) do table.insert(list, { value = v, text = tostring(v) }) end
            return list
        end)(),
        function() return auction.db.table.showTopBids or 2 end,
        function(value) auction.db.table.showTopBids = value; Commit() end,
        "2")

    Dropdown(left, "EPBASetTooltipAnchor", "Подсказки:", ANCHORS,
        function() return auction.db.table.tooltipAnchor or "CURSOR" end,
        function(value) auction.db.table.tooltipAnchor = value; Commit() end,
        nil,
        function() return ANCHOR_NAMES[auction.db.table.tooltipAnchor or "CURSOR"] or "У курсора" end)

    Check(left, "EPBASetShowIcons", "Показывать иконки предметов",
        function() return auction.db.table.showIcons ~= false end,
        function(state) auction.db.table.showIcons = state; Commit() end)

    Header(right, "Сортировка и фильтры")
    Dropdown(right, "EPBASetSortMode", "Порядок:", {
            { value = "list",  text = "Как в списке" },
            { value = "name",  text = "По названию" },
            { value = "bids",  text = "Со ставками выше" },
            { value = "mine",  text = "Мои выше" },
        },
        function() return auction.db.table.sortMode or "list" end,
        function(value) auction.db.table.sortMode = value; Commit(); auction:RequestRefresh() end,
        "Как в списке")
    Check(right, "EPBASetHideNoBids", "Скрывать предметы без ставок",
        function() return auction.db.table.hideNoBids == true end,
        function(state) auction.db.table.hideNoBids = state; Commit() end,
        "В таблице останутся только предметы, на которые уже кто-то поставил.")
    Check(right, "EPBASetHideReserved", "Скрывать зарезервированные предметы",
        function() return auction.db.table.hideReserved == true end,
        function(state) auction.db.table.hideReserved = state; Commit(); auction:RequestRefresh() end,
        "Предметы, проданные заранее (резерв), пропадут из таблицы ставок.")
    Check(right, "EPBASetAlwaysMyBid", "Всегда показывать мою ставку",
        function() return auction.db.table.alwaysShowMyBid == true end,
        function(state) auction.db.table.alwaysShowMyBid = state; Commit(); auction:RequestRefresh() end,
        "Если ваша ставка не попала в топ строки (см. «Ставок в строке»), она добавится в конец: «#место Вы - сумма».")

    Header(right, "Мои предметы")
    Check(right, "EPBASetWatchOnly", "Показывать только отмеченные ★",
        function() return auction:IsWatchlistOnly() end,
        function(state) auction:SetWatchlistOnly(state) end,
        "В таблице останутся только предметы, отмеченные звёздочкой. То же делает кнопка «★ Мои» в шапке окна.")
    local count = Hint(right, "", 18)
    Register(function()
        count:SetText("Отмечено предметов: " .. auction:GetWatchedCount())
    end)
    Hint(right, "Звёздочка справа от названия предмета в таблице добавляет его в список. Список общий для всех боссов и хранится только у вас.", 40)
    Button(right, "Очистить список", 136, function()
        StaticPopup_Show("EPBA_CLEAR_WATCHLIST")
    end)

    FinishPage(left, right)

    -- =====================================================
    -- ВКЛАДКА 3: СТАВКИ И УВЕДОМЛЕНИЯ
    -- =====================================================
    page = pageContents.bids
    left, right = NewColumn(LEFT_X), NewColumn(RIGHT_X)

    Header(left, "Подтверждение ставки")
    Check(left, "EPBASetConfirmBid", "Подтверждать ставку перед отправкой",
        function() return auction.db.general.confirmBid == true end,
        function(state) auction.db.general.confirmBid = state; Commit() end,
        "Перед отправкой ставки появится окно с предметом и суммой.")
    Dropdown(left, "EPBASetConfirmThreshold", "Когда:", {
            { value = 0,    text = "Всегда" },
            { value = 100,  text = "От 100 ЕП" },
            { value = 500,  text = "От 500 ЕП" },
            { value = 1000, text = "От 1000 ЕП" },
            { value = -1,   text = "> половины ЕП" },
        },
        function() return tonumber(auction.db.general.confirmThreshold) or 0 end,
        function(value) auction.db.general.confirmThreshold = value; Commit() end,
        "Своё")

    Header(left, "Блокировка ставок")
    Dropdown(left, "EPBASetAutoLock", "Автоблок ставок:", {
            { value = 0,   text = "Выключено" },
            { value = 30,  text = "Через 30 сек" },
            { value = 60,  text = "Через 60 сек" },
            { value = 90,  text = "Через 90 сек" },
            { value = 120, text = "Через 120 сек" },
        },
        function() return tonumber(LS().autoLockSeconds) or 0 end,
        function(value) LS().autoLockSeconds = value; Commit() end,
        "Выключено")
    Hint(left, "Автоблокировка срабатывает, когда вы как лутмастер открываете окно добычи.", 26)

    Header(right, "Уведомления о ставках")
    Dropdown(right, "EPBASetOutbidNotify", "Перебили:", {
            { value = "screen", text = "Текст на экране" },
            { value = "chat",   text = "В чат" },
            { value = "both",   text = "Экран и чат" },
            { value = "none",   text = "Только звук" },
        },
        function() return auction.db.general.outbidNotify or "screen" end,
        function(value) auction.db.general.outbidNotify = value; Commit() end,
        "Текст на экране")
    Check(right, "EPBASetSound", "Звук, когда мою ставку перебили",
        function() return auction.db.general.soundEnabled ~= false end,
        function(state) auction.db.general.soundEnabled = state; Commit() end)
    Dropdown(right, "EPBASetSoundFile", "Звук:", SOUNDS,
        function() return auction.db.general.soundFile end,
        function(value)
            auction.db.general.soundFile = value
            Commit()
            PlaySoundFile(value)   -- сразу слышно, что выбрали
        end,
        "Свой файл")
    Button(right, "Проверить звук", 136, function()
        PlaySoundFile(auction.db.general.soundFile or SOUNDS[1].value)
    end)

    Header(right, "Сообщения аддона")
    Check(right, "EPBASetUpdatePopup", "Окно «Доступна новая версия»",
        function() return auction.db.general.showUpdatePopup ~= false end,
        function(state) auction.db.general.showUpdatePopup = state; Commit() end,
        "В чат уведомление о новой версии придёт в любом случае.")
    Check(right, "EPBASetWhatsNew", "Окно «Что нового?» после обновления",
        function() return auction.db.general.showWhatsNew ~= false end,
        function(state) auction.db.general.showWhatsNew = state; Commit() end,
        "Список изменений всегда доступен в «Меню».")
    Check(right, "EPBASetLoadMessage", "Строка «загружен» в чате при входе",
        function() return auction.db.general.showLoadMessage ~= false end,
        function(state) auction.db.general.showLoadMessage = state; Commit() end)

    Header(right, "Рейд-варн")
    Check(right, "EPBASetAnnounceLock", "Объявлять блокировку ставок",
        function() return auction.db.general.announceLock == true end,
        function(state) auction.db.general.announceLock = state; Commit() end,
        "«Ставки ЗАБЛОКИРОВАНЫ / ОТКРЫТЫ» — в рейд-варн (или в рейд-чат, если нет прав на варн).")
    Check(right, "EPBASetAnnounceClear", "Объявлять очистку таблицы",
        function() return auction.db.general.announceClear == true end,
        function(state) auction.db.general.announceClear = state; Commit() end,
        "Очистка ставок по боссу или по всем боссам — в рейд-варн (или в рейд-чат, если нет прав на варн).")

    FinishPage(left, right)

    -- =====================================================
    -- ВКЛАДКА 4: LOOT MASTER
    -- =====================================================
    page = pageContents.loot
    left, right = NewColumn(LEFT_X), NewColumn(RIGHT_X)

    local function NumList(values, fmt)
        local list = {}
        for _, v in ipairs(values) do table.insert(list, { value = v, text = fmt(v) }) end
        return list
    end

    Header(left, "Окно выдачи добычи")
    Hint(left, "Эти настройки действуют, когда вы Loot Master и открываете добычу.", 26)
    Dropdown(left, "EPBASetLootQuality", "Предметы от:", {
            { value = 2, text = "Необычных" },
            { value = 3, text = "Редких" },
            { value = 4, text = "Эпических" },
        },
        function() return LS().minQuality or 4 end,
        function(value) LS().minQuality = value; Commit() end,
        "Эпических")
    Dropdown(left, "EPBASetLootTopBids", "Ставок в окне:",
        NumList({ 1, 2, 3 }, function(v) return tostring(v) end),
        function() return LS().topBids or 3 end,
        function(value) LS().topBids = value; Commit(); if auction.RefreshLootWindow and auction.lootFrame and auction.lootFrame:IsShown() then auction:RefreshLootWindow() end end,
        "3")
    Dropdown(left, "EPBASetLootTimeout", "Ждать выдачу:",
        NumList({ 4, 6, 8, 10 }, function(v) return v .. " сек" end),
        function() return LS().giveTimeout or 4 end,
        function(value) LS().giveTimeout = value; Commit() end,
        "4 сек")
    Dropdown(left, "EPBASetLootLate", "Поздняя выдача:",
        NumList({ 12, 20, 30 }, function(v) return v .. " сек" end),
        function() return LS().lateClearWindow or 12 end,
        function(value) LS().lateClearWindow = value; Commit() end,
        "12 сек")
    Dropdown(left, "EPBASetMassRepeat", "Повтор начисления:",
        NumList({ 300, 900, 1800, 3600 }, function(v) return math.floor(v / 60) .. " мин" end),
        function() return LS().massRepeatSeconds or 1800 end,
        function(value) LS().massRepeatSeconds = value; Commit() end,
        "30 мин")
    Hint(left, "«Поздняя выдача» — сколько секунд после таймаута слот ещё считается выданным. «Повтор начисления» — в течение этого времени аддон предупредит, что рейду за этого босса уже начисляли ЕП.", 52)

    Header(left, "Массовое начисление")
    TextInput(left, "EPBASetMassMult", "Коэффициенты:", 120,
        function() return table.concat(auction:LootMassMultipliers(), ", ") end,
        function(text)
            LS().massMultipliers = text
            Commit()
            auction:LootApplyMassMultipliers()
        end,
        "До трёх чисел через запятую (например: 1, 1.5, 2) — это кнопки «x1», «x1.5», «x2» в окне добычи.", 30)

    Header(left, "Игнорируемые предметы")
    local ignoreBox = TextInput(left, "EPBASetIgnoreBox", "ID или ссылка:", 120,
        function() return "" end, function() end,
        "Предметы из этого списка окно выдачи не показывает. Введите ID предмета или вставьте его ссылку.", 250)
    local ignoreList
    local function RefreshIgnoreList()
        local ids, lines = auction:LootIgnoredList(), {}
        for i = 1, math.min(#ids, 6) do
            lines[#lines + 1] = ids[i].." — "..(GetItemInfo(ids[i]) or "?")
        end
        if #ids > 6 then lines[#lines + 1] = "…и ещё "..(#ids - 6) end
        ignoreList:SetText(#ids == 0 and "Список пуст." or table.concat(lines, "\n"))
    end
    Button(left, "Добавить", 100, function()
        local id = auction:LootIgnoreAdd(ignoreBox:GetText())
        if not id then DEFAULT_CHAT_FRAME:AddMessage("|cffff0000[EPBA]|r Не удалось определить предмет — нужен ID или ссылка.") return end
        ignoreBox:SetText(""); Commit(); RefreshIgnoreList()
    end, LABEL_W + 6, true)
    Button(left, "Убрать", 100, function()
        if not auction:LootIgnoreRemove(ignoreBox:GetText()) then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff0000[EPBA]|r Этого предмета нет в списке.") return
        end
        ignoreBox:SetText(""); Commit(); RefreshIgnoreList()
    end, LABEL_W + 112)
    ignoreList = Hint(left, "", 80)
    ignoreList:SetTextColor(0.8, 0.8, 0.8)
    Register(RefreshIgnoreList)

    Header(right, "Выдача и списание")
    Check(right, "EPBASetAnnounceGive", "Объявлять выдачу в рейд-чат",
        function() return LS().announceGive == true end,
        function(state) LS().announceGive = state; Commit() end,
        "После выдачи предмета в рейд уйдёт строка «[Предмет] получает Игрок за N ЕП».")
    Check(right, "EPBASetBlockOver", "Не списывать больше, чем есть ЕП",
        function() return LS().blockOverCharge == true end,
        function(state) LS().blockOverCharge = state; Commit() end,
        "Если у игрока ЕП меньше суммы списания, кнопка «Списать ЕП» выдаст ошибку (сейчас только предупреждение в окне подтверждения).")
    Check(right, "EPBASetClearAfter", "После списания чистить ставки на предмет",
        function() return LS().clearBidsAfterCharge == true end,
        function(state) LS().clearBidsAfterCharge = state; Commit() end,
        "Если в окне добычи не осталось других копий этого предмета, остальные ставки на него будут убраны у всех.")
    Check(right, "EPBASetSnapshotMass", "Снимок посещаемости при начислении",
        function() return LS().snapshotWithMass == true end,
        function(state) LS().snapshotWithMass = state; Commit() end,
        "Вместе с массовым начислением ЕП будет записан снимок посещаемости босса (как кнопка «Создать снимок»).")
    Hint(right, "Выдали, но не списали ЕП (перезагрузка, вылет)? Команда /epbaloot pending вернёт такие выдачи в окно списания.", 40)

    -- ЕП за боссов теперь доступен для просмотра всем; поля редактирует
    -- только лутмастер (само окно bossep.lua проверяет роль при открытии).
    Header(right, "ЕП за боссов")
    local epHint = Hint(right, "", 52)
    local epButton = Button(right, "Настроить", 136, function() auction:ShowBossEPWindow() end)
    Register(function()
        local filled, total = 0, 0
        for _, boss in ipairs(auction.bossOrder or {}) do
            total = total + 1
            if auction:GetBossEP(boss) then filled = filled + 1 end
        end
        epHint:SetText("Сколько ЕП рейд получает за каждого босса. Число подставляется в окне добычи в блок «Массовое начисление». Заполнено: " .. filled .. " из " .. total .. ".")
    end)

    FinishPage(left, right)

    -- Полоса вкладок страниц (на самой panel, видна всегда)
    page = panel
    do
        local x = LEFT_X
        for _, def in ipairs(PAGES) do
            local width = def.width or 120
            local button = H.MakeButton(self, panel, def.text, width, x, -10, function() ShowPage(def.key) end)
            tabButtons[def.key] = button
            x = x + width + 6
        end
    end

    -- =====================================================
    -- НИЖНЯЯ СТРОКА
    -- =====================================================
    local debugBox = Check(left, "EPBASetDebug", "Режим отладки",
        function() return auction.db.general.debug == true end,
        function(state) auction.db.general.debug = state; Commit() end,
        "Подробный журнал работы аддона в чат. Нужен разработчику; для диагностики лучше «Меню» -> «Нашли баг?».")
    debugBox:ClearAllPoints()
    debugBox:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", LEFT_X, 12)
    debugBox:SetHitRectInsets(0, -120, 0, 0)

    -- Режим разработчика: тестовый сервер без гильдии и EPGP.
    local devBox = Check(left, "EPBASetDevMode", "Режим разработчика",
        function() return auction.db.general.devMode == true end,
        function(state)
            auction.db.general.devMode = state
            Commit()
        end,
        "Тестовый режим: аддон считает вас лут-мастером и офицером даже без гильдии, а вместо EPGP использует виртуальную таблицу (у каждого игрока 10 000 ЕП; начисления и списания меняют только её). Также подставляет псевдоставки, явку, посещаемость и статистику; при выключении возвращает настоящие данные. Включается сразу. Связь с другими игроками и гильдейский чат не имитируются.")
    devBox:ClearAllPoints()
    devBox:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", LEFT_X + 156, 12)
    devBox:SetHitRectInsets(0, -150, 0, 0)

    local resetButton = H.MakeButton(self, panel, "Сбросить настройки", 150, 0, 0, function()
        StaticPopup_Show("EPBA_RESET_SETTINGS")
    end)
    resetButton:ClearAllPoints()
    resetButton:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -14, 12)

    -- Модули (module.lua): какие установлены, где взять остальные
    local modulesButton = H.MakeButton(self, panel, "Модули", 90, 0, 0, function()
        auction:ShowModulesWindow()
    end)
    modulesButton:ClearAllPoints()
    modulesButton:SetPoint("RIGHT", resetButton, "LEFT", -8, 0)

    ShowPage(auction.settingsPageKey or "window")
    self:RefreshSettings()
end

-- ======================
-- Interface Options (заглушка)
-- ======================
-- В «Интерфейс -> Модификации -> EP Boss Auction» осталась только кнопка,
-- которая открывает вкладку «Настройки» главного окна.
function auction:CreateInterfaceOptionsStub()
    local panel = CreateFrame("Frame", "EPBossAuctionOptionsPanel", UIParent)
    panel.name = "EP Boss Auction"
    panel:Hide()

    self:AddWindowBrandLogo(panel, 22)
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 64, -14)
    title:SetText("EP Boss Auction")

    local info = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    info:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
    info:SetWidth(460)
    info:SetJustifyH("LEFT")
    info:SetText("Настройки находятся в главном окне аддона: вкладка с шестерёнкой слева от окна (то же: «Меню» -> «Настройки» или команда /epbaoptions).")

    local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    button:SetSize(200, 25)
    button:SetPoint("TOPLEFT", info, "BOTTOMLEFT", 0, -16)
    button:SetText("Открыть настройки")
    button:SetScript("OnClick", function()
        if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then
            HideUIPanel(InterfaceOptionsFrame)
        end
        auction:OpenOptions()
    end)

    InterfaceOptions_AddCategory(panel)
    self.optionsPanel = panel
end
