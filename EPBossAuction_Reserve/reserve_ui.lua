local auction = EPBossAuction

-- ============================================================
-- reserve_ui.lua — вкладка «Резерв»: интерфейс
-- ============================================================
-- Данные, правила и сеть — в reserve.lua. Вкладку (как и Attendance) видят только
-- те, кто может редактировать офицерскую заметку (HasReserveAccess).
--
-- Панель занимает ту же область, что левая панель и таблица ставок вместе.
-- Сверху два ряда:
--   ряд 1: выбор босса (подземелье -> босс) | вид (босс / все резервы) | счётчик;
--   ряд 2: поле для ссылок + «Добавить» | Синхронизировать | Снять все.
-- Ниже таблица. Строка = предмет:
--   клик по названию — зарезервировать (1 копия) / снять;
--   «−» / «+» — число проданных копий (выдали покупателю — нажмите «−»;
--               на 0 резерв снимается и предмет снова открыт для ставок);
--   поле справа — заметка о покупателе (сохраняется по Enter или при уходе из поля);
--   «x» — снять резерв целиком.
-- Вид «босс» показывает все предметы выбранного босса, «все резервы» —
-- только зарезервированные, по всем боссам.
-- Хелперы стиля (кнопка/выпадающий список) берутся из attendance_ui.lua (auction.uiHelpers).
-- ============================================================

local ROW_H = 20
local GROUP_ROW_H = 24
local TITLE_Y = -7
local CARDS_Y = -40
local STATS_CARD_H = 46
local TABS_Y = -92
local FILTER_Y = -122
local HEADER_Y = -154
local CONTENT_WIDTH = 590
local NAME_X, NAME_W = 6, 262
local QTY_X = 276            -- «−» (16 px), число (28 px), «+» (16 px)
local NOTE_X, NOTE_W = 346, 170
local DEL_X = 524

-- Растягивание таблицы «Резерва» под ширину панели: все колонки и элементы
-- строки масштабируются от исходных 590 px. На узкой панели (как раньше)
-- возвращаются исходные координаты без изменений.
local function ReserveLayoutForWidth(width)
    if width <= CONTENT_WIDTH then
        return { nameX = NAME_X, nameW = NAME_W, qtyX = QTY_X, noteX = NOTE_X, noteW = NOTE_W, delX = DEL_X }
    end
    local f = width / CONTENT_WIDTH
    return {
        nameX = math.floor(NAME_X * f + 0.5),
        nameW = math.floor(NAME_W * f + 0.5),
        qtyX = math.floor(QTY_X * f + 0.5),
        noteX = math.floor(NOTE_X * f + 0.5),
        noteW = math.floor(NOTE_W * f + 0.5),
        delX = math.floor(DEL_X * f + 0.5),
    }
end

local function LayoutReserveCards(self, width)
    local cards = self.reserveStatCards
    if not cards or #cards == 0 then return end
    local gap = 8
    local cardW = math.floor((width - gap * (#cards - 1)) / #cards)
    for i, card in ipairs(cards) do
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", self.reservePanel, "TOPLEFT", 6 + (i - 1) * (cardW + gap), CARDS_Y)
        card:SetSize(cardW, STATS_CARD_H)
        card.label:SetWidth(math.max(20, cardW - 16))
        card.value:SetWidth(math.max(20, cardW - 16))
    end
end

auction.reserveView = "boss"     -- "boss" | "all" (только на время сессии)
auction.reserveBoss = nil        -- босс для вида "boss"
auction.reserveRows = {}

-- Маленькая кнопка внутри строки (16 px высотой).
local function SmallButton(parent, text, width, x, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 16)
    b:SetPoint("LEFT", parent, "LEFT", x, 0)
    b:SetText(text)
    b:SetNormalFontObject(GameFontNormal)
    auction:SkinButton(b)
    b:SetScript("OnClick", onClick)
    return b
end

-- ======================
-- Панель
-- ======================

function auction:CreateReservePanel(frame)
    local H = self.uiHelpers
    local panel = CreateFrame("Frame", "EPBossAuctionReservePanel", frame)
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -45)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 16)
    auction:Shape(panel)
    panel:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    panel:SetBackdropColor(unpack(auction.theme.colors.surface))
    panel:SetBackdropBorderColor(unpack(auction.theme.colors.surfaceBorder))
    self:SkinPanel(panel)
    panel:Hide()
    self.reservePanel = panel

    local c = self.theme.colors
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, TITLE_Y)
    title:SetText("Резерв")
    title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    local subtitle = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    subtitle:SetText("Предметы, закрытые для ставок у всего рейда")

    -- Карточки-сводки в том же стиле, что «Посещаемость» и «Статистика».
    self.reserveStatCards = {}
    local cardDefs = { "Активных резервов", "Копий", "Заметок покупателей", "Боссов с резервом" }
    for i, labelText in ipairs(cardDefs) do
        local card = CreateFrame("Frame", nil, panel)
        self:Shape(card)
        card:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        card:SetBackdropColor(c.button[1], c.button[2], c.button[3], c.button[4])
        card:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
        card.label = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        card.label:SetPoint("TOP", card, "TOP", 0, -5)
        card.label:SetWidth(100)
        card.label:SetJustifyH("CENTER")
        card.label:SetText(labelText)
        card.value = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        card.value:SetPoint("TOP", card, "TOP", 0, -20)
        card.value:SetWidth(100)
        card.value:SetJustifyH("CENTER")
        card.value:SetText("—")
        card.value:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
        self.reserveStatCards[i] = card
    end
    self.reserveStatPositions = self.reserveStatCards[1].value
    self.reserveStatCopies = self.reserveStatCards[2].value
    self.reserveStatNotes = self.reserveStatCards[3].value
    self.reserveStatBosses = self.reserveStatCards[4].value
    LayoutReserveCards(self, CONTENT_WIDTH)

    -- ---- Ряд 1 ----
    -- Выбор босса: Подземелье -> Босс
    local bossDropdown = H.MakeDropdown(panel, "EPBossAuctionReserveBossDropdown", 190, 6, TABS_Y, "Выберите босса ...")
    UIDropDownMenu_Initialize(bossDropdown, function(_, level)
        H.LockDropdownHeight(bossDropdown)
        level = level or 1
        if level == 1 then
            for _, instanceName in ipairs(auction.instanceOrder) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = instanceName
                info.value = instanceName
                info.hasArrow = true
                info.notCheckable = true
                UIDropDownMenu_AddButton(info, 1)
            end
        else
            for _, bossName in ipairs(auction.instances[UIDROPDOWNMENU_MENU_VALUE] or {}) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = bossName
                info.notCheckable = true
                info.func = function()
                    CloseDropDownMenus()
                    auction.reserveBoss = bossName
                    auction.reserveView = "boss"
                    auction:RefreshReserve()
                end
                UIDropDownMenu_AddButton(info, 2)
            end
        end
    end)
    H.LockDropdownHeight(bossDropdown)
    self:SkinDropdown(bossDropdown)
    self.reserveBossDropdown = bossDropdown

    -- Вид «Босс / Все резервы» — сегментные вкладки с живыми счётчиками.
    self.reserveViewTabs = {}
    local tabDefs = { { key = "boss", label = "Босс", width = 84 }, { key = "all", label = "Все резервы", width = 112 } }
    local tabX = 252
    for _, def in ipairs(tabDefs) do
        local btn = CreateFrame("Button", nil, panel)
        btn:SetSize(def.width, 24)
        btn:SetPoint("TOPLEFT", panel, "TOPLEFT", tabX, TABS_Y + 1)
        btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        btn.label:SetPoint("CENTER")
        btn.label:SetText(def.label)
        self:SkinButton(btn)
        btn.hover = false
        btn:SetScript("OnClick", function()
            if auction.reserveView ~= def.key then
                auction.reserveView = def.key
                auction:RefreshReserve()
            end
        end)
        btn:HookScript("OnEnter", function(b) b.hover = true; auction:UpdateReserveViewTabs() end)
        btn:HookScript("OnLeave", function(b) b.hover = false; auction:UpdateReserveViewTabs() end)
        self.reserveViewTabs[def.key] = btn
        tabX = tabX + def.width + 4
    end

    local info = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    info:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -11)
    info:SetJustifyH("RIGHT")
    info:SetTextColor(0.7, 0.7, 0.7)
    self.reserveInfo = info

    -- ---- Ряд 2 ----
    -- Поле для ссылок: Shift+клик по предмету (из чата, окна лута и т.п.) вставляет ссылку,
    -- можно и просто набрать id предмета.
    local edit = CreateFrame("EditBox", "EPBossAuctionReserveLinkEdit", panel)
    edit:SetSize(230, 22)
    edit:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, FILTER_Y)
    edit:SetAutoFocus(false)
    edit:SetFontObject(GameFontHighlightSmall)
    edit:SetTextInsets(6, 6, 0, 0)
    edit:SetMaxLetters(500)
    self:SkinInput(edit)
    local hint = edit:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("LEFT", edit, "LEFT", 6, 0)
    hint:SetTextColor(0.5, 0.5, 0.5)
    hint:SetText("Shift+клик по предмету или id")
    local function UpdateHint()
        if edit:GetText() == "" and not edit:HasFocus() then hint:Show() else hint:Hide() end
    end
    edit:SetScript("OnTextChanged", UpdateHint)
    edit:HookScript("OnEditFocusGained", UpdateHint)
    edit:HookScript("OnEditFocusLost", UpdateHint)
    edit:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    self.reserveLinkEdit = edit

    local function DoAdd()
        local text = edit:GetText()
        if text == "" then return end
        if auction:AddReservesFromText(text, auction.reserveBoss) > 0 then
            edit:SetText("")
            edit:ClearFocus()
        end
    end
    edit:SetScript("OnEnterPressed", DoAdd)
    self.reserveAddBtn = H.MakeButton(self, panel, "Добавить", 78, 242, FILTER_Y - 1, DoAdd)

    -- Shift+клик по ссылке, пока курсор в нашем поле, вставляет её сюда.
    -- hooksecurefunc безопасен для защищённого кода. Побочный эффект: при Shift+клике по
    -- стаку в сумке WoW может параллельно начать разделение стака — берите ссылки из чата.
    if hooksecurefunc and ChatEdit_InsertLink and not self._reserveLinkHooked then
        self._reserveLinkHooked = true
        hooksecurefunc("ChatEdit_InsertLink", function(link)
            local e = auction.reserveLinkEdit
            if link and e and e:IsVisible() and e:HasFocus() then e:Insert(link) end
        end)
    end

    self.reserveSyncBtn = H.MakeButton(self, panel, "Синхронизировать", 118, 326, FILTER_Y - 1, function()
        auction:StartReserveSync(false)
    end)
    self.reserveClearBtn = H.MakeButton(self, panel, "Снять все", 80, 450, FILTER_Y - 1, function()
        auction:ConfirmClearReserves()
    end)

    -- ---- Таблица ----
    local header = CreateFrame("Frame", nil, panel)
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, HEADER_Y)
    header:SetSize(CONTENT_WIDTH, 32)
    self.reserveHeader = header
    local function HeaderLabel(text, x, w, align)
        local l = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        l:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", x, 4)
        l:SetWidth(w)
        l:SetJustifyH(align or "LEFT")
        l:SetText(text)
        return l
    end
    self.reserveHeaderName = HeaderLabel("Предмет", NAME_X, NAME_W)
    self.reserveHeaderQty = HeaderLabel("Копий", QTY_X, 60, "CENTER")
    self.reserveHeaderNote = HeaderLabel("Покупатель (заметка)", NOTE_X, NOTE_W)

    local scroll = CreateFrame("ScrollFrame", "EPBossAuctionReserveScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 26)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(CONTENT_WIDTH, 1)
    scroll:SetScrollChild(content)
    self.reserveContent = content
    local scrollBar = _G["EPBossAuctionReserveScrollScrollBar"]
    if scrollBar then self:SkinScrollBar(scrollBar) end

    local empty = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    empty:SetPoint("CENTER", panel, "CENTER", 0, 10)
    empty:SetWidth(420)
    empty:SetJustifyH("CENTER")
    empty:SetTextColor(0.6, 0.6, 0.6)
    self.reserveEmpty = empty

    local legend = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    legend:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 8, 8)
    legend:SetTextColor(0.6, 0.6, 0.6)
    legend:SetText("Клик по предмету — резерв вкл/выкл. Зарезервированное закрыто для ставок у всего рейда; список в рейд рассылает ЛМ.")
    panel:HookScript("OnSizeChanged", function()
        if auction.RelayoutReserveTable then auction:RelayoutReserveTable() end
    end)
end

-- ======================
-- Строки
-- ======================

-- Строка по номеру: создаётся при первом обращении и переиспользуется.
function auction:GetReserveRow(index)
    local row = self.reserveRows[index]
    if row then return row end

    local content = self.reserveContent
    row = CreateFrame("Frame", nil, content)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(index - 1) * ROW_H)
    row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(index - 1) * ROW_H)

    row.baseAlpha = (index % 2 == 0) and 0.02 or 0
    auction:Shape(row)
    row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    row:SetBackdropColor(1, 1, 1, row.baseAlpha)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", row, "LEFT", NAME_X, 0)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
    row.name:SetWidth(NAME_W - 26)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    -- Кликабельная область названия: клик — вкл/выкл резерв, наведение — тултип предмета
    local nameBtn = CreateFrame("Button", nil, row)
    nameBtn:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    nameBtn:SetSize(NAME_X + NAME_W, ROW_H)
    row.nameBtn = nameBtn
    nameBtn:SetScript("OnClick", function()
        if not row.boss then return end
        local qty = auction:GetReserveQty(row.boss, row.itemID)
        auction:SetReserve(row.boss, row.itemID, qty > 0 and 0 or 1)
    end)
    nameBtn:SetScript("OnEnter", function()
        if not row.itemID then return end
        GameTooltip:SetOwner(nameBtn, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink("item:"..row.itemID)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Клик — зарезервировать / снять", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    nameBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    row.minus = SmallButton(row, "-", 16, QTY_X, function()
        local qty = auction:GetReserveQty(row.boss, row.itemID)
        if qty > 0 then auction:SetReserve(row.boss, row.itemID, qty - 1) end
    end)
    row.qty = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.qty:SetPoint("LEFT", row, "LEFT", QTY_X + 16, 0)
    row.qty:SetWidth(28)
    row.qty:SetJustifyH("CENTER")
    row.plus = SmallButton(row, "+", 16, QTY_X + 44, function()
        local qty = auction:GetReserveQty(row.boss, row.itemID)
        auction:SetReserve(row.boss, row.itemID, qty + 1)
    end)

    local edit = CreateFrame("EditBox", nil, row)
    edit:SetSize(NOTE_W, 16)
    edit:SetPoint("LEFT", row, "LEFT", NOTE_X, 0)
    edit:SetAutoFocus(false)
    edit:SetFontObject(GameFontHighlightSmall)
    edit:SetTextInsets(4, 4, 0, 0)
    edit:SetMaxLetters(auction.RESERVE_NOTE_LEN)
    auction:SkinInput(edit)
    local function Commit()
        if not row.boss then return end
        local e = auction:GetReserveEntry(row.boss, row.itemID)
        if not e or e.qty <= 0 then return end
        if auction.CleanReserveNote(edit:GetText()) ~= (e.note or "") then
            auction:SetReserve(row.boss, row.itemID, e.qty, edit:GetText())
        end
    end
    edit:SetScript("OnEnterPressed", function(box) Commit() box:ClearFocus() end)
    edit:SetScript("OnEscapePressed", function(box)
        local e = row.boss and auction:GetReserveEntry(row.boss, row.itemID)
        box:SetText(e and e.note or "")
        box:ClearFocus()
    end)
    edit:HookScript("OnEditFocusLost", Commit)
    row.note = edit

    row.del = SmallButton(row, "x", 18, DEL_X, function()
        auction:SetReserve(row.boss, row.itemID, 0)
    end)

    self.reserveRows[index] = row
    return row
end

-- Заполняет строку по (босс, предмет). Возвращает true, если данные предмета ещё не подгрузились.
function auction:FillReserveRow(row, boss, itemID, showBoss)
    row.boss, row.itemID = boss, itemID
    local qty = self:GetReserveQty(boss, itemID)
    local entry = self:GetReserveEntry(boss, itemID)

    local name, icon = self:GetCachedItemInfo(itemID)
    local pending = not name
    name = name or "Загрузка..."
    if showBoss then
        name = "|cff888888"..self.Utf8Prefix(boss, 12).."|r "..name
    end
    row.name:SetText(name)
    if icon then
        row.icon:SetTexture(icon)
        row.icon:Show()
    else
        row.icon:Hide()
    end

    local c = auction.theme.colors
    if qty > 0 then
        row.name:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
        row:SetBackdropColor(c.accent[1], c.accent[2], c.accent[3], 0.14)
        local copies = self:GetItemCopies(itemID)
        row.qty:SetText(copies > 1 and (qty.."/"..copies) or tostring(qty))   -- «1/2»: в резерве 1 из 2 копий
        row.qty:SetTextColor(1, 1, 1)
        row.minus:Enable()
        row.del:Enable()
        row.note:Show()
        if not row.note:HasFocus() then row.note:SetText(entry and entry.note or "") end
    else
        row.name:SetTextColor(0.75, 0.75, 0.75)
        row:SetBackdropColor(1, 1, 1, row.baseAlpha)
        row.qty:SetText("-")
        row.qty:SetTextColor(0.4, 0.4, 0.4)
        row.minus:Disable()
        row.del:Disable()
        row.note:Hide()
    end
    row:Show()
    return pending
end

-- ======================
-- Обновление
-- ======================

function auction:UpdateReserveViewTabs()
    local tabs = self.reserveViewTabs
    if not tabs then return end
    local c = self.theme.colors
    local positions = self:CountActiveReserves()
    local bossPositions = 0
    local items = self.reserveBoss and self.reserves[self.reserveBoss]
    if items then
        for _, e in pairs(items) do if e.qty > 0 then bossPositions = bossPositions + 1 end end
    end
    if tabs.boss and tabs.boss.label then tabs.boss.label:SetText("Босс ("..bossPositions..")") end
    if tabs.all and tabs.all.label then tabs.all.label:SetText("Все резервы ("..positions..")") end
    for key, btn in pairs(tabs) do
        if key == self.reserveView then
            btn:SetBackdropColor(c.panel[1], c.panel[2], c.panel[3], 1)
            btn:SetBackdropBorderColor(c.accent[1], c.accent[2], c.accent[3], 1)
            btn.label:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
        elseif btn.hover then
            btn:SetBackdropColor(c.buttonHover[1], c.buttonHover[2], c.buttonHover[3], c.buttonHover[4])
            btn:SetBackdropBorderColor(c.accent[1], c.accent[2], c.accent[3], 0.8)
            btn.label:SetTextColor(1, 1, 1)
        else
            btn:SetBackdropColor(c.button[1], c.button[2], c.button[3], c.button[4])
            btn:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
            btn.label:SetTextColor(0.80, 0.80, 0.80)
        end
    end
end

function auction:ShowReserveGroupHeader(row, entry, width)
    local c = self.theme.colors
    row.isHeader = true
    row.boss = entry.boss
    row.itemID = nil
    for _, part in ipairs({ row.nameBtn, row.minus, row.qty, row.plus, row.note, row.del, row.icon }) do
        if part then part:Hide() end
    end
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row, "LEFT", 10, 0)
    row.name:SetWidth(math.max(100, width - 20))
    row.name:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    row.name:SetText(self.uiHelpers.Truncate(entry.boss or "?", 60).."   •   резервов: "..tostring(entry.count or 0))
    row:SetBackdropColor(c.accent[1], c.accent[2], c.accent[3], 0.10)
end

function auction:LayoutReserveHeader(width)
    local lay = ReserveLayoutForWidth(width)
    if self.reserveHeader then self.reserveHeader:SetWidth(width) end
    if self.reserveHeaderName then
        self.reserveHeaderName:ClearAllPoints()
        self.reserveHeaderName:SetPoint("BOTTOMLEFT", self.reserveHeader, "BOTTOMLEFT", lay.nameX, 4)
        self.reserveHeaderName:SetWidth(lay.nameW)
    end
    if self.reserveHeaderQty then
        self.reserveHeaderQty:ClearAllPoints()
        self.reserveHeaderQty:SetPoint("BOTTOMLEFT", self.reserveHeader, "BOTTOMLEFT", lay.qtyX, 4)
        self.reserveHeaderQty:SetWidth(60)
    end
    if self.reserveHeaderNote then
        self.reserveHeaderNote:ClearAllPoints()
        self.reserveHeaderNote:SetPoint("BOTTOMLEFT", self.reserveHeader, "BOTTOMLEFT", lay.noteX, 4)
        self.reserveHeaderNote:SetWidth(lay.noteW)
    end
end

function auction:LayoutReserveRow(row, width)
    if not row then return end
    local lay = ReserveLayoutForWidth(width)
    row:SetWidth(width)
    if row.isHeader then
        if row.name then
            row.name:ClearAllPoints()
            row.name:SetPoint("LEFT", row, "LEFT", 10, 0)
            row.name:SetWidth(math.max(100, width - 20))
        end
        return
    end
    if row.icon then
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", row, "LEFT", lay.nameX, 0)
    end
    if row.name then
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.name:SetWidth(math.max(60, lay.nameW - 26))
    end
    if row.nameBtn then
        row.nameBtn:ClearAllPoints()
        row.nameBtn:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        row.nameBtn:SetSize(lay.nameX + lay.nameW, ROW_H)
    end
    if row.minus then row.minus:ClearAllPoints(); row.minus:SetPoint("LEFT", row, "LEFT", lay.qtyX, 0) end
    if row.qty then row.qty:ClearAllPoints(); row.qty:SetPoint("LEFT", row, "LEFT", lay.qtyX + 16, 0) end
    if row.plus then row.plus:ClearAllPoints(); row.plus:SetPoint("LEFT", row, "LEFT", lay.qtyX + 44, 0) end
    if row.note then
        row.note:ClearAllPoints()
        row.note:SetPoint("LEFT", row, "LEFT", lay.noteX, 0)
        row.note:SetSize(lay.noteW, 16)
    end
    if row.del then row.del:ClearAllPoints(); row.del:SetPoint("LEFT", row, "LEFT", lay.delX, 0) end
end

-- Лёгкая перекладка уже созданных строк во время drag: только координаты и
-- ширина, без пересборки данных/текстов. Полный RefreshReserve не нужен.
function auction:RelayoutReserveTable()
    local panel = self.reservePanel
    if not panel or not panel:IsShown() then return end
    local width = math.max(CONTENT_WIDTH, (panel:GetWidth() or 618) - 28)
    self.reserveTableWidth = width
    self.reserveContent:SetWidth(width)
    LayoutReserveCards(self, width)
    self:LayoutReserveHeader(width)
    for _, row in ipairs(self.reserveRows or {}) do
        self:LayoutReserveRow(row, width)
        if row.isHeader then row:SetHeight(24) end
    end
end

-- Перерисовывает вкладку (ничего не делает, если она не открыта).
function auction:RefreshReserve()
    local panel = self.reservePanel
    if not panel or not panel:IsShown() then return end

    self:UpdateReserveViewTabs()
    UIDropDownMenu_SetText(self.reserveBossDropdown, self.reserveBoss or "Выберите босса ...")

    -- Список (босс, предмет) по текущему виду
    local list = {}
    if self.reserveView == "boss" then
        if self.reserveBoss and self.bosses[self.reserveBoss] then
            local seen = {}
            for _, itemID in ipairs(self.bosses[self.reserveBoss]) do
                if not seen[itemID] then
                    seen[itemID] = true
                    list[#list + 1] = { boss = self.reserveBoss, itemID = itemID }
                end
            end
        end
    else
        for _, instanceName in ipairs(self.instanceOrder or {}) do
            for _, boss in ipairs(self.instances[instanceName] or {}) do
                local items = self.reserves[boss]
                if items and self.bosses[boss] then
                    local seen = {}
                    local group = {}
                    for _, itemID in ipairs(self.bosses[boss]) do
                        local e = items[itemID]
                        if e and e.qty > 0 and not seen[itemID] then
                            seen[itemID] = true
                            group[#group + 1] = { boss = boss, itemID = itemID }
                        end
                    end
                    if #group > 0 then
                        list[#list + 1] = { header = true, boss = boss, count = #group }
                        for _, entry in ipairs(group) do list[#list + 1] = entry end
                    end
                end
            end
        end
    end

    local tableW = math.max(CONTENT_WIDTH, (panel:GetWidth() or 618) - 28)
    self.reserveTableWidth = tableW
    self.reserveContent:SetWidth(tableW)
    LayoutReserveCards(self, tableW)
    self:LayoutReserveHeader(tableW)
    local needDelayed = false
    local y = 0
    for i, entry in ipairs(list) do
        local row = self:GetReserveRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.reserveContent, "TOPLEFT", 0, -y)
        if entry.header then
            row:SetSize(tableW, GROUP_ROW_H)
            self:ShowReserveGroupHeader(row, entry, tableW)
            row:Show()
            y = y + GROUP_ROW_H
        else
            row.isHeader = nil
            if row.nameBtn then row.nameBtn:Show() end
            if row.minus then row.minus:Show() end
            if row.qty then row.qty:Show() end
            if row.plus then row.plus:Show() end
            if row.del then row.del:Show() end
            self:LayoutReserveRow(row, tableW)
            row:SetSize(tableW, ROW_H)
            if self:FillReserveRow(row, entry.boss, entry.itemID, false) then
                needDelayed = true
            end
            y = y + ROW_H
        end
    end
    for i = #list + 1, #self.reserveRows do
        self.reserveRows[i]:Hide()
        self.reserveRows[i].boss = nil
    end
    self.reserveContent:SetHeight(math.max(1, y))

    if #list == 0 then
        if self.reserveView == "all" then
            self.reserveEmpty:SetText("Резервов пока нет.\nВыберите босса и кликните по предмету или вставьте ссылки в поле выше.")
        elseif not self.reserveBoss then
            self.reserveEmpty:SetText("Выберите босса в списке слева сверху.")
        else
            self.reserveEmpty:SetText("Для этого босса ещё не добавлены предметы.")
        end
        self.reserveEmpty:Show()
    else
        self.reserveEmpty:Hide()
    end

    local positions, copies = self:CountActiveReserves()
    local notes, bossesWithReserve = 0, 0
    for _, items in pairs(self.reserves or {}) do
        local hasAny = false
        for _, e in pairs(items) do
            if e.qty and e.qty > 0 then
                hasAny = true
                local note = self.CleanReserveNote and self:CleanReserveNote(e.note or "") or (e.note or "")
                if note ~= "" then notes = notes + 1 end
            end
        end
        if hasAny then bossesWithReserve = bossesWithReserve + 1 end
    end
    if self.reserveStatPositions then
        self.reserveStatPositions:SetText(tostring(positions))
        self.reserveStatCopies:SetText(tostring(copies))
        self.reserveStatNotes:SetText(tostring(notes))
        self.reserveStatBosses:SetText(tostring(bossesWithReserve))
    end
    self:UpdateReserveViewTabs()
    self.reserveInfo:SetText("Активно: "..positions.."   •   копий: "..copies)
    if positions > 0 then self.reserveClearBtn:Enable() else self.reserveClearBtn:Disable() end

    -- Предметы, которых клиент ещё не знает, подгружаются не сразу — перерисуем чуть позже.
    if needDelayed and not self.reserveInfoTimer then
        self.reserveInfoTimer = self:ScheduleTimer(function()
            self.reserveInfoTimer = nil
            self:RefreshReserve()
        end, 0.5)
    end
end

-- Подтверждение «Снять все».
function auction:ConfirmClearReserves()
    local positions = self:CountActiveReserves()
    StaticPopupDialogs["EPBA_CLEAR_RESERVES"] = {
        text = "Снять все резервы ("..positions.." поз.)?\nПредметы снова откроются для ставок.",
        button1 = "Снять", button2 = "Отмена",
        OnAccept = function() auction:ClearAllReserves() end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
    StaticPopup_Show("EPBA_CLEAR_RESERVES")
end
