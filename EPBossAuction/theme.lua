local auction = EPBossAuction

-- ============================================================
-- theme.lua — оформление интерфейса (тёмная тема в стиле ElvUI)
-- ============================================================
-- auction.theme.colors — палитра (тёмно-серые панели, золотой акцент).
-- SkinPanel(frame)/SkinButton(button) — хелперы, которые снимают
-- стандартные текстуры Blizzard и красят фрейм/кнопку в эту палитру;
-- вызываются из ui.lua/options.lua при создании почти любого элемента.
-- Есть также SkinInput/SkinCheckbox/SkinDropdown/SkinScrollBar — для
-- остальных стандартных виджетов Blizzard.
-- Кнопки явки (CreateSignupButtons в ui.lua) специально НЕ используют
-- SkinButton — у них свой скин, см. комментарий там же.
-- ============================================================

-- Все вторичные окна аддона (отчёты, справка, «Что нового?», окно лута, BiS-окна и т.д.)
-- создаются через SetupWindow: главное окно лежит в страте DIALOG на уровне MAIN_FRAME_LEVEL,
-- поэтому окна должны быть в той же страте, но на уровне выше, иначе они прячутся под ним.
-- Вызывать сразу после CreateFrame, ДО создания дочерних элементов: уровни детей
-- считаются от уровня родителя в момент их создания.
-- SetToplevel: клик по окну поднимает его над другими окнами аддона.
-- Если на каком-то клиенте большие уровни ведут себя странно, достаточно поменять эту константу.
auction.MAIN_FRAME_LEVEL = 100
auction.WINDOW_FRAME_LEVEL = 200

-- Дополнительно при каждом Show() окно поднимается Raise(): движок ставит его над всеми
-- окнами этой страты, поэтому окно оказывается поверх главного, даже если уровни по какой-то
-- причине не сработали (например, окно построено и показано раньше, чем применились константы).
-- Raise только поднимает окно вместе с его детьми; strata не трогаем: выпадающие списки
-- (UIDropDownMenu) в окне лута и отчётах лежат в DIALOG и должны оставаться над своим окном.
function auction:SetupWindow(frame)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(auction.WINDOW_FRAME_LEVEL)
    frame:SetToplevel(true)
    hooksecurefunc(frame, "Show", function(f) f:Raise() end)
end

auction.theme = {
    colors = {
        panel = {0.10, 0.10, 0.10, 0.95},
        border = {0.02, 0.02, 0.02, 1},
        button = {0.16, 0.16, 0.16, 0.95},
        buttonHover = {0.55, 0.42, 0.08, 1},
        buttonDisabled = {0.08, 0.08, 0.08, 0.8},
        accent = {0.80, 0.62, 0.10, 1},
        inputBg = {0.06, 0.06, 0.06, 1},
    },
    symbols = {
        font = "Interface\\AddOns\\EPBossAuction\\fonts\\DejaVuSans.ttf",
        check = "✓",
        arrowDown = "▼",
        checkFallback = "x",
        arrowFallback = "v",
    },
}

-- Пробует по очереди несколько шрифтов (свой символьный -> системный ->
-- запасной) на fontString, пока один не применится успешно (SetFont
-- возвращает true). Нужен потому что не все шрифты содержат символы
-- ✓/▼ — если ни один не подошёл, вызывающий код сам падает на текстовый
-- фолбэк ("x"/"v", см. SkinCheckbox/SkinDropdown).
-- Пробует выставить шрифт с символами ✓ ▼ ˄ ˅. Подставляем только шрифты, где
-- глифы гарантированы (свой DejaVuSans.ttf или заданный в настройках
-- symbolFont): стандартные шрифты клиента SetFont принимает всегда, но этих
-- глифов в них может не быть (получились бы квадраты) — для них используется
-- запасной текст x / v.
-- Важно: список собирается через table.insert, а не литералом {a, b}: если
-- первый элемент (symbolFont в настройках) равен nil, ipairs по литералу не
-- сделал бы ни одной итерации и шрифт никогда бы не применялся.
function auction:TrySetSymbolFont(fontString, size)
    if not fontString then return false end
    local candidates = {}
    local userFont = self.db and self.db.general and self.db.general.symbolFont
    if userFont and userFont ~= "" then table.insert(candidates, userFont) end
    local builtin = self.theme and self.theme.symbols and self.theme.symbols.font
    if builtin and builtin ~= "" then table.insert(candidates, builtin) end
    for _, fontPath in ipairs(candidates) do
        if fontString:SetFont(fontPath, size or 14, "") then
            return true
        end
    end
    return false
end

-- Скрывает все текстуры фрейма (обходит frame:GetRegions()), не трогая
-- шрифтовые строки и другие типы регионов. Первый шаг перед покраской
-- почти любого стандартного элемента Blizzard в SkinXxx-функциях ниже.
function auction:HideDefaultTextures(frame)
    if not frame then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region and region.GetObjectType and region:GetObjectType() == "Texture" then
            region:SetTexture(nil)
            region:SetAlpha(0)
            region:Hide()
        end
    end
end

-- Красит произвольный фрейм под тёмную панель аддона (фон + рамка через
-- backdrop). Используется для крупных контейнеров: главное окно, окно
-- "Что нового?" и т.п.
function auction:SkinPanel(frame)
    if not frame then return end
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 }
    })
    local c = self.theme.colors
    frame:SetBackdropColor(c.panel[1], c.panel[2], c.panel[3], c.panel[4])
    frame:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
end

-- Красит стандартную кнопку Blizzard под тему: убирает штатные текстуры,
-- ставит однотонный backdrop-фон и вешает HookScript на
-- Enter/Leave/Enable/Disable для смены цвета по состоянию. Идемпотентна
-- (флаг _epbaSkinned не даёт перекрасить/задвоить хуки повторно).
function auction:SkinButton(button)
    if not button or button._epbaSkinned then return end
    local c = self.theme.colors
    button:SetNormalTexture("")
    button:SetHighlightTexture("")
    button:SetPushedTexture("")
    button:SetDisabledTexture("")
    self:HideDefaultTextures(button)

    button:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 }
    })
    button:SetBackdropColor(c.button[1], c.button[2], c.button[3], c.button[4])
    button:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])

    button:HookScript("OnEnter", function(btn)
        if btn:IsEnabled() then
            btn:SetBackdropColor(c.buttonHover[1], c.buttonHover[2], c.buttonHover[3], c.buttonHover[4])
        end
    end)
    button:HookScript("OnLeave", function(btn)
        if btn:IsEnabled() then
            btn:SetBackdropColor(c.button[1], c.button[2], c.button[3], c.button[4])
        else
            btn:SetBackdropColor(c.buttonDisabled[1], c.buttonDisabled[2], c.buttonDisabled[3], c.buttonDisabled[4])
        end
    end)
    button:HookScript("OnDisable", function(btn)
        btn:SetBackdropColor(c.buttonDisabled[1], c.buttonDisabled[2], c.buttonDisabled[3], c.buttonDisabled[4])
    end)
    button:HookScript("OnEnable", function(btn)
        btn:SetBackdropColor(c.button[1], c.button[2], c.button[3], c.button[4])
    end)

    button._epbaSkinned = true
end

-- Красит EditBox (поле ввода): тёмный фон, рамка золотится при фокусе.
function auction:SkinInput(editBox)
    if not editBox or editBox._epbaSkinned then return end
    local c = self.theme.colors
    self:HideDefaultTextures(editBox)
    editBox:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 2, right = 2, top = 2, bottom = 2 }
    })
    editBox:SetBackdropColor(c.inputBg[1], c.inputBg[2], c.inputBg[3], c.inputBg[4])
    editBox:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
    editBox:HookScript("OnEditFocusGained", function(box)
        box:SetBackdropBorderColor(c.accent[1], c.accent[2], c.accent[3], c.accent[4])
    end)
    editBox:HookScript("OnEditFocusLost", function(box)
        box:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
    end)
    editBox._epbaSkinned = true
end


-- Красит CheckButton: убирает штатные текстуры, рисует свою галочку
-- (текстовый символ, не текстура) поверх backdrop-квадрата, которая
-- показывается/прячется через RefreshState по OnClick/OnShow.
function auction:SkinCheckbox(checkbox)
    if not checkbox or checkbox._epbaSkinned then return end
    local c = self.theme.colors
    self:HideDefaultTextures(checkbox)

    checkbox:SetNormalTexture("")
    checkbox:SetPushedTexture("")
    checkbox:SetHighlightTexture("")
    checkbox:SetCheckedTexture("")
    checkbox:SetDisabledCheckedTexture("")

    checkbox:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 }
    })
    checkbox:SetBackdropColor(c.inputBg[1], c.inputBg[2], c.inputBg[3], c.inputBg[4])
    checkbox:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])

    local markSize = math.max(10, math.floor((checkbox:GetHeight() > 0 and checkbox:GetHeight() or 20) * 0.7))
    local mark = checkbox:CreateFontString(nil, "OVERLAY")
    mark:SetPoint("CENTER", 0, -1)
    local ok = self:TrySetSymbolFont(mark, markSize)
    local symbols = self.theme.symbols or {}
    if ok then
        mark:SetText(symbols.check or "✓")
    else
        mark:SetFontObject(GameFontNormal)
        mark:SetText(symbols.checkFallback or "x")
    end
    mark:Hide()
    checkbox._epbaMark = mark

    local function RefreshState(box)
        if box:GetChecked() then
            box._epbaMark:Show()
            box:SetBackdropBorderColor(c.accent[1], c.accent[2], c.accent[3], c.accent[4])
        else
            box._epbaMark:Hide()
            box:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
        end
    end

    -- Галочка реагирует только на клик/показ; после программного SetChecked
    -- (например, при открытии вкладки) её нужно обновить вручную: box._epbaRefresh(box)
    checkbox._epbaRefresh = RefreshState
    checkbox:HookScript("OnClick", RefreshState)
    checkbox:HookScript("OnShow", RefreshState)
    checkbox:HookScript("OnDisable", function(box)
        box:SetBackdropColor(c.buttonDisabled[1], c.buttonDisabled[2], c.buttonDisabled[3], c.buttonDisabled[4])
    end)
    checkbox:HookScript("OnEnable", function(box)
        box:SetBackdropColor(c.inputBg[1], c.inputBg[2], c.inputBg[3], c.inputBg[4])
        RefreshState(box)
    end)

    RefreshState(checkbox)
    checkbox._epbaSkinned = true
end

-- Красит стандартный UIDropDownMenu Blizzard: прячет его 3-частную
-- текстуру (Left/Middle/Right), перекрашивает встроенную кнопку-стрелку
-- через SkinButton и рисует поверх неё свой символ ▼/v.
function auction:SkinDropdown(dropdown)
    if not dropdown or dropdown._epbaSkinned then return end
    local c = self.theme.colors
    self:HideDefaultTextures(dropdown)

    local name = dropdown.GetName and dropdown:GetName()
    if name then
        local left = _G[name .. "Left"]
        local middle = _G[name .. "Middle"]
        local right = _G[name .. "Right"]
        if left then left:Hide() end
        if middle then middle:Hide() end
        if right then right:Hide() end

        local button = _G[name .. "Button"]
        if button then
            self:HideDefaultTextures(button)
            self:SkinButton(button)
            button:ClearAllPoints()
            button:SetPoint("RIGHT", dropdown, "RIGHT", -2, 0)
            local h = math.max(18, math.floor((dropdown:GetHeight() > 0 and dropdown:GetHeight() or 24) - 4))
            button:SetSize(h, h)
            local arrow = button:CreateFontString(nil, "OVERLAY")
            arrow:SetPoint("CENTER", 0, -1)
            local ok = self:TrySetSymbolFont(arrow, math.max(10, math.floor(h * 0.7)))
            local symbols = self.theme.symbols or {}
            if ok then
                arrow:SetText(symbols.arrowDown or "▼")
            else
                arrow:SetFontObject(GameFontNormal)
                arrow:SetText(symbols.arrowFallback or "v")
            end
        end
    end

    dropdown:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 2, right = 2, top = 2, bottom = 2 }
    })
    dropdown:SetBackdropColor(c.inputBg[1], c.inputBg[2], c.inputBg[3], c.inputBg[4])
    dropdown:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])

    local text = name and _G[name .. "Text"]
    if text then
        text:ClearAllPoints()
        text:SetPoint("LEFT", dropdown, "LEFT", 8, 1)
        text:SetPoint("RIGHT", dropdown, "RIGHT", -24, 1)
        text:SetJustifyH("LEFT")
    end

    dropdown._epbaSkinned = true
end

-- Красит вертикальный скроллбар (ScrollUpButton/ScrollDownButton через
-- SkinButton, ползунок — заливка акцентным цветом).
function auction:SkinScrollBar(scrollBar)
    if not scrollBar or scrollBar._epbaSkinned then return end
    local c = self.theme.colors
    self:HideDefaultTextures(scrollBar)
    local up = scrollBar.ScrollUpButton or _G[scrollBar:GetName() .. "ScrollUpButton"]
    local down = scrollBar.ScrollDownButton or _G[scrollBar:GetName() .. "ScrollDownButton"]
    local thumb = scrollBar.ThumbTexture or _G[scrollBar:GetName() .. "ThumbTexture"]
    -- Стрелки полосы прокрутки рисуем шрифтом с символами (▲ ▼ симметричны и
    -- встают по центру кнопки; ˄ ˅ из-за своих метрик съезжали вправо-вверх).
    -- Если шрифт недоступен — обычные ^ и v.
    -- SCROLL_ARROW_FONT_SIZE — размер (больше число = крупнее стрелка);
    -- SCROLL_ARROW_OFFSET_X/Y — сдвиг от центра кнопки в пикселях.
    local SCROLL_ARROW_FONT_SIZE = 14
    local SCROLL_ARROW_OFFSET_X, SCROLL_ARROW_OFFSET_Y = 0, 0
    local function SetArrow(button, glyph, fallback)
        button:SetText(glyph)
        local fs = button:GetFontString()
        if fs and self:TrySetSymbolFont(fs, SCROLL_ARROW_FONT_SIZE) then
            fs:ClearAllPoints()
            fs:SetPoint("CENTER", button, "CENTER", SCROLL_ARROW_OFFSET_X, SCROLL_ARROW_OFFSET_Y)
            fs:SetJustifyH("CENTER")
        else
            button:SetText(fallback)
        end
    end
    if up then self:SkinButton(up); SetArrow(up, "▲", "^") end
    if down then self:SkinButton(down); SetArrow(down, "▼", "v") end
    if thumb then
        thumb:SetTexture("Interface\\Buttons\\WHITE8x8")
        thumb:SetVertexColor(c.accent[1], c.accent[2], c.accent[3], 0.9)
        thumb:Show()
    end
    scrollBar:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 }
    })
    scrollBar:SetBackdropColor(c.inputBg[1], c.inputBg[2], c.inputBg[3], 0.9)
    scrollBar:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
    scrollBar._epbaSkinned = true
end
