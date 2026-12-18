local auction = EPBossAuction

-- ============================================================
-- home.lua — вкладка «Главная» (сводка при входе в игру)
-- ============================================================
-- Показывает персональную картину без захода в таблицу:
--   * слева — окно персонажа: 3D-модель (PlayerModel), имя цветом класса,
--     специализация;
--   * справа — карточки «Ваш ЕП», «Активные ставки», «Избранное»;
--   * все свои ставки по всем боссам: лидируете или вас перебили;
--   * клик по строке открывает этого босса и предмет на вкладке «Ставки».
-- Вкладка стоит первой и открывается при загрузке интерфейса; дальше в
-- течение сессии окно запоминает последнюю выбранную вкладку (tabs.lua).
-- ============================================================

local HOME_CONTENT_W = 384
local HOME_ROW_H = 36
local HOME_CARD_W = 123
local HOME_CARD_H = 68
local HOME_RIGHT_X = 218
local HOME_SCROLL_TOP = -141
local HOME_SCROLL_BOTTOM = 42
local HOME_TITLE_Y = -9
local HOME_CARDS_Y = -44
local HOME_SECTION_Y = -119
local HOME_LINE_Y = -136
local HOME_CHAR_X = 14
local HOME_CHAR_W = 190
local HOME_CHAR_TOP = -42
local HOME_CHAR_BOTTOM = 12

local LEADING_HEX = "|cff6bf58c"
local OUTBID_HEX = "|cffff7857"
local LEADING_COLOR = { 0.42, 0.96, 0.55 }
local OUTBID_COLOR = { 1.0, 0.47, 0.34 }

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

local function MakeStatCard(panel, x, labelText)
    local c = auction.theme.colors
    local card = CreateFrame("Frame", nil, panel)
    card:SetSize(HOME_CARD_W, HOME_CARD_H)
    card:SetPoint("TOPLEFT", panel, "TOPLEFT", x, HOME_CARDS_Y)
    Backdrop(card, c.button, c.border)

    local label = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -6)
    label:SetWidth(HOME_CARD_W - 16)
    label:SetWordWrap(false)
    label:SetTextColor(0.65, 0.65, 0.65)
    label:SetText(labelText)

    local value = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    value:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -21)
    value:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    value:SetText("—")

    local sub = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sub:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -42)
    sub:SetWidth(HOME_CARD_W - 16)
    sub:SetHeight(24)
    sub:SetJustifyH("LEFT")
    sub:SetWordWrap(false)
    sub:SetTextColor(0.7, 0.7, 0.7)
    return card, value, sub
end

local function PaintHomeRowBackground(row)
    if (row.index or 0) % 2 == 0 then
        row.bg:SetTexture(1, 1, 1, 0.035)
    else
        row.bg:SetTexture(0, 0, 0, 0)
    end
end

local function CreateHomeRow(self)
    local content = self.homeContent
    local c = self.theme.colors
    local row = CreateFrame("Button", nil, content)
    row:SetSize(HOME_CONTENT_W, HOME_ROW_H)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetTexture("Interface\\Buttons\\WHITE8x8")

    row.itemText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.itemText:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -5)
    row.itemText:SetWidth(250)
    row.itemText:SetJustifyH("LEFT")
    row.itemText:SetWordWrap(false)
    row.itemText:SetTextColor(1, 0.8, 0)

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
        r.bg:SetTexture(c.accent[1], c.accent[2], c.accent[3], 0.14)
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

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, HOME_TITLE_Y)
    title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    title:SetText("Главная")

    local status = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -12)
    status:SetWidth(330)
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

    local _, epValue, epSub = MakeStatCard(panel, HOME_RIGHT_X, "Ваш ЕП")
    self.homeEPValue, self.homeEPSub = epValue, epSub
    local _, bidsValue, bidsSub = MakeStatCard(panel, HOME_RIGHT_X + HOME_CARD_W + 8, "Активные ставки")
    self.homeBidsValue, self.homeBidsSub = bidsValue, bidsSub
    local _, watchedValue, watchedSub = MakeStatCard(panel, HOME_RIGHT_X + (HOME_CARD_W + 8) * 2, "Избранное")
    self.homeWatchedValue, self.homeWatchedSub = watchedValue, watchedSub

    local sectionTitle = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sectionTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", HOME_RIGHT_X, HOME_SECTION_Y)
    sectionTitle:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    sectionTitle:SetText("Мои ставки")
    self.homeBidsTitle = sectionTitle

    local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, HOME_SECTION_Y - 2)
    hint:SetTextColor(0.55, 0.55, 0.55)
    hint:SetText("Нажмите на строку, чтобы открыть предмет в таблице")

    local line = panel:CreateTexture(nil, "ARTWORK")
    line:SetTexture(c.accent[1], c.accent[2], c.accent[3], 0.25)
    line:SetPoint("TOPLEFT", panel, "TOPLEFT", HOME_RIGHT_X, HOME_LINE_Y)
    line:SetSize(HOME_CONTENT_W, 1)

    local scroll = CreateFrame("ScrollFrame", "EPBossAuctionHomeScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", HOME_RIGHT_X, HOME_SCROLL_TOP)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, HOME_SCROLL_BOTTOM)
    local scrollBar = _G["EPBossAuctionHomeScrollScrollBar"]
    if scrollBar then
        scrollBar:ClearAllPoints()
        scrollBar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 0, 0)
        scrollBar:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 0, 0)
        self:SkinScrollBar(scrollBar)
    end
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(HOME_CONTENT_W, 1)
    scroll:SetScrollChild(content)
    self.homeScroll, self.homeContent = scroll, content

    local empty = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    empty:SetPoint("CENTER", scroll, "CENTER", 0, 0)
    empty:SetWidth(HOME_CONTENT_W - 36)
    empty:SetJustifyH("CENTER")
    empty:SetTextColor(0.6, 0.6, 0.6)
    empty:SetText("У вас пока нет активных ставок.\nОткройте вкладку «Ставки», выберите босса и предмет — ваши ставки появятся здесь.")
    self.homeEmpty = empty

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

    panel:SetScript("OnShow", function()
        if auction.homeModel then
            auction.homeModel:SetUnit("player")
        end
        auction:RefreshHome()
    end)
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

function auction:RefreshHome()
    if not self.homePanel then return end
    local c = self.theme.colors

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
    self.homeStatusText:SetText(table.concat(statusParts, "  ·  "))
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

    self.homeWatchedValue:SetText(tostring(self:GetWatchedCount()))
    self.homeWatchedSub:SetText(self:IsWatchlistOnly() and "★-фильтр включён" or "Отмечено звёздочкой")

    for i, entry in ipairs(entries) do
        local row = self.homeRows[i]
        if not row then
            row = CreateHomeRow(self)
            self.homeRows[i] = row
        end
        row.index = i
        row.boss = entry.boss
        row.itemID = entry.itemID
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
