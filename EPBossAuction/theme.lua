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
auction.BRAND_LOGO_TEXTURE = "Interface\\AddOns\\EPBossAuction\\media\\logo.tga"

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

-- Логотип EPBA (как в окне ставок) в левом верхнем углу окна: справка,
-- «Что нового», контакты, заглушка Interface Options. Логотип 512x256, поэтому
-- высота `height` даёт ширину 2*height. Не перекрывает центрированные заголовки
-- этих окон. Идемпотентна. Поверх логотипа лежит прозрачная кнопка: клик из
-- любого окна открывает «Ставки» в главном окне (само окно-источник прячется),
-- перетаскивание с логотипа продолжает двигать это окно, как и раньше.
function auction:AddWindowBrandLogo(frame, height)
    if not frame then return end
    if frame._epbaBrandLogo then return frame._epbaBrandLogo end
    height = height or 28
    local logo = frame:CreateTexture(nil, "ARTWORK")
    logo:SetSize(height * 2, height)
    logo:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -10)
    logo:SetTexture(self.BRAND_LOGO_TEXTURE)
    if not logo:GetTexture() then
        logo:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
        logo:SetSize(height, height)
        logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    local hit = CreateFrame("Button", nil, frame)
    hit:SetSize(height * 2, height)
    hit:SetPoint("TOPLEFT", logo, "TOPLEFT", 0, 0)
    hit:SetFrameLevel((frame:GetFrameLevel() or 0) + 4)
    hit:RegisterForDrag("LeftButton")
    hit:SetScript("OnClick", function()
        if auction.OpenBidsWindow then
            auction:OpenBidsWindow(frame)
        elseif auction.ShowMainTab then
            if auction.frame and not auction.frame:IsShown() then auction.frame:Show() end
            auction:ShowMainTab("bids")
        end
    end)
    hit:SetScript("OnDragStart", function()
        if frame.StartMoving then frame:StartMoving() end
    end)
    hit:SetScript("OnDragStop", function()
        if frame.StopMovingOrSizing then frame:StopMovingOrSizing() end
    end)
    hit:SetScript("OnEnter", function()
        logo:SetVertexColor(1, 0.93, 0.82)
        GameTooltip:SetOwner(hit, "ANCHOR_RIGHT")
        GameTooltip:AddLine("EPBossAuction")
        GameTooltip:AddLine("Открыть вкладку «Ставки»", 0.5, 1, 0.5)
        GameTooltip:Show()
    end)
    hit:SetScript("OnLeave", function()
        logo:SetVertexColor(1, 1, 1)
        GameTooltip:Hide()
    end)
    frame._epbaBrandButton = hit
    frame._epbaBrandLogo = logo
    return logo
end

-- ------------------------------------------------------------
-- Темы оформления: форма (shape) и палитра (palette) выбираются независимо.
--   shape:   "round"  — скруглённые панели, кнопки и поля (по умолчанию)
--            "square" — прежний квадратный вид (1px-рамка, стандартная рамка Blizzard у главного окна)
--   palette: "dark" | "midnight" | "warcraft" (см. PALETTES ниже)
-- Выбор хранится в db.general.shape / db.general.palette и читается один раз
-- при загрузке (ApplyTheme вызывается из events.lua перед CreateUI), поэтому
-- смена в настройках применяется после /reload.
-- auction.theme.colors заполняется ApplyTheme НА МЕСТЕ: Skin-функции и хуки
-- держат ссылку на эту таблицу, а не копию.
-- ------------------------------------------------------------
local PALETTES = {
    dark = {
        label = "Тёмная",
        colors = {
            panel = {0.10, 0.10, 0.10, 0.95},
            border = {0.02, 0.02, 0.02, 1},
            button = {0.16, 0.16, 0.16, 0.95},
            buttonHover = {0.55, 0.42, 0.08, 1},
            buttonDisabled = {0.08, 0.08, 0.08, 0.8},
            accent = {0.80, 0.62, 0.10, 1},
            inputBg = {0.06, 0.06, 0.06, 1},
            surface = {0.05, 0.05, 0.05, 0.9},
            surfaceBorder = {0, 0, 0, 1},
            window = {0.09, 0.09, 0.10, 0.98},
            windowBorder = {0.02, 0.02, 0.02, 1},
        },
        -- поверх colors при скруглённой форме: чёрная 1px-рамка на скруглении выглядит грубо
        round = {
            border = {1, 1, 1, 0.12},
            buttonHover = {0.45, 0.35, 0.08, 1},
            surfaceBorder = {1, 1, 1, 0.07},
            windowBorder = {1, 1, 1, 0.14},
        },
    },
    midnight = {
        label = "Midnight",
        colors = {
            panel = {0.082, 0.082, 0.098, 0.97},
            border = {1, 1, 1, 0.08},
            button = {0.110, 0.110, 0.129, 1},
            buttonHover = {0.24, 0.20, 0.36, 1},
            buttonDisabled = {0.06, 0.06, 0.075, 0.8},
            accent = {0.655, 0.545, 0.980, 1},
            inputBg = {0.047, 0.047, 0.059, 1},
            surface = {0.063, 0.063, 0.075, 0.92},
            surfaceBorder = {1, 1, 1, 0.06},
            window = {0.039, 0.039, 0.047, 0.98},
            windowBorder = {1, 1, 1, 0.10},
        },
    },
    warcraft = {
        label = "Warcraft",
        colors = {
            panel = {0.130, 0.086, 0.050, 0.97},
            border = {0.460, 0.310, 0.130, 1},
            button = {0.165, 0.106, 0.063, 1},
            buttonHover = {0.45, 0.32, 0.10, 1},
            buttonDisabled = {0.08, 0.055, 0.035, 0.8},
            accent = {0.94, 0.77, 0.30, 1},
            inputBg = {0.070, 0.050, 0.030, 1},
            surface = {0.085, 0.060, 0.040, 0.92},
            surfaceBorder = {0.460, 0.310, 0.130, 0.7},
            window = {0.070, 0.050, 0.035, 0.98},
            windowBorder = {0.460, 0.310, 0.130, 1},
        },
    },
}
-- Порядок и подписи — для выпадающих списков в настройках (options.lua)
auction.PALETTE_ORDER = { "dark", "midnight", "warcraft" }
auction.PALETTE_LABELS = { dark = "Тёмная", midnight = "Midnight", warcraft = "Warcraft" }

auction.theme = {
    shape = "round",
    palette = "dark",
    colors = {},
    symbols = {
        font = "Interface\\AddOns\\EPBossAuction\\fonts\\DejaVuSans.ttf",
        check = "✓",
        arrowDown = "▼",
        checkFallback = "x",
        arrowFallback = "v",
    },
}

local function CopyColor(c) return { c[1], c[2], c[3], c[4] } end

-- Заполняет auction.theme.colors по выбору из db.general. Вызывать один раз после
-- LoadSettings и до создания любых окон. Без db (или с неизвестными значениями)
-- берутся значения по умолчанию.
function auction:ApplyTheme()
    local g = self.db and self.db.general or {}
    local paletteKey = PALETTES[g.palette] and g.palette or "dark"
    local shape = (g.shape == "square") and "square" or "round"
    local pal = PALETTES[paletteKey]
    local colors = self.theme.colors
    for k in pairs(colors) do colors[k] = nil end
    for k, v in pairs(pal.colors) do colors[k] = CopyColor(v) end
    if shape == "round" and pal.round then
        for k, v in pairs(pal.round) do colors[k] = CopyColor(v) end
    end
    self.theme.shape = shape
    self.theme.palette = paletteKey
end
auction:ApplyTheme()   -- значения по умолчанию, пока нет db

function auction:IsRound() return self.theme.shape == "round" end

-- Окно «Тема применится после перезагрузки»
StaticPopupDialogs["EPBA_RELOAD_THEME"] = {
    text = "Оформление EPBA применится после перезагрузки интерфейса.",
    button1 = "Перезагрузить",
    button2 = "Позже",
    OnAccept = function() ReloadUI() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

-- ------------------------------------------------------------
-- Скруглённая форма. Frame:SetBackdrop с 1px-рамкой не умеет скруглять, поэтому
-- auction:Shape(frame) ставит на ЭКЗЕМПЛЯР фрейма свои SetBackdrop/SetBackdropColor/
-- SetBackdropBorderColor. Пока форма "square" (или backdrop не «плоский» — не WHITE8x8
-- без тайлов), они просто передают вызов настоящим методам. В "round" плоский
-- backdrop заменяется двумя нарезками на 9 частей (заливка и контур), а цвета
-- ставятся им через SetVertexColor. Остальной код вызывает те же SetBackdrop*,
-- что и раньше. Вызывать до первого SetBackdrop на фрейме.
-- Текстуры: media/round_fill(.tga) и round_edge(.tga) 32x32, угол 8 px (крупные
-- панели); *_s — 16x16, угол 6 px (кнопки, поля, чекбоксы).
-- ------------------------------------------------------------
local MEDIA = "Interface\\AddOns\\EPBossAuction\\media\\"
local FLAT = "Interface\\Buttons\\WHITE8x8"
local BIG_MIN_SIDE = 30   -- меньшая сторона от этого размера — крупные углы

local function IsFlat(bd)
    if type(bd) ~= "table" then return false end
    local bg, edge = bd.bgFile, bd.edgeFile
    if not bg and not edge then return false end
    return (bg == nil or bg == FLAT) and (edge == nil or edge == FLAT)
end

local PIECES = { "tl", "tr", "bl", "br", "t", "b", "l", "r", "m" }

local function NewNine(frame, layer, withMiddle)
    local p = {}
    for _, name in ipairs(PIECES) do
        if name ~= "m" or withMiddle then p[name] = frame:CreateTexture(nil, layer) end
    end
    return p
end

-- Координаты нарезки: u/v делятся на 0..k..1-k..1, k — доля угла в текстуре
local function SetNineCoords(p, k)
    local a, b = k, 1 - k
    p.tl:SetTexCoord(0, a, 0, a); p.tr:SetTexCoord(b, 1, 0, a)
    p.bl:SetTexCoord(0, a, b, 1); p.br:SetTexCoord(b, 1, b, 1)
    p.t:SetTexCoord(a, b, 0, a);  p.b:SetTexCoord(a, b, b, 1)
    p.l:SetTexCoord(0, a, a, b);  p.r:SetTexCoord(b, 1, a, b)
    if p.m then p.m:SetTexCoord(a, b, a, b) end
end

local function LayoutNine(p, frame, cs)
    for _, k in ipairs({ "tl", "tr", "bl", "br" }) do p[k]:SetSize(cs, cs); p[k]:ClearAllPoints() end
    p.tl:SetPoint("TOPLEFT", frame, "TOPLEFT")
    p.tr:SetPoint("TOPRIGHT", frame, "TOPRIGHT")
    p.bl:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT")
    p.br:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT")
    for _, k in ipairs({ "t", "b", "l", "r", "m" }) do if p[k] then p[k]:ClearAllPoints() end end
    p.t:SetPoint("TOPLEFT", p.tl, "TOPRIGHT");     p.t:SetPoint("BOTTOMRIGHT", p.tr, "BOTTOMLEFT")
    p.b:SetPoint("TOPLEFT", p.bl, "TOPRIGHT");     p.b:SetPoint("BOTTOMRIGHT", p.br, "BOTTOMLEFT")
    p.l:SetPoint("TOPLEFT", p.tl, "BOTTOMLEFT");   p.l:SetPoint("BOTTOMRIGHT", p.bl, "TOPRIGHT")
    p.r:SetPoint("TOPLEFT", p.tr, "BOTTOMLEFT");   p.r:SetPoint("BOTTOMRIGHT", p.br, "TOPRIGHT")
    if p.m then
        p.m:SetPoint("TOPLEFT", p.tl, "BOTTOMRIGHT"); p.m:SetPoint("BOTTOMRIGHT", p.br, "TOPLEFT")
    end
end

local function EachPiece(p, fn)
    for _, name in ipairs(PIECES) do if p[name] then fn(p[name]) end end
end

local Shape = {}
Shape.__index = Shape

local function NewShape(frame)
    local s = setmetatable({ frame = frame, variant = nil, hasFill = false, hasEdge = false, active = false }, Shape)
    s.fill = NewNine(frame, "BACKGROUND", true)
    s.edge = NewNine(frame, "BORDER", false)
    s.fillColor = { 0, 0, 0, 1 }
    s.edgeColor = { 0, 0, 0, 1 }
    -- ВАЖНО: после Shape не вызывайте на frame:SetScript("OnSizeChanged", ...):
    -- это стирает данный хук. Для своего пересчёта используйте HookScript.
    frame:HookScript("OnSizeChanged", function() if s.active then s:Layout() end end)
    return s
end

function Shape:Layout()
    local f = self.frame
    local w, h = f:GetWidth() or 0, f:GetHeight() or 0
    local side = math.min(w, h)
    local big = side >= BIG_MIN_SIDE
    local cornerPx, k, suffix
    if big then cornerPx, k, suffix = 8, 0.25, "" else cornerPx, k, suffix = 6, 0.375, "_s" end
    if self.variant ~= suffix then
        self.variant = suffix
        EachPiece(self.fill, function(t) t:SetTexture(MEDIA .. "round_fill" .. suffix) end)
        EachPiece(self.edge, function(t) t:SetTexture(MEDIA .. "round_edge" .. suffix) end)
        SetNineCoords(self.fill, k)
        SetNineCoords(self.edge, k)
        self:Recolor()
    end
    -- на совсем маленьких фреймах углы не должны перекрываться
    local cs = cornerPx
    if side > 0 and side < cornerPx * 2 then cs = math.max(2, math.floor(side / 2)) end
    LayoutNine(self.fill, f, cs)
    LayoutNine(self.edge, f, cs)
end

function Shape:Recolor()
    local fc, ec = self.fillColor, self.edgeColor
    EachPiece(self.fill, function(t) t:SetVertexColor(fc[1], fc[2], fc[3], fc[4]) end)
    EachPiece(self.edge, function(t) t:SetVertexColor(ec[1], ec[2], ec[3], ec[4]) end)
end

function Shape:Enable(hasFill, hasEdge)
    self.active = true
    self.hasFill, self.hasEdge = hasFill, hasEdge
    EachPiece(self.fill, function(t) if hasFill then t:Show() else t:Hide() end end)
    EachPiece(self.edge, function(t) if hasEdge then t:Show() else t:Hide() end end)
    self:Layout()
end

function Shape:Disable()
    self.active = false
    EachPiece(self.fill, function(t) t:Hide() end)
    EachPiece(self.edge, function(t) t:Hide() end)
end

function Shape:SetFill(r, g, b, a)
    local c = self.fillColor
    c[1], c[2], c[3], c[4] = r or 0, g or 0, b or 0, a or 1
    EachPiece(self.fill, function(t) t:SetVertexColor(c[1], c[2], c[3], c[4]) end)
end

function Shape:SetEdge(r, g, b, a)
    local c = self.edgeColor
    c[1], c[2], c[3], c[4] = r or 0, g or 0, b or 0, a or 1
    EachPiece(self.edge, function(t) t:SetVertexColor(c[1], c[2], c[3], c[4]) end)
end

-- Подготавливает фрейм к скруглению (идемпотентно). Безопасно вызывать и в форме "square".
function auction:Shape(frame)
    if not frame or frame._epbaShimmed then return end
    frame._epbaShimmed = true
    local rawSetBackdrop = frame.SetBackdrop
    local rawColor = frame.SetBackdropColor
    local rawBorder = frame.SetBackdropBorderColor

    frame.SetBackdrop = function(f, bd, ...)
        if auction:IsRound() and IsFlat(bd) then
            rawSetBackdrop(f, nil)
            local s = f._epbaShape
            if not s then s = NewShape(f); f._epbaShape = s end
            s:Enable(bd.bgFile ~= nil, bd.edgeFile ~= nil)
            return
        end
        if f._epbaShape then f._epbaShape:Disable() end
        return rawSetBackdrop(f, bd, ...)
    end
    frame.SetBackdropColor = function(f, r, g, b, a)
        local s = f._epbaShape
        if s and s.active then return s:SetFill(r, g, b, a) end
        return rawColor(f, r, g, b, a)
    end
    frame.SetBackdropBorderColor = function(f, r, g, b, a)
        local s = f._epbaShape
        if s and s.active then return s:SetEdge(r, g, b, a) end
        return rawBorder(f, r, g, b, a)
    end
end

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

-- Ставит символ-глиф и запасной текст, а при неудаче ставит обычный шрифт и
-- запоминает FontString для повторной попытки. На первом входе файл шрифта
-- иногда ещё не успевает стать доступен во время ADDON_LOADED: SetFont
-- возвращает false, и раньше оставался навсегда запасной «x»/«v»/«*»/«Мои».
-- После PLAYER_ENTERING_WORLD и по таймеру повторяем попытку уже для готовых
-- FontString — без пересоздания окон. После успеха возвращаем символ.
function auction:SetSymbolText(fontString, size, symbolText, fallbackText)
    if not fontString then return false end
    fontString._epbaSymbolFontSize = size
    fontString._epbaSymbolText = symbolText
    if self:TrySetSymbolFont(fontString, size) then
        fontString:SetText(symbolText)
        fontString._epbaSymbolFontPending = nil
        return true
    end
    fontString:SetFontObject(GameFontNormal)
    fontString:SetText(fallbackText or "")
    fontString._epbaSymbolFontPending = true
    local list = self.symbolFontPending
    if not list then
        list = {}
        self.symbolFontPending = list
    end
    local known = false
    for _, fs in ipairs(list) do
        if fs == fontString then known = true break end
    end
    if not known then
        list[#list + 1] = fontString
        self._symbolFontRetryAttempts = 0
    end
    self:ScheduleSymbolFontRetry(0.5)
    return false
end

function auction:ScheduleSymbolFontRetry(delay)
    if self._symbolFontRetryTimer then return end
    self._symbolFontRetryTimer = self:ScheduleTimer(function()
        auction._symbolFontRetryTimer = nil
        auction:RetrySymbolFonts(false)
    end, delay or 0.5)
end

-- Повторяет SetFont для всех FontString, у которых при создании не получилось
-- применить символьный шрифт. Вызывается по таймеру и на PLAYER_ENTERING_WORLD
-- (reset = true сбрасывает счётчик попыток).
function auction:RetrySymbolFonts(reset)
    local list = self.symbolFontPending
    if not list or #list == 0 then
        self._symbolFontRetryAttempts = nil
        return
    end
    if reset then self._symbolFontRetryAttempts = 0 end
    local i = 1
    while i <= #list do
        local fs = list[i]
        if self:TrySetSymbolFont(fs, fs._epbaSymbolFontSize or 14) then
            fs:SetText(fs._epbaSymbolText or "")
            fs._epbaSymbolFontPending = nil
            table.remove(list, i)
        else
            i = i + 1
        end
    end
    if #list > 0 then
        local attempts = (self._symbolFontRetryAttempts or 0) + 1
        self._symbolFontRetryAttempts = attempts
        if attempts <= 20 then
            self:ScheduleSymbolFontRetry(0.5)
        end
    else
        self._symbolFontRetryAttempts = nil
    end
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
    self:Shape(frame)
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
-- ВАЖНО: эти OnEnter/OnLeave/OnDisable/OnEnable — хуки. Не перекрывайте их
-- последующим SetScript на те же события (он стирает хук скина): пользуйтесь
-- HookScript для тултипов, своих действий или дополнительной подсветки.
function auction:SkinButton(button)
    if not button or button._epbaSkinned then return end
    self:Shape(button)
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
    self:Shape(editBox)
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
    if self:IsRound() then return self:SkinToggle(checkbox) end
    self:Shape(checkbox)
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
    local symbols = self.theme.symbols or {}
    self:SetSymbolText(mark, markSize, symbols.check or "✓", symbols.checkFallback or "x")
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

-- Тугл-свитч вместо чекбокса (форма "round"). Тот же контракт, что у
-- классического SkinCheckbox: фрейм остаётся CheckButton, состояние читается
-- через GetChecked, после программного SetChecked вызывается box._epbaRefresh(box)
-- (util: H.SetCheckboxChecked). Размер фрейма принудительно становится
-- TOGGLE_W x TOGGLE_H — подписи, привязанные к правому краю чекбокса, сдвигаются сами.
-- Дорожка — скруглённая форма (Shape), ползунок — маленький скруглённый фрейм
-- поверх неё; при клике ползунок плавно едет, цвет дорожки перетекает в акцентный.
local TOGGLE_W, TOGGLE_H, KNOB, KNOB_PAD, TOGGLE_TIME = 34, 18, 12, 3, 0.12
local KNOB_OFF = { 0.70, 0.70, 0.72, 1 }
local KNOB_ON = { 1, 1, 1, 1 }

local function Lerp(a, b, t) return a + (b - a) * t end
local function LerpColor(c1, c2, t)
    return Lerp(c1[1], c2[1], t), Lerp(c1[2], c2[2], t), Lerp(c1[3], c2[3], t), Lerp(c1[4], c2[4], t)
end

function auction:SkinToggle(box)
    local c = self.theme.colors
    self:HideDefaultTextures(box)
    box:SetNormalTexture("")
    box:SetPushedTexture("")
    box:SetHighlightTexture("")
    box:SetCheckedTexture("")
    box:SetDisabledCheckedTexture("")
    box:SetSize(TOGGLE_W, TOGGLE_H)
    self:Shape(box)
    box:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 }
    })

    local knob = CreateFrame("Frame", nil, box)
    knob:SetSize(KNOB, KNOB)
    knob:SetFrameLevel(box:GetFrameLevel() + 1)
    self:Shape(knob)
    knob:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    box._epbaKnob = knob
    box._epbaPos, box._epbaTarget = 0, 0

    local function Paint(b)
        local t = b._epbaPos
        local x = KNOB_PAD + (TOGGLE_W - KNOB - KNOB_PAD * 2) * t
        b._epbaKnob:ClearAllPoints()
        b._epbaKnob:SetPoint("LEFT", b, "LEFT", x, 0)
        if b:IsEnabled() then
            b:SetBackdropColor(LerpColor(c.inputBg, c.accent, t))
            b._epbaKnob:SetBackdropColor(LerpColor(KNOB_OFF, KNOB_ON, t))
        else
            b:SetBackdropColor(c.buttonDisabled[1], c.buttonDisabled[2], c.buttonDisabled[3], c.buttonDisabled[4])
            b._epbaKnob:SetBackdropColor(0.35, 0.35, 0.37, 1)
        end
        local border = (t > 0.5) and c.accent or c.border
        b:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
    end

    local function OnUpdate(b, elapsed)
        local step = elapsed / TOGGLE_TIME
        if b._epbaPos < b._epbaTarget then
            b._epbaPos = math.min(b._epbaTarget, b._epbaPos + step)
        else
            b._epbaPos = math.max(b._epbaTarget, b._epbaPos - step)
        end
        Paint(b)
        if b._epbaPos == b._epbaTarget then b:SetScript("OnUpdate", nil) end
    end

    -- instant: без анимации (первый показ, скрытый фрейм)
    local function Refresh(b, instant)
        b._epbaTarget = b:GetChecked() and 1 or 0
        if instant or not b:IsVisible() then
            b._epbaPos = b._epbaTarget
            b:SetScript("OnUpdate", nil)
            Paint(b)
        elseif b._epbaPos ~= b._epbaTarget then
            b:SetScript("OnUpdate", OnUpdate)
        end
    end

    box._epbaRefresh = function(b) Refresh(b, false) end
    box:HookScript("OnClick", function(b) Refresh(b, false) end)
    box:HookScript("OnShow", function(b) Refresh(b, true) end)
    box:HookScript("OnEnable", function(b) Refresh(b, true) end)
    box:HookScript("OnDisable", function(b) Paint(b) end)
    box:HookScript("OnEnter", function(b)
        if b:IsEnabled() then b:SetBackdropBorderColor(c.accent[1], c.accent[2], c.accent[3], c.accent[4]) end
    end)
    box:HookScript("OnLeave", function(b) Paint(b) end)

    Refresh(box, true)
    box._epbaSkinned = true
end

-- Красит стандартный UIDropDownMenu Blizzard: прячет его 3-частную
-- текстуру (Left/Middle/Right), перекрашивает встроенную кнопку-стрелку
-- через SkinButton и рисует поверх неё свой символ ▼/v.
function auction:SkinDropdown(dropdown)
    if not dropdown or dropdown._epbaSkinned then return end
    self:Shape(dropdown)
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
            local symbols = self.theme.symbols or {}
            self:SetSymbolText(arrow, math.max(10, math.floor(h * 0.7)), symbols.arrowDown or "▼", symbols.arrowFallback or "v")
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

-- ============================================================
-- Стиль раскрытых выпадающих списков
-- ============================================================
-- UIDropDownMenu показывает пункты не внутри кнопки-дропдауна, а в общих
-- фреймах DropDownList1..N. Их фон состоит из двух дочерних фреймов
-- (Backdrop / MenuBackdrop), а строки — из кнопок DropDownListNButtonM.
-- Перекрашиваем их один раз при каждом открытии: в круглой теме — скруглённая
-- панель темы, в квадратной — тонкая 1px-рамка; подсветка строки — в цвет
-- кнопок при наведении, стрелки и галочки — в акцент.
local function SkinDropDownBackdrop(frame)
    if not frame or frame._epbaMenuBackdropStyled then return end
    auction:Shape(frame)
    local c = auction.theme.colors
    frame:SetBackdrop({
        bgFile = FLAT,
        edgeFile = FLAT,
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    frame:SetBackdropColor(c.panel[1], c.panel[2], c.panel[3], c.panel[4])
    frame:SetBackdropBorderColor(c.windowBorder[1], c.windowBorder[2], c.windowBorder[3], c.windowBorder[4])
    frame._epbaMenuBackdropStyled = true
end

local function SkinDropDownListButton(button)
    if not button or button._epbaMenuButtonStyled then return end
    local c = auction.theme.colors
    local name = button:GetName()
    if not name then return end
    local highlight = _G[name .. "Highlight"]
    if highlight then
        highlight:SetTexture(FLAT)
        highlight:SetVertexColor(c.buttonHover[1], c.buttonHover[2], c.buttonHover[3], 0.85)
        -- режим ADD из шаблона оставляем: на тёмном фоне это мягкая подсветка
    end
    local check = _G[name .. "Check"]
    if check then check:SetVertexColor(c.accent[1], c.accent[2], c.accent[3], 1) end
    local uncheck = _G[name .. "UnCheck"]
    if uncheck then uncheck:SetVertexColor(0.42, 0.42, 0.42, 0.9) end
    local arrow = _G[name .. "ExpandArrow"]
    if arrow then
        local arrowTexture = arrow.GetNormalTexture and arrow:GetNormalTexture()
        if arrowTexture then arrowTexture:SetVertexColor(c.accent[1], c.accent[2], c.accent[3]) end
    end
    button._epbaMenuButtonStyled = true
end

function auction:SkinDropDownLists()
    local maxLevel = UIDROPDOWNMENU_MAXLEVELS or 2
    local maxButton = UIDROPDOWNMENU_MAXBUTTONS or 8
    for level = 1, maxLevel do
        local list = _G["DropDownList" .. level]
        if list then
            local name = list:GetName()
            if name then
                SkinDropDownBackdrop(_G[name .. "Backdrop"])
                SkinDropDownBackdrop(_G[name .. "MenuBackdrop"])
                for i = 1, maxButton do
                    SkinDropDownListButton(_G[name .. "Button" .. i])
                end
            end
        end
    end
end

-- ToggleDropDownMenu вызывается при каждом открытии/переоткрытии меню (в том
-- числе вложенных). hooksecurefunc срабатывает после штатного кода, когда
-- список уже показан и его ширина пересчитана. В тестах hooksecurefunc может
-- отсутствовать — тогда стилизация просто не подключается.
if hooksecurefunc and not auction._epbaDropDownListsHooked then
    auction._epbaDropDownListsHooked = true
    hooksecurefunc("ToggleDropDownMenu", function() auction:SkinDropDownLists() end)
end

-- ============================================================
-- Минималистичные скрывающиеся скроллбары
-- ============================================================
-- Вместо массивной стандартной полосы со стрелками — тонкая дорожка и
-- прямоугольник-ползунок. Они видны только при наведении курсора на
-- прокручиваемую область/полосу или после прокрутки, затем плавно исчезают.
-- Сама полоса Blizzard остаётся (её value/minmax/thumb использует
-- UIPanelScrollFrameTemplate), мы лишь прячем штатные текстуры, сужаем её до
-- 6 px и перекрашиваем ThumbTexture в акцентную заливку.
local SCROLLBAR_WIDTH = 6
local SCROLLBAR_TRACK_WIDTH = 4
local SCROLLBAR_FADE_TIME = 0.12
local SCROLLBAR_HIDE_DELAY = 1.0
local SCROLLBAR_LEAVE_DELAY = 0.12
-- Единый правый резерв прокручиваемого контента: 6 px самой полосы + 6 px зазора.
-- Живёт рядом со SkinScrollBar, чтобы окна не подбирали отступы на глаз.
auction.SCROLLBAR_GUTTER = 12

function auction:SkinScrollBar(scrollBar)
    if not scrollBar then return end
    -- Полоса всегда прижата к правому краю СВОЕГО ScrollFrame и не зависит от
    -- того, какие точки ему успели поставить до вызова SkinScrollBar. Это
    -- убирает старые разъезды: +22 px снаружи, 0, -17/17 и т.п.
    local ownerScroll = scrollBar.GetParent and scrollBar:GetParent() or nil
    if ownerScroll then
        scrollBar:ClearAllPoints()
        scrollBar:SetPoint("TOPRIGHT", ownerScroll, "TOPRIGHT", 0, -3)
        scrollBar:SetPoint("BOTTOMRIGHT", ownerScroll, "BOTTOMRIGHT", 0, 3)
    end
    if scrollBar._epbaSkinned then return end
    local c = self.theme.colors
    self:HideDefaultTextures(scrollBar)

    local name = scrollBar.GetName and scrollBar:GetName()
    local up = scrollBar.ScrollUpButton or (name and _G[name .. "ScrollUpButton"])
    local down = scrollBar.ScrollDownButton or (name and _G[name .. "ScrollDownButton"])
    local thumb = scrollBar.ThumbTexture or (name and _G[name .. "ThumbTexture"])

    -- Стрелки больше не рисуем и не даём им перехватывать мышь. Гасим и
    -- alpha, и мышь: если шаблон Blizzard попробует показать их сам, они
    -- останутся невидимыми.
    if up then
        up:EnableMouse(false)
        up:SetAlpha(0)
        up:Hide()
    end
    if down then
        down:EnableMouse(false)
        down:SetAlpha(0)
        down:Hide()
    end

    scrollBar:SetWidth(SCROLLBAR_WIDTH)
    if scrollBar.SetBackdrop then scrollBar:SetBackdrop(nil) end

    -- Старые вызовы SkinScrollBar оставляли сверху/снизу отступы по 17-20 px
    -- под кнопки-стрелки. Стрелок больше нет — поджимаем вертикальные поля до
    -- 3 px, чтобы тонкая дорожка шла почти на всю высоту прокручиваемой зоны.
    local p1, rel1, rp1, x1, y1 = scrollBar:GetPoint(1)
    local p2, rel2, rp2, x2, y2 = scrollBar:GetPoint(2)
    if p1 and p2 and rel1 and rel2 and y1 and y2 then
        local function SmallMargin(y)
            if y < 0 then return -math.min(-y, 3) end
            return math.min(y, 3)
        end
        scrollBar:ClearAllPoints()
        scrollBar:SetPoint(p1, rel1, rp1, x1 or 0, SmallMargin(y1))
        scrollBar:SetPoint(p2, rel2, rp2, x2 or 0, SmallMargin(y2))
    end

    scrollBar:SetAlpha(0)
    scrollBar._epbaAlpha = 0
    scrollBar._epbaTarget = 0
    scrollBar._epbaFading = false

    -- Дорожка: тонкая полупрозрачная полоса на всю высоту скроллбара.
    local track = scrollBar:CreateTexture(nil, "BACKGROUND")
    track:SetTexture("Interface\\Buttons\\WHITE8x8")
    track:SetVertexColor(c.accent[1], c.accent[2], c.accent[3], 0.18)
    track:SetPoint("TOP", scrollBar, "TOP", 0, 0)
    track:SetPoint("BOTTOM", scrollBar, "BOTTOM", 0, 0)
    track:SetWidth(SCROLLBAR_TRACK_WIDTH)
    scrollBar._epbaTrack = track

    -- Ползунок: уже существующий ThumbTexture слайдера (его двигает и меняет
    -- ему высоту сам ScrollFrame), только теперь это прямоугольник акцентного
    -- цвета без стандартной текстуры-«капли».
    if thumb then
        thumb:SetTexture("Interface\\Buttons\\WHITE8x8")
        thumb:SetVertexColor(c.accent[1], c.accent[2], c.accent[3], 0.9)
        thumb:SetWidth(SCROLLBAR_TRACK_WIDTH)
        thumb:SetAlpha(1)   -- HideDefaultTextures выше погасил все текстуры
        thumb:Show()
        scrollBar._epbaThumb = thumb
    end

    local function ShowBar(bar)
        if not bar:IsShown() then return end
        if bar._epbaHideTimer then
            self:CancelTimer(bar._epbaHideTimer)
            bar._epbaHideTimer = nil
        end
        bar._epbaTarget = 1
        bar._epbaFading = true
    end

    local function ScheduleHide(bar, delay)
        if bar._epbaHideTimer then self:CancelTimer(bar._epbaHideTimer) end
        bar._epbaHideTimer = self:ScheduleTimer(function()
            bar._epbaHideTimer = nil
            if bar._epbaHoverScroll or bar._epbaHoverBar or bar._epbaDragging then return end
            bar._epbaTarget = 0
            bar._epbaFading = true
        end, delay or SCROLLBAR_HIDE_DELAY)
    end

    -- Плавное появление/исчезновение: alpha меняется только пока идёт переход,
    -- в остальное время апдейт ничего не делает.
    scrollBar:HookScript("OnUpdate", function(bar, elapsed)
        if not bar._epbaFading then return end
        local alpha = bar._epbaAlpha or 0
        local target = bar._epbaTarget or 0
        local step = elapsed / SCROLLBAR_FADE_TIME
        if alpha < target then
            alpha = math.min(target, alpha + step)
        else
            alpha = math.max(target, alpha - step)
        end
        bar._epbaAlpha = alpha
        bar:SetAlpha(alpha)
        if alpha == target then bar._epbaFading = false end
    end)

    scrollBar:HookScript("OnEnter", function(bar)
        bar._epbaHoverBar = true
        ShowBar(bar)
    end)
    scrollBar:HookScript("OnLeave", function(bar)
        bar._epbaHoverBar = false
        ScheduleHide(bar, SCROLLBAR_LEAVE_DELAY)
    end)
    scrollBar:HookScript("OnMouseDown", function(bar)
        bar._epbaDragging = true
        ShowBar(bar)
    end)
    scrollBar:HookScript("OnMouseUp", function(bar)
        bar._epbaDragging = false
        ScheduleHide(bar, SCROLLBAR_HIDE_DELAY)
    end)
    scrollBar:HookScript("OnHide", function(bar)
        bar._epbaHoverBar = false
        bar._epbaDragging = false
    end)

    -- Показ при наведении/прокрутке самой прокручиваемой области. Полоса —
    -- дочерний элемент ScrollFrame, поэтому её OnEnter/OnLeave работают и при
    -- наведении прямо на неё.
    local scroll = scrollBar:GetParent()
    if scroll and scroll.HookScript then
        scroll:HookScript("OnEnter", function()
            scrollBar._epbaHoverScroll = true
            ShowBar(scrollBar)
        end)
        scroll:HookScript("OnLeave", function()
            scrollBar._epbaHoverScroll = false
            ScheduleHide(scrollBar, SCROLLBAR_LEAVE_DELAY)
        end)
        scroll:HookScript("OnMouseWheel", function()
            ShowBar(scrollBar)
            ScheduleHide(scrollBar, SCROLLBAR_HIDE_DELAY)
        end)
        -- OnVerticalScroll срабатывает при любом изменении прокрутки (колесо,
        -- клавиши, перетаскивание ползунка).
        scroll:HookScript("OnVerticalScroll", function()
            ShowBar(scrollBar)
            ScheduleHide(scrollBar, SCROLLBAR_HIDE_DELAY)
        end)
        scroll:HookScript("OnHide", function()
            scrollBar._epbaHoverScroll = false
        end)
    end

    scrollBar._epbaSkinned = true
end
