local auction = EPBossAuction

-- ============================================================
-- home.lua — адаптивная вкладка «Главная» (сводка при входе в игру)
-- ============================================================
-- Слева — окно персонажа (3D-модель, имя цветом класса, специализация).
-- Справа — сводка и всё то, что раньше занимало только узкую колонку:
--   * на узком окне: три карточки «Ваш ЕП / Активные ставки / Избранное»
--     и «Мои ставки»; вёрстка остаётся привычной;
--   * на широком окне (rightW >= HOME_WIDE_RIGHT): пять карточек (добавляются
--     «Лидируете» и «Перебиты»), колонка «Мои ставки» становится уже, а справа
--     появляется сайдбар «Разделы» (плитки всех доступных вкладок) и
--     «Статистика рейда» (итоги журнала выдач). Всё пересчитывается при
--     изменении размера окна — пустого поля справа больше нет.
--   * клик по строке «Моих ставок» открывает босса/предмет на вкладке «Ставки».
-- Вкладка стоит первой и открывается при загрузке интерфейса; дальше в
-- течение сессии окно запоминает последнюю выбранную вкладку (tabs.lua).
-- ============================================================

local HOME_ROW_H = 36
local HOME_STAT_H = 68
local HOME_STAT_GAP = 8
local HOME_STAT_MIN_W = 110
local HOME_TITLE_Y = -9
local HOME_CARDS_Y = -44
local HOME_CHAR_X = 14
local HOME_CHAR_W = 190
local HOME_CHAR_TOP = -42
local HOME_CHAR_BOTTOM = 12
local HOME_RIGHT_X = 218          -- charX + charW + 14: общий левый край правой части
local HOME_RIGHT_PAD = 10         -- тот же правый резерв, что у старого списка ставок
local HOME_SIDEBAR_GAP = 16
local HOME_SIDEBAR_MIN_W = 280
local HOME_SIDEBAR_MAX_W = 390
local HOME_SIDEBAR_TOP_GAP = 12
local HOME_SIDEBAR_PAD = 12
local HOME_NAV_H = 30
local HOME_NAV_GAP = 6
local HOME_NAV_MIN_W = 96
local HOME_WIDE_RIGHT = 760        -- правая часть шире этого -> включается сайдбар
local HOME_SCROLL_BOTTOM = 42

local LEADING_HEX = "|cff6bf58c"
local OUTBID_HEX = "|cffff7857"
local LEADING_COLOR = { 0.42, 0.96, 0.55 }
local OUTBID_COLOR = { 1.0, 0.47, 0.34 }

-- Короткие подписи для плиток-разделов (полные названия — в тултипе и в
-- подсказках). «Посещения» короче «Посещаемости» и влезает в узкий сайдбар.
local HOME_NAV_LABELS = {
    bids = "Ставки",
    favorites = "Избранное",
    attendance = "Посещения",
    reserve = "Резерв",
    stats = "Статистика",
    bis = "BiS-листы",
    games = "Мини-игры",
    settings = "Настройки",
}

-- Строки мини-сводки журнала выдач в сайдбаре. Считаем прямо здесь, без
-- зависимости от модуля «Статистика»: журнал ведёт ядро (lootlog.lua).
local HOME_LOG_ROWS = {
    { key = "items",  label = "Выдано предметов", money = false },
    { key = "spent",  label = "Потрачено ЕП", money = true },
    { key = "awards", label = "Начислений рейду", money = false },
    { key = "awarded", label = "Начислено рейду ЕП", money = true },
}

local function Backdrop(frame, bg, border)
    auction:Shape(frame)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end

local function MakeStatCard(panel, labelText)
    local c = auction.theme.colors
    local card = CreateFrame("Frame", nil, panel)
    card:SetSize(HOME_STAT_MIN_W, HOME_STAT_H)
    Backdrop(card, c.button, c.border)

    local label = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    label:SetPoint("TOP", card, "TOP", 0, -6)
    label:SetWidth(HOME_STAT_MIN_W - 16)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    label:SetText(labelText)

    local value = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    value:SetPoint("TOP", card, "TOP", 0, -20)
    value:SetWidth(HOME_STAT_MIN_W - 16)
    value:SetJustifyH("CENTER")
    value:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    value:SetText("—")

    local sub = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sub:SetPoint("TOP", card, "TOP", 0, -41)
    sub:SetWidth(HOME_STAT_MIN_W - 16)
    sub:SetHeight(24)
    sub:SetJustifyH("CENTER")
    sub:SetWordWrap(false)
    sub:SetTextColor(0.7, 0.7, 0.7)
    card.label, card.value, card.sub = label, value, sub
    return card, value, sub
end

local function PaintHomeRowBackground(row)
    local colors = auction:GetTableRowColors()
    local c
    if row.bidStatus == "leading" then c = colors.leading
    elseif row.bidStatus == "outbid" then c = colors.outbid
    elseif (row.index or 0) % 2 == 0 then c = colors.even
    else c = colors.odd end
    row:SetBackdropColor(c[1], c[2], c[3], c[4])
end

local function CreateHomeRow(self)
    local content = self.homeContent
    local c = self.theme.colors
    local row = CreateFrame("Button", nil, content)
    row:SetSize(378, HOME_ROW_H)

    auction:Shape(row)
    row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    row:SetBackdropColor(0, 0, 0, 0)

    row.itemText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.itemText:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -5)
    row.itemText:SetWidth(250)
    row.itemText:SetJustifyH("LEFT")
    row.itemText:SetWordWrap(false)
    row.itemText:SetTextColor(0.95, 0.93, 0.86)

    row.bossText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.bossText:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 6, 5)
    row.bossText:SetWidth(230)
    row.bossText:SetJustifyH("LEFT")
    row.bossText:SetWordWrap(false)
    row.bossText:SetTextColor(0.65, 0.65, 0.65)

    row.amountText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.amountText:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -6, 5)
    row.amountText:SetWidth(140)
    row.amountText:SetJustifyH("RIGHT")
    row.amountText:SetWordWrap(false)

    row.statusText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.statusText:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -6)
    row.statusText:SetWidth(110)
    row.statusText:SetJustifyH("RIGHT")
    row.statusText:SetWordWrap(false)

    row:SetScript("OnEnter", function(r)
        if not r.itemID then return end
        local colors = auction:GetTableRowColors()
        local tint = colors.hover
        if r.bidStatus == "leading" then tint = colors.leadingHover
        elseif r.bidStatus == "outbid" then tint = colors.outbidHover end
        r:SetBackdropColor(tint[1], tint[2], tint[3], tint[4])
        GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink("item:" .. r.itemID)
        GameTooltip:AddLine("Нажмите, чтобы открыть предмет в таблице ставок", 0.5, 1, 0.5, true)
        auction:AppendItemClickHint()
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(r)
        GameTooltip:Hide()
        PaintHomeRowBackground(r)
    end)
    row:SetScript("OnClick", function(r, button)
        if button == "LeftButton" and auction:HandleItemModifiedClick(r.itemID) then return end
        if r.boss and r.itemID then auction:OpenHomeBid(r.boss, r.itemID) end
    end)
    return row
end

-- Доступные вкладки для плиток сайдбара: без самой «Главной», в порядке order.
function auction:GetHomeNavDefs()
    local list = {}
    local hasAccess = self:HasOfficerAccess()
    for key, def in pairs(self.tabDefs or {}) do
        if key ~= "home" and (def.public or hasAccess) then
            list[#list + 1] = { key = key, def = def }
        end
    end
    table.sort(list, function(a, b)
        local ao, bo = a.def.order or 50, b.def.order or 50
        if ao ~= bo then return ao < bo end
        return tostring(a.key) < tostring(b.key)
    end)
    return list
end

function auction:GetHomeNavTile(key, def)
    self.homeNavTiles = self.homeNavTiles or {}
    local tile = self.homeNavTiles[key]
    if tile then return tile end
    local c = self.theme.colors
    tile = CreateFrame("Button", nil, self.homeSidebar)
    self:SkinButton(tile)
    tile.icon = tile:CreateTexture(nil, "ARTWORK")
    tile.icon:SetSize(14, 14)
    tile.icon:SetPoint("LEFT", tile, "LEFT", 8, 0)
    tile.icon:SetTexture((def and def.icon) or "Interface\\Icons\\INV_Misc_QuestionMark")
    if not tile.icon:GetTexture() then
        tile.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
    tile.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    tile.label = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tile.label:SetPoint("LEFT", tile.icon, "RIGHT", 5, 0)
    tile.label:SetJustifyH("LEFT")
    tile.label:SetWordWrap(false)
    tile.label:SetTextColor(0.90, 0.88, 0.82)
    tile.label:SetText(HOME_NAV_LABELS[key] or (def and def.label) or key)
    tile.tabKey = key

    tile:SetScript("OnClick", function() auction:ShowMainTab(key) end)
    tile:HookScript("OnEnter", function(t)
        GameTooltip:SetOwner(t, "ANCHOR_RIGHT")
        GameTooltip:AddLine((def and def.label) or key, c.accent[1], c.accent[2], c.accent[3])
        if def and def.desc then GameTooltip:AddLine(def.desc, 0.8, 0.8, 0.8, true) end
        GameTooltip:Show()
    end)
    tile:HookScript("OnLeave", function() GameTooltip:Hide() end)

    self.homeNavTiles[key] = tile
    return tile
end

-- Создаёт недостающие плитки под текущий набор модулей/прав и прячет лишние.
function auction:RefreshHomeNav()
    if not self.homeSidebar then return {} end
    local defs = self:GetHomeNavDefs()
    local seen = {}
    for _, item in ipairs(defs) do
        seen[item.key] = true
        local tile = self:GetHomeNavTile(item.key, item.def)
        tile:Show()
    end
    for key, tile in pairs(self.homeNavTiles or {}) do
        if not seen[key] then tile:Hide() end
    end
    self.homeNavDefs = defs
    return defs
end

-- Метрики правой части. На узком окне — привычные три карточки в один ряд;
-- на широком — пять карточек, а список ставок уступает ширину сайдбару.
function auction:GetHomeLayout()
    local panel = self.homePanel
    local width = panel and panel:GetWidth() or 635
    if not width or width < 400 then width = 635 end
    local rightW = math.max(260, width - HOME_RIGHT_X - HOME_RIGHT_PAD)
    local wide = rightW >= HOME_WIDE_RIGHT

    local cols = 3
    if wide then
        cols = math.min(5, math.max(3, math.floor((rightW + HOME_STAT_GAP) / (HOME_STAT_MIN_W + HOME_STAT_GAP))))
    end
    local statW = math.floor((rightW - HOME_STAT_GAP * (cols - 1)) / cols)
    local statRows = wide and math.ceil(5 / cols) or 1
    local cardsBottom = HOME_CARDS_Y - statRows * HOME_STAT_H - math.max(0, statRows - 1) * HOME_STAT_GAP

    local sidebarW, mainW = 0, rightW
    if wide then
        sidebarW = math.max(HOME_SIDEBAR_MIN_W, math.min(HOME_SIDEBAR_MAX_W, math.floor(rightW * 0.38)))
        mainW = rightW - sidebarW - HOME_SIDEBAR_GAP
    end
    return {
        width = width, rightW = rightW, wide = wide,
        statCols = cols, statRows = statRows, statW = statW, cardsBottom = cardsBottom,
        sidebarW = sidebarW, mainW = mainW,
    }
end

function auction:LayoutHomeSidebar(m, c)
    local sidebar = self.homeSidebar
    if not sidebar then return end
    if not m.wide then
        sidebar:Hide()
        return
    end
    local panel = self.homePanel
    sidebar:ClearAllPoints()
    sidebar:SetPoint("TOPLEFT", panel, "TOPLEFT", HOME_RIGHT_X + m.mainW + HOME_SIDEBAR_GAP, m.cardsBottom - HOME_SIDEBAR_TOP_GAP)
    sidebar:SetWidth(m.sidebarW)
    sidebar:Show()

    local defs = self:RefreshHomeNav()
    local pad = HOME_SIDEBAR_PAD
    local navW = math.max(80, m.sidebarW - pad * 2)
    self.homeSidebarTitle:ClearAllPoints()
    self.homeSidebarTitle:SetPoint("TOPLEFT", sidebar, "TOPLEFT", pad, -10)

    local cols = 1
    if #defs > 0 then
        cols = math.max(2, math.min(#defs, math.floor((navW + HOME_NAV_GAP) / (HOME_NAV_MIN_W + HOME_NAV_GAP))))
    end
    local rows = math.ceil(#defs / cols)
    local tileW = math.floor((navW - HOME_NAV_GAP * (cols - 1)) / cols)
    local navTop = 32
    for i, item in ipairs(defs) do
        local tile = self.homeNavTiles[item.key]
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        tile:ClearAllPoints()
        tile:SetSize(tileW, HOME_NAV_H)
        tile:SetPoint("TOPLEFT", sidebar, "TOPLEFT", pad + col * (tileW + HOME_NAV_GAP), -(navTop + row * (HOME_NAV_H + HOME_NAV_GAP)))
        tile.label:SetWidth(math.max(20, tileW - 28))
    end

    local afterNav = navTop + rows * HOME_NAV_H + math.max(0, rows - 1) * HOME_NAV_GAP
    local lineY = afterNav + 10
    self.homeSidebarLine:ClearAllPoints()
    self.homeSidebarLine:SetPoint("TOPLEFT", sidebar, "TOPLEFT", pad, -lineY)
    self.homeSidebarLine:SetSize(navW, 1)

    local logTitleY = lineY + 10
    self.homeLogHeading:ClearAllPoints()
    self.homeLogHeading:SetPoint("TOPLEFT", sidebar, "TOPLEFT", pad, -logTitleY)
    local rowsTop = logTitleY + 22
    for i, row in ipairs(self.homeLogRows) do
        local y = rowsTop + (i - 1) * 21
        row.label:ClearAllPoints()
        row.label:SetPoint("TOPLEFT", sidebar, "TOPLEFT", pad, -y)
        row.label:SetWidth(math.max(80, navW - 68))
        row.value:ClearAllPoints()
        row.value:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -pad, -y)
    end
    local bottom = rowsTop + #self.homeLogRows * 21 + 8
    sidebar:SetSize(m.sidebarW, bottom)
end

-- Пересчитывает всю геометрию «Главной» под текущую ширину. Вызывается из
-- OnSizeChanged, OnShow и RefreshHome; новых фреймов не создаёт (кроме
-- ленивого создания плиток разделов при появлении новых вкладок).
function auction:LayoutHome()
    local panel = self.homePanel
    if not panel then return end
    local c = self.theme.colors
    local m = self:GetHomeLayout()
    local shownCards = m.wide and self.homeStatCardsWide or self.homeStatCardsBase

    for _, card in ipairs(self.homeStatCardsWide or {}) do card:Hide() end
    for i, card in ipairs(shownCards) do
        local col, row = (i - 1) % m.statCols, math.floor((i - 1) / m.statCols)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", panel, "TOPLEFT",
            HOME_RIGHT_X + col * (m.statW + HOME_STAT_GAP),
            HOME_CARDS_Y - row * (HOME_STAT_H + HOME_STAT_GAP))
        card:SetSize(m.statW, HOME_STAT_H)
        card.label:SetWidth(math.max(20, m.statW - 16))
        card.value:SetWidth(math.max(20, m.statW - 16))
        card.sub:SetWidth(math.max(20, m.statW - 16))
        card:Show()
    end

    local sectionY = m.cardsBottom - 12
    self.homeBidsTitle:ClearAllPoints()
    self.homeBidsTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", HOME_RIGHT_X, sectionY)
    self.homeBidsHint:ClearAllPoints()
    self.homeBidsHint:SetPoint("TOPRIGHT", panel, "TOPLEFT", HOME_RIGHT_X + m.mainW, sectionY - 2)
    local lineY = sectionY - 15
    self.homeBidsLine:ClearAllPoints()
    self.homeBidsLine:SetPoint("TOPLEFT", panel, "TOPLEFT", HOME_RIGHT_X, lineY)
    self.homeBidsLine:SetSize(m.mainW, 1)

    local scrollTop = lineY - 4
    self.homeScroll:ClearAllPoints()
    self.homeScroll:SetPoint("TOPLEFT", panel, "TOPLEFT", HOME_RIGHT_X, scrollTop)
    self.homeScroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMLEFT", HOME_RIGHT_X + m.mainW, HOME_SCROLL_BOTTOM)

    local contentW = math.max(120, m.mainW - (self.SCROLLBAR_GUTTER or 12))
    self.homeListW = contentW
    self.homeContent:SetWidth(contentW)
    self.homeEmpty:SetWidth(math.max(100, contentW - 36))
    for _, row in ipairs(self.homeRows or {}) do
        row:SetWidth(contentW)
        row.itemText:SetWidth(math.max(120, contentW - 128))
        row.bossText:SetWidth(math.max(100, contentW - 148))
    end
    self:LayoutHomeSidebar(m, c)
end

function auction:CreateHomePanel(frame)
    local c = self.theme.colors
    local panel = CreateFrame("Frame", "EPBossAuctionHomePanel", frame)
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -45)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 16)
    Backdrop(panel, c.surface, c.surfaceBorder)
    self:SkinPanel(panel)
    panel:Hide()
    self.homePanel = panel
    self.homeRows = {}
    self.homeStatCardsBase = {}
    self.homeStatCardsWide = {}
    self.homeNavTiles = {}
    self.homeLogRows = {}

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, HOME_TITLE_Y)
    title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    title:SetText("Главная")

    local status = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -12)
    status:SetWidth(420)
    status:SetJustifyH("RIGHT")
    status:SetWordWrap(false)
    self.homeStatusText = status

    -- Левая колонка: окно персонажа. 3D-модель PlayerModel показывает
    -- текущую экипировку; под ней — имя цветом класса и специализация.
    local charFrame = CreateFrame("Frame", "EPBossAuctionHomeCharacter", panel)
    charFrame:SetPoint("TOPLEFT", panel, "TOPLEFT", HOME_CHAR_X, HOME_CHAR_TOP)
    charFrame:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", HOME_CHAR_X, HOME_CHAR_BOTTOM)
    charFrame:SetWidth(HOME_CHAR_W)
    Backdrop(charFrame, c.button, c.border)
    self.homeCharacterFrame = charFrame

    local charCaption = charFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    charCaption:SetPoint("TOPLEFT", charFrame, "TOPLEFT", 10, -8)
    charCaption:SetTextColor(0.65, 0.65, 0.65)
    charCaption:SetText("Ваш персонаж")

    local model = CreateFrame("PlayerModel", "EPBossAuctionHomeModel", charFrame)
    model:SetPoint("TOPLEFT", charFrame, "TOPLEFT", 2, -24)
    model:SetPoint("BOTTOMRIGHT", charFrame, "BOTTOMRIGHT", -2, 46)
    -- Штатная инициализация модели (как у InspectModelFrame): стартовый
    -- разворот 0.61 рад и пересчёт камеры при смене масштаба интерфейса.
    if Model_OnLoad then Model_OnLoad(model, MODELFRAME_MAX_PLAYER_ZOOM or 0.8) end
    model:SetUnit("player")
    self.homeModel = model

    local charSpec = charFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    charSpec:SetPoint("BOTTOM", charFrame, "BOTTOM", 0, 10)
    charSpec:SetJustifyH("CENTER")
    charSpec:SetTextColor(0.7, 0.7, 0.7)
    self.homeCharSpecText = charSpec

    local charName = charFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    charName:SetPoint("BOTTOM", charSpec, "TOP", 0, 2)
    charName:SetJustifyH("CENTER")
    self.homeCharNameText = charName

    -- Пять карточек: три базовые видны всегда, ещё две — только на широком окне.
    local epCard, epValue, epSub = MakeStatCard(panel, "Ваш ЕП")
    self.homeEPValue, self.homeEPSub = epValue, epSub
    local activeCard, bidsValue, bidsSub = MakeStatCard(panel, "Активные ставки")
    self.homeBidsValue, self.homeBidsSub = bidsValue, bidsSub
    local watchedCard, watchedValue, watchedSub = MakeStatCard(panel, "Избранное")
    self.homeWatchedValue, self.homeWatchedSub = watchedValue, watchedSub
    local leadingCard, leadingValue, leadingSub = MakeStatCard(panel, "Лидируете")
    self.homeLeadingValue, self.homeLeadingSub = leadingValue, leadingSub
    local outbidCard, outbidValue, outbidSub = MakeStatCard(panel, "Перебиты")
    self.homeOutbidValue, self.homeOutbidSub = outbidValue, outbidSub
    leadingValue:SetTextColor(LEADING_COLOR[1], LEADING_COLOR[2], LEADING_COLOR[3])
    outbidValue:SetTextColor(OUTBID_COLOR[1], OUTBID_COLOR[2], OUTBID_COLOR[3])
    leadingSub:SetText("Ваши ставки на первом месте")
    outbidSub:SetText("Ставки, которые нужно поднять")
    self.homeStatCardsBase = { epCard, activeCard, watchedCard }
    self.homeStatCardsWide = { epCard, activeCard, leadingCard, outbidCard, watchedCard }

    local sectionTitle = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sectionTitle:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    sectionTitle:SetText("Мои ставки")
    self.homeBidsTitle = sectionTitle

    local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPRIGHT", panel, "TOPLEFT", HOME_RIGHT_X, HOME_CARDS_Y - 14)
    hint:SetTextColor(0.55, 0.55, 0.55)
    hint:SetText("Нажмите на строку, чтобы открыть предмет в таблице")
    self.homeBidsHint = hint

    local line = panel:CreateTexture(nil, "ARTWORK")
    line:SetTexture(c.accent[1], c.accent[2], c.accent[3], 0.25)
    line:SetPoint("TOPLEFT", panel, "TOPLEFT", HOME_RIGHT_X, HOME_CARDS_Y - 24)
    line:SetSize(378, 1)
    self.homeBidsLine = line

    local scroll = CreateFrame("ScrollFrame", "EPBossAuctionHomeScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", HOME_RIGHT_X, HOME_CARDS_Y - 28)
    self.homeScroll = scroll
    local scrollBar = _G["EPBossAuctionHomeScrollScrollBar"]
    if scrollBar then self:SkinScrollBar(scrollBar) end
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(378, 1)
    scroll:SetScrollChild(content)
    self.homeContent = content

    local empty = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    empty:SetPoint("CENTER", scroll, "CENTER", 0, 0)
    empty:SetWidth(342)
    empty:SetJustifyH("CENTER")
    empty:SetTextColor(0.6, 0.6, 0.6)
    empty:SetText("У вас пока нет активных ставок.\nОткройте вкладку «Ставки», выберите босса и предмет — ваши ставки появятся здесь.")
    self.homeEmpty = empty

    -- Сайдбар «Разделы + Статистика рейда» — только для широкого окна (LayoutHome
    -- покажет его при rightW >= HOME_WIDE_RIGHT).
    local sidebar = CreateFrame("Frame", nil, panel)
    Backdrop(sidebar, c.button, c.border)
    sidebar:Hide()
    self.homeSidebar = sidebar

    local sidebarTitle = sidebar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sidebarTitle:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    sidebarTitle:SetText("Разделы")
    self.homeSidebarTitle = sidebarTitle

    local sidebarLine = sidebar:CreateTexture(nil, "ARTWORK")
    sidebarLine:SetTexture(c.accent[1], c.accent[2], c.accent[3], 0.25)
    sidebarLine:SetHeight(1)
    self.homeSidebarLine = sidebarLine

    local logHeading = sidebar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    logHeading:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    logHeading:SetText("Статистика рейда")
    self.homeLogHeading = logHeading

    for i, spec in ipairs(HOME_LOG_ROWS) do
        local label = sidebar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetText(spec.label)
        label:SetTextColor(0.7, 0.7, 0.7)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        local value = sidebar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        value:SetText("0")
        value:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
        value:SetJustifyH("RIGHT")
        self.homeLogRows[i] = { label = label, value = value }
    end

    local goButton = CreateFrame("Button", nil, panel)
    goButton:SetSize(160, 24)
    goButton:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 10)
    goButton:SetText("К таблице ставок")
    goButton:SetNormalFontObject(GameFontNormal)
    self:SkinButton(goButton)
    goButton:SetScript("OnClick", function() auction:ShowMainTab("bids") end)
    self.homeGoButton = goButton

    local version = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    version:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", HOME_RIGHT_X, 14)
    version:SetText("EPBossAuction " .. (self.version or ""))

    -- HookScript: не стираем Shape.OnSizeChanged, который перестраивает скругление.
    panel:HookScript("OnSizeChanged", function() auction:LayoutHome() end)
    panel:SetScript("OnShow", function()
        if auction.homeModel then
            auction.homeModel:SetUnit("player")
        end
        auction:LayoutHome()
        auction:RefreshHome()
    end)
    self:LayoutHome()
end

-- Все свои ставки по всем известным боссам. Сначала — перебитые (требуют
-- внимания), затем лидирующие; внутри — в порядке подземелий/боссов/предметов.
function auction:GetHomeBidEntries()
    local me = UnitName("player")
    local entries = {}
    if not me then return entries end

    local bossRank, itemRank = {}, {}
    for i, boss in ipairs(self.bossOrder or {}) do bossRank[boss] = i end
    for boss, items in pairs(self.bosses or {}) do
        local ranks = {}
        for i, id in ipairs(items) do ranks[id] = i end
        itemRank[boss] = ranks
    end

    for bossName, items in pairs(self.bids or {}) do
        if self.bosses and self.bosses[bossName] then
            for itemID, bids in pairs(items) do
                local myBid, topAmount
                for _, bid in ipairs(bids) do
                    if bid.player == me then myBid = bid end
                    if bid.amount > (topAmount or 0) then topAmount = bid.amount end
                end
                if myBid then
                    entries[#entries + 1] = {
                        boss = bossName,
                        itemID = itemID,
                        amount = myBid.amount,
                        isOffspec = myBid.isOffspec == true,
                        topAmount = topAmount or myBid.amount,
                        leading = myBid.amount >= (topAmount or myBid.amount),
                    }
                end
            end
        end
    end

    table.sort(entries, function(a, b)
        if a.leading ~= b.leading then return not a.leading end
        local ar, br = bossRank[a.boss] or 9999, bossRank[b.boss] or 9999
        if ar ~= br then return ar < br end
        local ai = (itemRank[a.boss] or {})[a.itemID] or 9999
        local bi = (itemRank[b.boss] or {})[b.itemID] or 9999
        if ai ~= bi then return ai < bi end
        return a.itemID < b.itemID
    end)
    return entries
end

-- Клик по строке «Моих ставок»: выбирает босса/предмет и открывает таблицу.
function auction:OpenHomeBid(bossName, itemID)
    if not bossName or not itemID or not self.bosses[bossName] then return end
    -- Если предмет был скрыт правым кликом в этой сессии — возвращаем его.
    if self.hiddenItems and self.hiddenItems[bossName] then
        self.hiddenItems[bossName][itemID] = nil
    end
    self.selectedInstance = self.bossToInstance[bossName]
    self.selectedBoss = bossName
    self.selectedItem = itemID
    self:UpdateBossDropdownText()
    if self.itemDropdown then
        UIDropDownMenu_SetText(self.itemDropdown, self:GetCachedItemName(itemID, bossName))
        UIDropDownMenu_Refresh(self.itemDropdown)
    end
    self:ShowMainTab("bids")
    self:RefreshSignupButtons()
    if self.bidBox then self.bidBox:SetFocus() end
end

-- Короткая сводка по журналу выдач для сайдбара «Главной». Намеренно не
-- зависит от модуля «Статистика»: журнал хранится в ядре и доступен всегда.
function auction:GetHomeLootSummary()
    local t = { items = 0, spent = 0, awards = 0, awarded = 0 }
    local log = self.GetLootLog and self:GetLootLog() or {}
    for _, r in ipairs(log) do
        if r.kind == "mass" then
            t.awards = t.awards + 1
            t.awarded = t.awarded + (tonumber(r.amount) or 0)
        elseif r.winner then
            t.items = t.items + 1
            if r.charged then t.spent = t.spent + (tonumber(r.chargedAmount) or 0) end
        end
    end
    return t
end

function auction:RefreshHome()
    if not self.homePanel then return end
    local c = self.theme.colors
    self:LayoutHome()

    local name = UnitName("player") or ""
    local _, class = UnitClass("player")
    local color = class and RAID_CLASS_COLORS[class]
    local specName
    if GetSpecialization then
        local index = GetSpecialization()
        if index then
            local _, spec = GetSpecializationInfo(index)
            if type(spec) == "string" then specName = spec end
        end
    end
    if color then
        self.homeCharNameText:SetTextColor(color.r, color.g, color.b, 1)
    else
        self.homeCharNameText:SetTextColor(1, 1, 1, 1)
    end
    self.homeCharNameText:SetText(name)
    self.homeCharSpecText:SetText(specName or "Без специализации")

    local isLM = self:IsLootMaster()
    local statusParts = {}
    if isLM then
        statusParts[#statusParts + 1] = "Вы — лутмастер"
    elseif self.lastLM and self.lastLM ~= "" then
        statusParts[#statusParts + 1] = "Лутмастер: " .. self.lastLM
    end
    statusParts[#statusParts + 1] = self.bidsLocked and "Ставки закрыты" or "Ставки открыты"
    self.homeStatusText:SetText(table.concat(statusParts, "  •  "))
    if self.bidsLocked then
        self.homeStatusText:SetTextColor(1, 0.38, 0.32)
    elseif isLM then
        self.homeStatusText:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    else
        self.homeStatusText:SetTextColor(0.65, 0.65, 0.65)
    end

    local ep = tonumber(self.myEP) or 0
    self.homeEPValue:SetText(self:FormatNumber(ep))
    if self.myEPNotFound then
        self.homeEPSub:SetText("EPGP не найден")
    else
        self.homeEPSub:SetText("Макс. ставка: " .. self:FormatNumber(self:GetMaxBidAmount(false)))
    end

    local entries = self:GetHomeBidEntries()
    local total, leading, outbid = #entries, 0, 0
    for _, entry in ipairs(entries) do
        if entry.leading then leading = leading + 1 else outbid = outbid + 1 end
    end
    self.homeBidsValue:SetText(tostring(total))
    if total == 0 then
        self.homeBidsSub:SetText("Ставок пока нет")
        self.homeBidsSub:SetTextColor(0.7, 0.7, 0.7)
    else
        self.homeBidsSub:SetText(LEADING_HEX .. "Лидируете: " .. leading .. "|r\n" .. OUTBID_HEX .. "Перебиты: " .. outbid .. "|r")
        self.homeBidsSub:SetTextColor(0.7, 0.7, 0.7)
    end
    self.homeLeadingValue:SetText(tostring(leading))
    self.homeOutbidValue:SetText(tostring(outbid))
    self.homeLeadingSub:SetText(leading > 0 and "Ваши ставки на первом месте" or "Пока нет лидирующих ставок")
    self.homeOutbidSub:SetText(outbid > 0 and "Ставки, которые нужно поднять" or "Перебитых ставок нет")
    self.homeBidsTitle:SetText(total > 0 and ("Мои ставки (" .. total .. ")") or "Мои ставки")

    self.homeWatchedValue:SetText(tostring(self:GetWatchedCount()))
    self.homeWatchedSub:SetText(self:IsWatchlistOnly() and "★-фильтр включён" or "Отмечено звёздочкой")

    local summary = self:GetHomeLootSummary()
    for i, spec in ipairs(HOME_LOG_ROWS) do
        local row = self.homeLogRows[i]
        if row then
            local value = tonumber(summary[spec.key]) or 0
            row.value:SetText(spec.money and self:FormatNumber(value) or tostring(value))
        end
    end

    for i, entry in ipairs(entries) do
        local row = self.homeRows[i]
        if not row then
            row = CreateHomeRow(self)
            self.homeRows[i] = row
        end
        row.index = i
        row.boss = entry.boss
        row.itemID = entry.itemID
        row.bidStatus = entry.leading and "leading" or "outbid"
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.homeContent, "TOPLEFT", 0, -(i - 1) * HOME_ROW_H)
        row.itemText:SetText(self:GetCachedItemName(entry.itemID, entry.boss))
        row.bossText:SetText(entry.boss)
        row.amountText:SetText(self:FormatNumber(entry.amount) .. (entry.isOffspec and " (O)" or ""))
        if entry.leading then
            row.statusText:SetText("Вы лидируете")
            row.statusText:SetTextColor(LEADING_COLOR[1], LEADING_COLOR[2], LEADING_COLOR[3])
        else
            row.statusText:SetText("Вас перебили")
            row.statusText:SetTextColor(OUTBID_COLOR[1], OUTBID_COLOR[2], OUTBID_COLOR[3])
        end
        PaintHomeRowBackground(row)
        row:Show()
    end
    for i = #entries + 1, #self.homeRows do
        self.homeRows[i]:Hide()
    end

    self.homeContent:SetHeight(math.max(1, #entries * HOME_ROW_H))
    if total == 0 then self.homeEmpty:Show() else self.homeEmpty:Hide() end
    self.homeGoButton:SetText(total == 0 and "Сделать ставку" or "К таблице ставок")
end

-- Отложенный RefreshHome (0.15 с): несколько SYNCH/изменений подряд
-- схлопываются в одно обновление. Если вкладка не видна — ничего не делаем.
function auction:HomeRefreshSoon()
    if not (self.homePanel and self.homePanel:IsShown()) then return end
    if self._homeRefreshTimer then return end
    self._homeRefreshTimer = self:ScheduleTimer(function()
        auction._homeRefreshTimer = nil
        if auction.homePanel and auction.homePanel:IsShown() then auction:RefreshHome() end
    end, 0.15)
end

auction:RegisterTab({
    key = "home", label = "Главная", order = 5, public = true,
    icon = "Interface\\Icons\\INV_Misc_Book_09",
    desc = "Сводка: ваш ЕП, активные ставки по всем боссам и избранные предметы",
    create = function(frame) auction:CreateHomePanel(frame) end,
    getPanel = function() return auction.homePanel end,
    onShow = function() end,   -- OnShow самой панели обновляет сводку
})
