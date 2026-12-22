local auction = EPBossAuction

-- ============================================================
-- attendance_ui.lua — вкладка Attendance: интерфейс
-- ============================================================
-- Панель занимает область левой панели и таблицы ставок. Сверху:
--   заголовок + 4 сводные карточки + «Записать килл»;
--   сегментные вкладки «Игроки / Боссы / Дни / История» и период;
--   фильтр «Босс», тумблер «По мейнам», «Синхр.», «Отчёт», «Очистить».
-- «Игроки» — рейтинг: имя, полоса/процент посещаемости, «был / всего», последний килл.
-- «Боссы» и «Дни» — строки-карточки с главным числом справа и пояснением снизу.
-- «История» — прежняя матрица по датам: ПКМ по дате удаляет запись.
-- Данные и подсчёт — attendance.lua, сеть — attendance_sync.lua.
-- ============================================================

local TITLE_Y = -7
local STATS_Y = -40
local TABS_Y = -92
local FILTER_Y = -122
local HEADER_Y = -154
local HEADER_HEIGHT = 30
local CONTENT_WIDTH = 590
local PLAYER_ROW_HEIGHT = 26
local PLAYER_ROW_GAP = 2
local CARD_ROW_HEIGHT = 42
local CARD_ROW_GAP = 4
local HISTORY_ROW_HEIGHT = 22
local CONTENT_RIGHT = 28

-- Геометрия матрицы «История».
local NAME_X, NAME_W = 6, 118
local PCT_X, PCT_W = 128, 44
local COL_X, COL_W = 176, 36

local VIEW_ORDER = { "players", "bosses", "days", "history" }
local VIEW_LABELS = { players = "Игроки", bosses = "Боссы", days = "Дни", history = "История" }

-- Цвета ячеек и процента.
local COLOR_PRESENT = { 0.30, 0.90, 0.30 }
local COLOR_RESTED  = { 0.90, 0.75, 0.20 }
local COLOR_ABSENT  = { 0.40, 0.40, 0.40 }
local COLOR_BEFORE  = { 0.25, 0.25, 0.25 }

local function PercentColor(pct)
    if pct >= 80 then return 0.55, 0.95, 0.60 end
    if pct >= 50 then return 0.95, 0.82, 0.35 end
    return 0.95, 0.48, 0.42
end

local H = auction.uiHelpers
local MakeButton, MakeDropdown, LockDropdownHeight = H.MakeButton, H.MakeDropdown, H.LockDropdownHeight
local SetCheckboxChecked, Truncate = H.SetCheckboxChecked, H.Truncate

local function HideRowsFrom(rows, from)
    if not rows then return end
    for i = from, #rows do
        if rows[i] then rows[i]:Hide() end
    end
end

local function StyleBox(frame, bg, border)
    auction:Shape(frame)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    local b = border or bg
    frame:SetBackdropBorderColor(b[1], b[2], b[3], b[4] or 1)
end

local function AttendanceContentWidth(self)
    local panel = self.attendancePanel
    return math.max(CONTENT_WIDTH, (panel and panel:GetWidth() or 618) - CONTENT_RIGHT)
end

-- ======================
-- Панель Attendance
-- ======================

function auction:CreateAttendancePanel(frame)
    local panel = CreateFrame("Frame", "EPBossAuctionAttendancePanel", frame)
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -45)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 16)
    StyleBox(panel, auction.theme.colors.surface, auction.theme.colors.surfaceBorder)
    self:SkinPanel(panel)
    panel:Hide()
    self.attendancePanel = panel

    self:CreateAttendanceToolbar(panel)
    self:CreateAttendanceTable(panel)

    local empty = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    empty:SetPoint("CENTER", panel, "CENTER", 0, 0)
    empty:SetWidth(440)
    empty:SetJustifyH("CENTER")
    empty:SetTextColor(0.65, 0.65, 0.65)
    self.attendanceEmpty = empty

    local legend = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    legend:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 14, 8)
    legend:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -14, 8)
    legend:SetJustifyH("LEFT")
    legend:SetWordWrap(false)
    self.attendanceLegend = legend

    -- HookScript сохраняет уже установленный Shape.OnSizeChanged (пересчёт
    -- скруглённой панели при изменении размера).
    panel:HookScript("OnSizeChanged", function()
        auction:LayoutAttendanceStats()
        if auction.RelayoutAttendanceTable then auction:RelayoutAttendanceTable() end
    end)
    self:LayoutAttendanceStats()
end

function auction:LayoutAttendanceStats()
    local panel = self.attendancePanel
    local cards = self.attendanceStatCards
    if not panel or not cards then return end
    local width = panel:GetWidth() or 618
    local gap = 8
    local cardW = math.max(90, math.floor((width - 28 - gap * 3) / 4))
    for i, card in ipairs(cards) do
        card:SetSize(cardW, 46)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", panel, "TOPLEFT", 14 + (i - 1) * (cardW + gap), STATS_Y)
        if card.label then card.label:SetWidth(math.max(20, cardW - 12)) end
        if card.value then card.value:SetWidth(math.max(20, cardW - 12)) end
    end
end

function auction:UpdateAttendanceViewTabs()
    local tabs = self.attendanceViewTabs
    if not tabs then return end
    local c = self.theme.colors
    for key, btn in pairs(tabs) do
        if key == self.attendanceView then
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

function auction:CreateAttendanceToolbar(panel)
    local c = self.theme.colors

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, TITLE_Y)
    title:SetText("Посещаемость")
    title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    local subtitle = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    subtitle:SetText("Кто был на киллах и когда")

    self.attendanceStatCards = {}
    local function AddStatCard(label)
        local card = CreateFrame("Frame", nil, panel)
        StyleBox(card, c.button, c.border)
        local lab = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        lab:SetPoint("TOP", card, "TOP", 0, -5)
        lab:SetWidth(100)
        lab:SetJustifyH("CENTER")
        lab:SetText(label)
        local value = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        value:SetPoint("TOP", card, "TOP", 0, -20)
        value:SetWidth(100)
        value:SetJustifyH("CENTER")
        value:SetText("—")
        value:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
        card.label, card.value = lab, value
        self.attendanceStatCards[#self.attendanceStatCards + 1] = card
        return value
    end
    self.attendanceStatKills = AddStatCard("Киллов")
    self.attendanceStatPlayers = AddStatCard("Игроков")
    self.attendanceStatAvg = AddStatCard("Ср. состав")
    self.attendanceStatPct = AddStatCard("Посещаемость")

    -- Сегментные вкладки представлений.
    self.attendanceViewTabs = {}
    for i, key in ipairs(VIEW_ORDER) do
        local btn = CreateFrame("Button", nil, panel)
        btn:SetSize(78, 24)
        btn:SetPoint("TOPLEFT", panel, "TOPLEFT", 14 + (i - 1) * 82, TABS_Y)
        btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        btn.label:SetPoint("CENTER")
        btn.label:SetText(VIEW_LABELS[key])
        self:SkinButton(btn)
        btn.hover = false
        btn:SetScript("OnClick", function()
            auction.attendanceView = key
            auction:RefreshAttendance()
        end)
        btn:HookScript("OnEnter", function(b) b.hover = true; auction:UpdateAttendanceViewTabs() end)
        btn:HookScript("OnLeave", function(b) b.hover = false; auction:UpdateAttendanceViewTabs() end)
        self.attendanceViewTabs[key] = btn
    end

    -- Период: 7 / 30 дней / всё время или рейдовая неделя (четверг—среда).
    local periodDropdown = MakeDropdown(panel, "EPBossAuctionAttendancePeriodDropdown", 100, 0, TABS_Y, "Период")
    UIDropDownMenu_Initialize(periodDropdown, function()
        LockDropdownHeight(periodDropdown)
        for i, p in ipairs(auction.ATTENDANCE_PERIODS) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = p.label
            info.checked = (auction.attendanceWeek == nil and auction.attendancePeriodIndex == i)
            info.func = function()
                auction.attendanceWeek = nil
                auction.attendancePeriodIndex = i
                auction:RefreshAttendance()
            end
            UIDropDownMenu_AddButton(info)
        end
        local now = time()
        local currentWeek = auction:AttendanceWeek(now)
        for _, w in ipairs(auction:BuildAttendanceWeekList(auction.attendance or {}, now, 12)) do
            local info = UIDropDownMenu_CreateInfo()
            local range = date("%d.%m", w.from).."-"..date("%d.%m", w.to - 86400)
            local prefix = ""
            if w.week == currentWeek then prefix = "Эта неделя "
            elseif w.week == currentWeek - 1 then prefix = "Прошлая " end
            info.text = prefix..range.." |cff888888("..w.count..")|r"
            info.checked = (auction.attendanceWeek == w.week)
            info.func = function()
                auction.attendanceWeek = w.week
                auction:RefreshAttendance()
            end
            UIDropDownMenu_AddButton(info)
        end
    end)
    LockDropdownHeight(periodDropdown)
    self:SkinDropdown(periodDropdown)
    periodDropdown:ClearAllPoints()
    periodDropdown:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, TABS_Y + 3)
    self.attendancePeriodDropdown = periodDropdown

    -- Фильтр по боссу: "Все боссы" или босс из записей (с числом киллов за период).
    local bossDropdown = MakeDropdown(panel, "EPBossAuctionAttendanceBossDropdown", 90, 12, FILTER_Y, "Все боссы")
    UIDropDownMenu_Initialize(bossDropdown, function()
        LockDropdownHeight(bossDropdown)
        local period = auction:GetAttendancePeriod()
        local allInfo = UIDropDownMenu_CreateInfo()
        allInfo.text = "Все боссы"
        allInfo.checked = (auction.attendanceBossFilter == nil)
        allInfo.func = function()
            auction.attendanceBossFilter = nil
            auction:RefreshAttendance()
        end
        UIDropDownMenu_AddButton(allInfo)
        for _, item in ipairs(auction:BuildAttendanceBossList(auction.attendance or {}, time(), period.range)) do
            local boss = item.boss
            local info = UIDropDownMenu_CreateInfo()
            info.text = boss.." |cff888888("..item.count..")|r"
            info.checked = (auction.attendanceBossFilter == boss)
            info.func = function()
                auction.attendanceBossFilter = boss
                auction:RefreshAttendance()
            end
            UIDropDownMenu_AddButton(info)
        end
    end)
    LockDropdownHeight(bossDropdown)
    self:SkinDropdown(bossDropdown)
    self.attendanceBossDropdown = bossDropdown

    -- "Записать килл": двухуровневое меню Подземелье -> Босс.
    local recordDropdown = MakeDropdown(panel, "EPBossAuctionAttendanceRecordDropdown", 125, 0, TITLE_Y, "Записать килл")
    UIDropDownMenu_Initialize(recordDropdown, function(_, level)
        LockDropdownHeight(recordDropdown)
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
                    UIDropDownMenu_SetText(recordDropdown, "Записать килл")
                    auction:ConfirmManualAttendance(bossName)
                end
                UIDropDownMenu_AddButton(info, 2)
            end
        end
    end)
    LockDropdownHeight(recordDropdown)
    self:SkinDropdown(recordDropdown)
    recordDropdown:ClearAllPoints()
    recordDropdown:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, TITLE_Y + 3)
    self.attendanceRecordDropdown = recordDropdown

    self.attendanceSyncBtn = MakeButton(self, panel, "Синхр.", 74, 264, FILTER_Y, function()
        auction:StartAttendanceSync(false)
    end)
    self.attendanceReportBtn = MakeButton(self, panel, "Отчёт", 62, 342, FILTER_Y, function()
        auction:ShowAttendanceReportWindow()
    end)
    self.attendanceClearBtn = MakeButton(self, panel, "Очистить", 82, 0, FILTER_Y, function()
        auction:ConfirmClearAttendance()
    end)
    self.attendanceClearBtn:ClearAllPoints()
    self.attendanceClearBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, FILTER_Y)

    -- Учёт по мейнам (сохраняется в настройках: auction.db.attendance.byMain).
    local check = CreateFrame("CheckButton", "EPBossAuctionAttendanceByMainCheck", panel, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", panel, "TOPLEFT", 158, FILTER_Y + 1)
    check.text = _G["EPBossAuctionAttendanceByMainCheckText"]
    check.text:SetText(" По мейнам")
    self:SkinCheckbox(check)
    check:HookScript("OnClick", function(button)
        local state = button:GetChecked() and true or false
        SetCheckboxChecked(button, state)
        auction.db.attendance = auction.db.attendance or {}
        auction.db.attendance.byMain = state
        auction:SaveSettings()
        auction.attendanceRevision = (auction.attendanceRevision or 0) + 1
        auction:RefreshAttendance()
    end)
    SetCheckboxChecked(check, self:IsAttendanceByMain())
    self.attendanceByMainCheck = check

    self:UpdateAttendanceViewTabs()
end

-- ======================
-- Шапки и прокручиваемое содержимое
-- ======================

function auction:CreateAttendanceTable(panel)
    -- Шапка рейтинга игроков: позиции подписей задаёт RefreshAttendancePlayers.
    local playerHeader = CreateFrame("Frame", nil, panel)
    playerHeader:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, HEADER_Y)
    playerHeader:SetSize(CONTENT_WIDTH, HEADER_HEIGHT)
    playerHeader:Hide()
    self.attendancePlayerHeader = playerHeader
    playerHeader.labels = {}
    for i = 1, 4 do
        local label = playerHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetTextColor(0.75, 0.75, 0.75)
        playerHeader.labels[i] = label
    end

    -- Шапка матрицы «История»: подписи «Игрок/%» и кнопки-даты.
    local header = CreateFrame("Frame", nil, panel)
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, HEADER_Y)
    header:SetSize(COL_X + self.ATTENDANCE_COLUMNS * COL_W, HEADER_HEIGHT)
    header:Hide()
    self.attendanceHistoryHeader = header

    local nameLabel = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameLabel:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", NAME_X, 5)
    nameLabel:SetText("Игрок")
    nameLabel:SetTextColor(0.75, 0.75, 0.75)
    local pctLabel = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pctLabel:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", PCT_X, 5)
    pctLabel:SetWidth(PCT_W)
    pctLabel:SetJustifyH("CENTER")
    pctLabel:SetText("Был")
    pctLabel:SetTextColor(0.75, 0.75, 0.75)

    self.attendanceHistoryButtons = {}
    for i = 1, self.ATTENDANCE_COLUMNS do
        local hb = CreateFrame("Button", nil, header)
        hb:SetSize(COL_W, HEADER_HEIGHT)
        hb:SetPoint("TOPLEFT", header, "TOPLEFT", COL_X + (i - 1) * COL_W, 0)
        hb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        hb.text = hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hb.text:SetPoint("CENTER", hb, "CENTER", 0, 0)
        hb.text:SetWidth(COL_W)
        hb.text:SetJustifyH("CENTER")
        hb:SetScript("OnClick", function(_, button)
            if button == "RightButton" and hb.record then
                auction:ConfirmDeleteAttendanceRecord(hb.record)
            end
        end)
        hb:SetScript("OnEnter", function() auction:ShowAttendanceRecordTooltip(hb, hb.record) end)
        hb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        self.attendanceHistoryButtons[i] = hb
    end

    local scroll = CreateFrame("ScrollFrame", "EPBossAuctionAttendanceScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, HEADER_Y - HEADER_HEIGHT - 2)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 24)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(CONTENT_WIDTH, 1)
    scroll:SetScrollChild(content)
    self.attendanceContent = content
    self.attendanceRows = {}
    self.attendancePlayerRows = {}
    self.attendanceCardRows = {}

    local scrollBar = _G["EPBossAuctionAttendanceScrollScrollBar"]
    if scrollBar then self:SkinScrollBar(scrollBar) end
end

-- ======================
-- Строки
-- ======================

-- Строка рейтинга игроков (вид «Игроки»).
function auction:GetAttendancePlayerRow(index)
    local row = self.attendancePlayerRows[index]
    if row then return row end
    local content = self.attendanceContent
    row = CreateFrame("Frame", nil, content)
    StyleBox(row, {1, 1, 1, 0})
    row:SetBackdropBorderColor(0, 0, 0, 0)
    row:EnableMouse(true)
    row.baseAlpha = ((index % 2) == 0) and 0.02 or 0

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.pct = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.pct:SetJustifyH("LEFT")
    row.pct:SetWidth(52)
    row.was = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.was:SetJustifyH("CENTER")
    row.last = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.last:SetJustifyH("RIGHT")

    row.barBg = CreateFrame("Frame", nil, row)
    StyleBox(row.barBg, self.theme.colors.inputBg, self.theme.colors.border)
    row.barBg:SetBackdropBorderColor(self.theme.colors.border[1], self.theme.colors.border[2], self.theme.colors.border[3], 0.55)
    row.barFill = CreateFrame("Frame", nil, row.barBg)
    StyleBox(row.barFill, {0.55, 0.95, 0.60, 1})
    row.barFill:SetBackdropBorderColor(0, 0, 0, 0)
    row.barFill:SetPoint("LEFT", row.barBg, "LEFT", 1, 0)
    row.barFill:SetHeight(6)

    row:SetScript("OnEnter", function()
        row:SetBackdropColor(1, 1, 1, 0.07)
        auction:ShowAttendancePlayerTooltip(row, row.entry)
    end)
    row:SetScript("OnLeave", function()
        row:SetBackdropColor(1, 1, 1, row.baseAlpha)
        GameTooltip:Hide()
    end)

    self.attendancePlayerRows[index] = row
    return row
end

-- Строка-карточка (виды «Боссы» и «Дни»).
function auction:GetAttendanceCardRow(index)
    local row = self.attendanceCardRows[index]
    if row then return row end
    local content = self.attendanceContent
    row = CreateFrame("Frame", nil, content)
    StyleBox(row, {1, 1, 1, 0})
    row:SetBackdropBorderColor(0, 0, 0, 0)
    row:SetHeight(CARD_ROW_HEIGHT)
    row:EnableMouse(true)
    row.baseAlpha = ((index % 2) == 0) and 0.02 or 0

    row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -5)
    row.title:SetJustifyH("LEFT")
    row.title:SetWordWrap(false)
    row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.detail:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 12, 6)
    row.detail:SetJustifyH("LEFT")
    row.detail:SetWordWrap(false)
    row.detail:SetTextColor(0.68, 0.68, 0.68)
    row.value = row:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    row.value:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -4)
    row.value:SetJustifyH("RIGHT")
    row.value:SetTextColor(auction.theme.colors.accent[1], auction.theme.colors.accent[2], auction.theme.colors.accent[3])
    row.valueLabel = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.valueLabel:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -22)
    row.valueLabel:SetJustifyH("RIGHT")

    row:SetScript("OnEnter", function()
        row:SetBackdropColor(1, 1, 1, 0.07)
        if row.tooltipLines then
            GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
            GameTooltip:SetText(row.tooltipLines[1])
            for i = 2, #row.tooltipLines do
                GameTooltip:AddLine(row.tooltipLines[i], 0.8, 0.8, 0.8, true)
            end
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function()
        row:SetBackdropColor(1, 1, 1, row.baseAlpha)
        GameTooltip:Hide()
    end)
    row:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" and row.bossName then
            auction.attendanceBossFilter = row.bossName
            auction.attendanceView = "players"
            auction:RefreshAttendance()
        end
    end)

    self.attendanceCardRows[index] = row
    return row
end

-- Строка матрицы «История» (прежний вид «Игроки»): имя, процент, ячейки-даты.
function auction:GetAttendanceRow(index)
    local row = self.attendanceRows[index]
    if row then return row end
    local content = self.attendanceContent
    row = CreateFrame("Frame", nil, content)
    row:SetHeight(HISTORY_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(index - 1) * HISTORY_ROW_HEIGHT)
    row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(index - 1) * HISTORY_ROW_HEIGHT)
    row:EnableMouse(true)
    row.baseAlpha = (index % 2 == 0) and 0.02 or 0
    auction:Shape(row)
    row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    row:SetBackdropColor(1, 1, 1, row.baseAlpha)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("LEFT", row, "LEFT", NAME_X, 0)
    row.name:SetWidth(NAME_W)
    row.name:SetJustifyH("LEFT")
    row.pct = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.pct:SetPoint("LEFT", row, "LEFT", PCT_X, 0)
    row.pct:SetWidth(PCT_W)
    row.pct:SetJustifyH("CENTER")
    row.cells = {}
    for i = 1, self.ATTENDANCE_COLUMNS do
        local cell = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        cell:SetPoint("LEFT", row, "LEFT", COL_X + (i - 1) * COL_W, 0)
        cell:SetWidth(COL_W)
        cell:SetJustifyH("CENTER")
        row.cells[i] = cell
    end
    row:SetScript("OnEnter", function()
        row:SetBackdropColor(1, 1, 1, 0.07)
        auction:ShowAttendancePlayerTooltip(row, row.entry)
    end)
    row:SetScript("OnLeave", function()
        row:SetBackdropColor(1, 1, 1, row.baseAlpha)
        GameTooltip:Hide()
    end)
    self.attendanceRows[index] = row
    return row
end

-- ======================
-- Тултипы и подтверждения
-- ======================

function auction:ShowAttendanceRecordTooltip(owner, rec)
    if not rec then return end
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:SetText(date("%d.%m.%Y %H:%M", rec.t))
    GameTooltip:AddLine(rec.boss or "Босс не определён", 1, 1, 1)
    if rec.instance then GameTooltip:AddLine(rec.instance, 0.7, 0.7, 0.7) end
    local count, rested = 0, 0
    for _ in pairs(rec.players) do count = count + 1 end
    for _ in pairs(rec.rested or {}) do rested = rested + 1 end
    local line = "В рейде: "..count
    if rested > 0 then line = line.." (из них «хочу отдохнуть»: "..rested..")" end
    GameTooltip:AddLine(line, 0.6, 1, 0.6)
    if rec.manual then GameTooltip:AddLine("Записано вручную", 0.6, 0.8, 1) end
    GameTooltip:AddLine("ПКМ — удалить запись", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

function auction:ShowAttendancePlayerTooltip(owner, entry)
    if not entry then return end
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
    GameTooltip:SetText(entry.name)
    GameTooltip:AddLine("Был в рейде: "..entry.attended.." из "..entry.total.." ("..entry.pct.."%)", 1, 1, 1)
    if entry.firstT and entry.firstT > 0 then
        GameTooltip:AddLine("Считается с "..date("%d.%m.%Y", entry.firstT).." (первое появление)", 0.7, 0.7, 0.7)
    end
    if entry.rested > 0 then
        GameTooltip:AddLine("из них «хочу отдохнуть»: "..entry.rested, 0.9, 0.75, 0.2)
    end
    if self.attendanceBossFilter then
        GameTooltip:AddLine("Босс: "..self.attendanceBossFilter, 0.7, 0.7, 0.7)
    end
    if entry.charList then
        GameTooltip:AddLine("Персонажи: "..table.concat(entry.charList, ", "), 0.7, 0.8, 1, true)
    end
    GameTooltip:AddLine("История по киллам — вкладка «История»", 0.55, 0.55, 0.55)
    GameTooltip:Show()
end

function auction:ConfirmDeleteAttendanceRecord(rec)
    local title = (rec.boss or "босс не определён").." — "..date("%d.%m.%Y %H:%M", rec.t)
    StaticPopupDialogs["EPBA_DELETE_ATTENDANCE"] = {
        text = "Удалить запись посещаемости?\n"..title,
        button1 = "Удалить", button2 = "Отмена",
        OnAccept = function() auction:DeleteAttendanceRecord(rec) end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
    StaticPopup_Show("EPBA_DELETE_ATTENDANCE")
end

function auction:ConfirmManualAttendance(bossName)
    if not IsInRaid() then
        self:Say("Attendance: вы не в рейде — записывать нечего", true)
        return
    end
    StaticPopupDialogs["EPBA_RECORD_ATTENDANCE"] = {
        text = "Записать килл «"..bossName.."» вручную?\nВ рейде сейчас: "..auction:GetRaidCount().." чел.",
        button1 = "Записать", button2 = "Отмена",
        OnAccept = function() auction:RecordAttendanceManual(bossName) end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
    StaticPopup_Show("EPBA_RECORD_ATTENDANCE")
end

-- ======================
-- Обновление панели
-- ======================

function auction:UpdateAttendanceStats(report)
    if not self.attendanceStatKills then return end
    local total = report and report.total or 0
    local players = report and report.players or {}
    local attended, pctSum = 0, 0
    for _, entry in ipairs(players) do
        attended = attended + (entry.attended or 0)
        pctSum = pctSum + (entry.pct or 0)
    end
    self.attendanceStatKills:SetText(tostring(total))
    self.attendanceStatPlayers:SetText(tostring(#players))
    self.attendanceStatAvg:SetText(total > 0 and string.format("%.1f", attended / total) or "—")
    local avg = #players > 0 and math.floor(pctSum / #players + 0.5) or nil
    self.attendanceStatPct:SetText(avg and (avg.."%") or "—")
    if avg then
        self.attendanceStatPct:SetTextColor(PercentColor(avg))
    else
        self.attendanceStatPct:SetTextColor(0.6, 0.6, 0.6)
    end
end

function auction:RefreshAttendance()
    local panel = self.attendancePanel
    if not panel or not panel:IsShown() then return end

    local period = self:GetAttendancePeriod()
    local view = self.attendanceView
    if not VIEW_LABELS[view] then view = "players"; self.attendanceView = view end

    UIDropDownMenu_SetText(self.attendancePeriodDropdown, period.label)
    SetCheckboxChecked(self.attendanceByMainCheck, self:IsAttendanceByMain())
    self:UpdateAttendanceViewTabs()

    if #(self.attendance or {}) > 0 then
        self.attendanceClearBtn:Enable()
    else
        self.attendanceClearBtn:Disable()
    end

    if self.attendanceBossFilter then
        local found = false
        for _, rec in ipairs(self.attendance or {}) do
            if rec.boss == self.attendanceBossFilter then found = true break end
        end
        if not found then self.attendanceBossFilter = nil end
    end
    UIDropDownMenu_SetText(self.attendanceBossDropdown, self.attendanceBossFilter or "Все боссы")

    if view == "bosses" then
        self.attendanceBossDropdown:Hide()
    else
        self.attendanceBossDropdown:Show()
    end

    local resolver = self:IsAttendanceByMain() and self:GetAttendanceResolver() or nil
    local now = time()
    -- Верхние карточки считались без фильтра по боссу для сводки «Боссы».
    local statsFilter = (view == "bosses") and nil or self.attendanceBossFilter
    local summary = self:BuildAttendanceReport(self.attendance or {}, now, period.range, 0, statsFilter, resolver)
    self:UpdateAttendanceStats(summary)

    self.attendancePlayerHeader:SetShown(view == "players")
    self.attendanceHistoryHeader:SetShown(view == "history")

    local isEmpty
    if view == "players" then
        isEmpty = self:RefreshAttendancePlayers(period, now, resolver)
    elseif view == "history" then
        isEmpty = self:RefreshAttendanceHistory(period, now, resolver)
    elseif view == "bosses" then
        isEmpty = self:RefreshAttendanceBosses(period, now, resolver)
    else
        isEmpty = self:RefreshAttendanceDays(period, now, resolver)
    end

    if isEmpty and self.attendanceBossFilter and view ~= "bosses" then
        self.attendanceEmpty:SetText("За этот период нет киллов босса «"..self.attendanceBossFilter.."».\nВыберите другой период или «Все боссы».")
        self.attendanceEmpty:Show()
    elseif isEmpty then
        self.attendanceEmpty:SetText("За этот период записей нет.\nКилл записывается вручную: меню «Записать килл» в правом верхнем углу вкладки (нужно быть в рейде).")
        self.attendanceEmpty:Show()
    else
        self.attendanceEmpty:Hide()
    end
end

function auction:GetAttendanceVisibleColumns()
    local panel = self.attendancePanel
    local width = (panel and panel:GetWidth()) or 618
    local fit = math.floor((width - 22 - COL_X - 8) / COL_W)
    return math.max(10, math.min(self.ATTENDANCE_COLUMNS, fit))
end

local function AttendancePlayerLayout(width)
    local nameX = 10
    local nameW = math.floor(width * 0.30)
    local barX = nameX + nameW + 10
    local barW = math.max(80, math.floor(width * 0.22))
    local pctX = barX + barW + 8
    local pctW = 50
    local wasX = math.max(pctX + pctW + 12, width - 180)
    local wasW = 70
    local lastX = math.max(wasX + wasW + 12, width - 100)
    local lastW = math.max(70, width - lastX - 10)
    return {
        nameX = nameX, nameW = nameW, barX = barX, barW = barW,
        pctX = pctX, pctW = pctW, wasX = wasX, wasW = wasW,
        lastX = lastX, lastW = lastW,
    }
end

local function LayoutAttendancePlayerHeader(self, width)
    local lay = AttendancePlayerLayout(width)
    local header = self.attendancePlayerHeader
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", self.attendancePanel, "TOPLEFT", 6, HEADER_Y)
    header:SetSize(width, HEADER_HEIGHT)
    local specs = {
        { x = lay.nameX, w = lay.nameW, align = "LEFT", text = "Игрок" },
        { x = lay.barX, w = lay.pctX + lay.pctW - lay.barX, align = "LEFT", text = "Посещаемость" },
        { x = lay.wasX, w = lay.wasW, align = "CENTER", text = "Было" },
        { x = lay.lastX, w = lay.lastW, align = "RIGHT", text = "Последний" },
    }
    for i, spec in ipairs(specs) do
        local label = header.labels[i]
        label:ClearAllPoints()
        label:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", spec.x, 7)
        label:SetWidth(spec.w)
        label:SetJustifyH(spec.align)
        label:SetText(spec.text)
    end
    return lay
end

-- Вид «Игроки»: компактный рейтинг с полосой посещаемости.
function auction:RefreshAttendancePlayers(period, now, resolver)
    local width = AttendanceContentWidth(self)
    self.attendanceContent:SetWidth(width)
    local report = self:BuildAttendanceReport(self.attendance or {}, now, period.range, self.ATTENDANCE_COLUMNS, self.attendanceBossFilter, resolver)
    self.attendanceReport = report
    self.attendanceViewData = {
        view = "players", data = report,
        info = { periodLabel = period.label, bossFilter = self.attendanceBossFilter, byMain = resolver ~= nil, total = report.total },
    }
    self.attendanceLegend:SetText("Полная история по датам — вкладка «История». В легенде матрицы: + в рейде • О отдых • − не было.")

    local lay = LayoutAttendancePlayerHeader(self, width)

    local count = #report.players
    for i = 1, count do
        local entry = report.players[i]
        local row = self:GetAttendancePlayerRow(i)
        row.entry = entry
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.attendanceContent, "TOPLEFT", 0, -(i - 1) * (PLAYER_ROW_HEIGHT + PLAYER_ROW_GAP))
        row:SetSize(width, PLAYER_ROW_HEIGHT)
        row.baseAlpha = (i % 2 == 0) and 0.02 or 0
        row:SetBackdropColor(1, 1, 1, row.baseAlpha)

        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row, "LEFT", lay.nameX, 0)
        row.name:SetWidth(lay.nameW)
        local classColor = RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry.class]
        if classColor then row.name:SetTextColor(classColor.r, classColor.g, classColor.b)
        else row.name:SetTextColor(0.95, 0.93, 0.86) end
        row.name:SetText(entry.name)

        local pr, pg, pb = PercentColor(entry.pct)
        row.pct:ClearAllPoints()
        row.pct:SetPoint("LEFT", row, "LEFT", lay.pctX, 0)
        row.pct:SetWidth(lay.pctW)
        row.pct:SetTextColor(pr, pg, pb)
        row.pct:SetText(entry.pct.."%")

        row.barBg:ClearAllPoints()
        row.barBg:SetPoint("LEFT", row, "LEFT", lay.barX, 1)
        row.barBg:SetSize(lay.barW, 8)
        if entry.total > 0 then
            local fillW = math.max(1, math.floor((lay.barW - 2) * entry.pct / 100 + 0.5))
            row.barFill:SetWidth(fillW)
            row.barFill:SetBackdropColor(pr, pg, pb, 1)
            row.barFill:Show()
        else
            row.barFill:Hide()
        end

        row.was:ClearAllPoints()
        row.was:SetPoint("LEFT", row, "LEFT", lay.wasX, 0)
        row.was:SetWidth(lay.wasW)
        row.was:SetText(entry.attended.." / "..entry.total)
        if entry.total > 0 and entry.attended == entry.total then
            row.was:SetTextColor(0.55, 0.95, 0.60)
        else
            row.was:SetTextColor(0.80, 0.80, 0.80)
        end

        row.last:ClearAllPoints()
        row.last:SetPoint("LEFT", row, "LEFT", lay.lastX, 0)
        row.last:SetWidth(lay.lastW)
        row.last:SetText((entry.lastT and entry.lastT > 0) and date("%d.%m.%Y", entry.lastT) or "—")

        row:Show()
    end
    HideRowsFrom(self.attendancePlayerRows, count + 1)
    HideRowsFrom(self.attendanceRows, 1)
    HideRowsFrom(self.attendanceCardRows, 1)
    self.attendanceContent:SetHeight(math.max(1, count * (PLAYER_ROW_HEIGHT + PLAYER_ROW_GAP)))
    return count == 0
end

-- Вид «История»: прежняя матрица по датам, теперь отдельная вкладка.
function auction:RefreshAttendanceHistory(period, now, resolver)
    local columns = self:GetAttendanceVisibleColumns()
    self.attendanceVisibleColumns = columns
    local width = AttendanceContentWidth(self)
    self.attendanceContent:SetWidth(width)
    local report = self:BuildAttendanceReport(self.attendance or {}, now, period.range, columns, self.attendanceBossFilter, resolver)
    self.attendanceReport = report
    self.attendanceViewData = {
        view = "players", data = report,
        info = { periodLabel = period.label, bossFilter = self.attendanceBossFilter, byMain = resolver ~= nil, total = report.total },
    }
    self.attendanceLegend:SetText("|cff4de64d+|r в рейде    |cffe6bf33О|r отдых    |cff666666-|r не было    |cff888888ПКМ по дате — удалить запись|r")

    for i = 1, self.ATTENDANCE_COLUMNS do
        local hb = self.attendanceHistoryButtons[i]
        local rec = report.columns[i]
        hb.record = rec
        if rec then
            hb.text:SetText(date("%d.%m", rec.t).."\n"..(rec.boss and self.Utf8Prefix(rec.boss, 5) or "-"))
            hb:Show()
        else
            hb.text:SetText("")
            hb:Hide()
        end
    end

    local count = #report.players
    for i = 1, count do
        local entry = report.players[i]
        local row = self:GetAttendanceRow(i)
        row.entry = entry
        local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry.class]
        if color then row.name:SetTextColor(color.r, color.g, color.b) else row.name:SetTextColor(1, 1, 1) end
        row.name:SetText(entry.name)
        row.pct:SetTextColor(PercentColor(entry.pct))
        row.pct:SetText(entry.pct.."%")
        for c = 1, self.ATTENDANCE_COLUMNS do
            local cell = row.cells[c]
            local state = entry.cells[c]
            if c > #report.columns then
                cell:SetText("")
            elseif state == "P" then
                cell:SetTextColor(COLOR_PRESENT[1], COLOR_PRESENT[2], COLOR_PRESENT[3]); cell:SetText("+")
            elseif state == "R" then
                cell:SetTextColor(COLOR_RESTED[1], COLOR_RESTED[2], COLOR_RESTED[3]); cell:SetText("О")
            elseif state == "N" then
                cell:SetTextColor(COLOR_BEFORE[1], COLOR_BEFORE[2], COLOR_BEFORE[3]); cell:SetText("")
            else
                cell:SetTextColor(COLOR_ABSENT[1], COLOR_ABSENT[2], COLOR_ABSENT[3]); cell:SetText("-")
            end
        end
        row:Show()
    end
    HideRowsFrom(self.attendanceRows, count + 1)
    HideRowsFrom(self.attendancePlayerRows, 1)
    HideRowsFrom(self.attendanceCardRows, 1)
    self.attendanceContent:SetHeight(math.max(1, count * HISTORY_ROW_HEIGHT))
    return report.total == 0
end

-- Вид «Боссы»: строки-карточки с числом киллов справа.
function auction:RefreshAttendanceBosses(period, now, resolver)
    local width = AttendanceContentWidth(self)
    self.attendanceContent:SetWidth(width)
    local list = self:BuildBossSummary(self.attendance or {}, now, period.range, resolver)
    self.attendanceViewData = {
        view = "bosses", data = list,
        info = { periodLabel = period.label, byMain = resolver ~= nil },
    }
    self.attendanceLegend:SetText("Клик по боссу — показать его посещаемость по игрокам.")

    for i, item in ipairs(list) do
        local row = self:GetAttendanceCardRow(i)
        row.bossName = item.boss
        row.tooltipLines = {
            item.boss,
            string.format("Киллов: %d  •  Ср. состав: %.1f", item.kills, item.avgPlayers),
            string.format("Уникальных игроков: %d  •  Последний килл: %s", item.uniquePlayers, date("%d.%m.%Y", item.lastT)),
            "Клик — посещаемость по этому боссу",
        }
        row.title:SetWidth(math.max(120, width - 150))
        row.title:SetText(Truncate(item.boss, 44))
        row.detail:SetWidth(math.max(120, width - 150))
        row.detail:SetText(string.format("Ср. состав %.1f  •  уникальных игроков %d  •  последний %s",
            item.avgPlayers, item.uniquePlayers, date("%d.%m.%Y", item.lastT)))
        row.value:SetText(tostring(item.kills))
        row.valueLabel:SetText("киллов")
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.attendanceContent, "TOPLEFT", 0, -(i - 1) * (CARD_ROW_HEIGHT + CARD_ROW_GAP))
        row:SetSize(width, CARD_ROW_HEIGHT)
        row.baseAlpha = (i % 2 == 0) and 0.02 or 0
        row:SetBackdropColor(1, 1, 1, row.baseAlpha)
        row:Show()
    end
    HideRowsFrom(self.attendanceCardRows, #list + 1)
    HideRowsFrom(self.attendanceRows, 1)
    HideRowsFrom(self.attendancePlayerRows, 1)
    self.attendanceContent:SetHeight(math.max(1, #list * (CARD_ROW_HEIGHT + CARD_ROW_GAP)))
    return #list == 0
end

-- Вид «Дни»: лента рейд-дней, новые сверху.
function auction:RefreshAttendanceDays(period, now, resolver)
    local width = AttendanceContentWidth(self)
    self.attendanceContent:SetWidth(width)
    local list = self:BuildDaySummary(self.attendance or {}, now, period.range, self.attendanceBossFilter, resolver)
    self.attendanceViewData = {
        view = "days", data = list,
        info = { periodLabel = period.label, bossFilter = self.attendanceBossFilter, byMain = resolver ~= nil },
    }
    self.attendanceLegend:SetText("Ср. состав — сколько игроков в среднем было на килле; список боссов — в подсказке.")

    for i, item in ipairs(list) do
        local row = self:GetAttendanceCardRow(i)
        row.bossName = nil
        local dayTitle = date("%d.%m.%Y", item.t)
        row.tooltipLines = {
            dayTitle,
            table.concat(item.bosses, ", "),
            string.format("Киллов: %d  •  Уникальных игроков: %d  •  Ср. состав: %.1f", item.kills, item.uniquePlayers, item.avgPlayers),
        }
        row.title:SetWidth(math.max(120, width - 150))
        row.title:SetText(dayTitle)
        row.detail:SetWidth(math.max(120, width - 150))
        row.detail:SetText(string.format("Ср. состав %.1f  •  игроков %d  •  %s",
            item.avgPlayers, item.uniquePlayers, Truncate(table.concat(item.bosses, ", "), 58)))
        row.value:SetText(tostring(item.kills))
        row.valueLabel:SetText("киллов")
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.attendanceContent, "TOPLEFT", 0, -(i - 1) * (CARD_ROW_HEIGHT + CARD_ROW_GAP))
        row:SetSize(width, CARD_ROW_HEIGHT)
        row.baseAlpha = (i % 2 == 0) and 0.02 or 0
        row:SetBackdropColor(1, 1, 1, row.baseAlpha)
        row:Show()
    end
    HideRowsFrom(self.attendanceCardRows, #list + 1)
    HideRowsFrom(self.attendanceRows, 1)
    HideRowsFrom(self.attendancePlayerRows, 1)
    self.attendanceContent:SetHeight(math.max(1, #list * (CARD_ROW_HEIGHT + CARD_ROW_GAP)))
    return #list == 0
end

-- Лёгкая перекладка уже нарисованной таблицы Attendance прямо во время drag
-- окна (OnSizeChanged): меняются только ширина content, колонки и ширина
-- текстов/полос, без BuildAttendanceReport и пересоздания строк.
-- Исключение — «История»: при переходе через порог числа видимых дат-колонок
-- нужен новый срез последних киллов, поэтому вызывается RefreshAttendanceHistory
-- (тоже без изменения периода/фильтра, только при смене columns).
function auction:RelayoutAttendanceTable()
    local panel = self.attendancePanel
    if not panel or not panel:IsShown() or not self.attendanceContent then return end
    local width = AttendanceContentWidth(self)
    local view = self.attendanceView
    if view == "history" then
        local columns = self:GetAttendanceVisibleColumns()
        if columns ~= self.attendanceVisibleColumns then
            local period = self:GetAttendancePeriod()
            local resolver = self:IsAttendanceByMain() and self:GetAttendanceResolver() or nil
            self:RefreshAttendanceHistory(period, time(), resolver)
            return
        end
        self.attendanceContent:SetWidth(width)
        return
    end
    self.attendanceContent:SetWidth(width)
    if view == "players" then
        local lay = LayoutAttendancePlayerHeader(self, width)
        local report = self.attendanceReport
        local count = report and #report.players or 0
        for i = 1, count do
            local row = self.attendancePlayerRows[i]
            local entry = row and (row.entry or report.players[i])
            if row and entry then
                row:SetSize(width, PLAYER_ROW_HEIGHT)
                row.name:ClearAllPoints()
                row.name:SetPoint("LEFT", row, "LEFT", lay.nameX, 0)
                row.name:SetWidth(lay.nameW)
                row.pct:ClearAllPoints()
                row.pct:SetPoint("LEFT", row, "LEFT", lay.pctX, 0)
                row.pct:SetWidth(lay.pctW)
                row.barBg:ClearAllPoints()
                row.barBg:SetPoint("LEFT", row, "LEFT", lay.barX, 1)
                row.barBg:SetSize(lay.barW, 8)
                if entry.total > 0 then
                    row.barFill:SetWidth(math.max(1, math.floor((lay.barW - 2) * entry.pct / 100 + 0.5)))
                    row.barFill:Show()
                else
                    row.barFill:Hide()
                end
                row.was:ClearAllPoints()
                row.was:SetPoint("LEFT", row, "LEFT", lay.wasX, 0)
                row.was:SetWidth(lay.wasW)
                row.last:ClearAllPoints()
                row.last:SetPoint("LEFT", row, "LEFT", lay.lastX, 0)
                row.last:SetWidth(lay.lastW)
            end
        end
    elseif view == "bosses" or view == "days" then
        local list = self.attendanceViewData and self.attendanceViewData.data
        if type(list) == "table" then
            for i = 1, #list do
                local row = self.attendanceCardRows[i]
                if row then
                    row:SetSize(width, CARD_ROW_HEIGHT)
                    row.title:SetWidth(math.max(120, width - 150))
                    row.detail:SetWidth(math.max(120, width - 150))
                end
            end
        end
    end
end

-- ======================
-- Окно с текстом отчёта
-- ======================

-- Показывает окно с текстом отчёта по текущему виду (CSV с разделителем ";"):
-- текст сразу выделен, остаётся нажать Ctrl+C и вставить в Discord/Excel/форум.
function auction:ShowAttendanceReportWindow()
    local d = self.attendanceViewData
    if not d then return end
    local text = self:BuildAttendanceReportText(d.view, d.data, d.info)

    local frame = self.attendanceReportFrame
    if not frame then
        local c = self.theme.colors
        frame = CreateFrame("Frame", "EPBossAuctionAttendanceReportFrame", UIParent)
        frame:SetSize(560, 400)
        frame:SetPoint("CENTER")
        self:SetupWindow(frame)
        self:SkinPanel(frame)
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -14)
        title:SetText("Отчёт Attendance")
        title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])

        local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hint:SetPoint("TOP", title, "BOTTOM", 0, -4)
        hint:SetText("Текст выделен: Ctrl+C — скопировать, Esc — закрыть")
        hint:SetTextColor(0.7, 0.7, 0.7)

        local scroll = CreateFrame("ScrollFrame", "EPBossAuctionAttendanceReportScroll", frame, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 16, -56)
        scroll:SetPoint("BOTTOMRIGHT", -34, 50)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetFontObject(ChatFontNormal)
        edit:SetWidth(498)   -- ширина ScrollFrame (510) минус SCROLLBAR_GUTTER
        edit:SetAutoFocus(false)
        edit:SetMaxLetters(200000)
        edit:SetScript("OnEscapePressed", function() frame:Hide() end)
        scroll:SetScrollChild(edit)
        frame.edit = edit
        local reportScrollBar = _G["EPBossAuctionAttendanceReportScrollScrollBar"]
        if reportScrollBar then self:SkinScrollBar(reportScrollBar) end

        local close = CreateFrame("Button", nil, frame)
        close:SetSize(120, 24)
        close:SetPoint("BOTTOM", 0, 16)
        close:SetText("Закрыть")
        close:SetNormalFontObject(GameFontNormal)
        self:SkinButton(close)
        close:SetScript("OnClick", function() frame:Hide() end)

        self.attendanceReportFrame = frame
    end

    frame.edit:SetText(text)
    frame:Show()
    frame.edit:HighlightText()
    frame.edit:SetFocus()
end
