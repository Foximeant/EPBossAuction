local auction = EPBossAuction

auction.LEFT_PANEL_MARGIN = 14   -- отступ левой панели от краёв окна
auction.TABLE_HEADER_HEIGHT = 56 -- шапка-плашка: строка сортировки/фильтров + подписи колонок
auction.TABLE_RIGHT_RESERVE = 12 -- единый резерв справа под полосу прокрутки и зазор (SCROLLBAR_GUTTER)
auction.TABLE_ROW_GAP = 2        -- вертикальный зазор между скруглёнными строками
auction.TABLE_ITEM_COLUMN_FRACTION = 0.58 -- исходная доля ширины таблицы под предметы (ставки — остаток)

local TABLE_SORT_ORDER = { "list", "name", "bids", "mine" }
local TABLE_SORT_LABELS = {
    list = "Как в списке",
    name = "По названию",
    bids = "Со ставками выше",
    mine = "Мои выше",
}

-- Цвета собственной ставки в таблице и статуса под выбранным предметом.
-- Зелёный — игрок лидирует, оранжевый — его перебили.
local BID_LEADING_HEX = "|cff6bf58c"
local BID_OUTBID_HEX = "|cffff7857"

-- ============================================================
-- ui.lua — весь визуальный интерфейс аддона
-- ============================================================
-- Главное окно (auction.frame): слева панель управления (выбор
-- босса/предмета, поле ставки, кнопки лутера, явка), справа —
-- прокручиваемая таблица предметов текущего босса (auction.rowPool —
-- переиспользуемый пул строк, а не создание новых на каждый рефреш).
--
-- Данные (auction.bids/signups/bosses) и сеть (SendAddonMessage/
-- Handle_*) сюда не относятся — они в core.lua и comm.lua
-- соответственно. Этот файл только рисует и реагирует на клики,
-- вызывая методы оттуда.
--
-- Также здесь: окно "Что нового?" (ShowWhatsNewWindow, в самом низу
-- файла) и вспомогательные функции очистки ставок (EndAuctionLocal/
-- EndAuctionAllLocal/ClearBossLocal), которые тоже относятся к UI-
-- кнопке "Очистить таблицу", а не к сети (за сетевую часть очистки
-- отвечают Handle_END/Handle_END_ALL в comm.lua).
-- ============================================================

-- ======================
-- Создание основного окна (левая панель)
-- ======================
-- Строит главное окно целиком: левую панель управления (дропдауны,
-- поле ставки, кнопки ЛМ, кнопки явки) и правую прокручиваемую таблицу
-- предметов. Вызывается один раз при ADDON_LOADED (events.lua).
function auction:CreateUI()
    -- Инициализация пула строк (чтобы избежать nil в OnHide)
    self.rowPool = {}
    self.activeRows = {}
    self.itemInfoCache = {}
    self.hiddenItems = {}

    local frame = CreateFrame("Frame", "EPBossAuctionFrame", UIParent)
    frame:SetSize(self.db.window.width, self.db.window.height)
    frame:SetPoint(self.db.window.point or "CENTER", UIParent, self.db.window.relativePoint or "CENTER", self.db.window.x or 0, self.db.window.y or 0)
    auction:Shape(frame)
    if self:IsRound() then
        local c = self.theme.colors
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 }
        })
        frame:SetBackdropColor(c.window[1], c.window[2], c.window[3], c.window[4])
        frame:SetBackdropBorderColor(c.windowBorder[1], c.windowBorder[2], c.windowBorder[3], c.windowBorder[4])
    else
        frame:SetBackdrop({
            bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile="Interface/Tooltips/UI-Tooltip-Border",
            tile=true, tileSize=32, edgeSize=32,
            insets={left=8, right=8, top=8, bottom=8}
        })
        frame:SetBackdropColor(0,0,0,1)
    end
    frame:SetAlpha(self.db.window.alpha)
    frame:SetMovable(not self.db.window.locked)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        auction:SaveWindowPosition()
        auction:SaveSettings()
    end)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(self, delta)
        if IsControlKeyDown() then
            if delta > 0 then auction:ZoomIn() else auction:ZoomOut() end
        end
    end)
	frame:SetScript("OnHide", function()
		auction:ReturnRowsToPool()
        if auction.refreshTimer then
            auction:CancelTimer(auction.refreshTimer)
            auction.refreshTimer = nil
            auction.refreshPending = false
        end
        if auction.resizeTimer then
            auction:CancelTimer(auction.resizeTimer)
            auction.resizeTimer = nil
        end
        if auction.itemInfoRefreshTimer then
            auction:CancelTimer(auction.itemInfoRefreshTimer)
            auction.itemInfoRefreshTimer = nil
        end
	end)
    frame:Hide()
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(self.MAIN_FRAME_LEVEL)   -- вторичные окна: auction:SetupWindow (theme.lua)
    tinsert(UISpecialFrames, "EPBossAuctionFrame")
    self.frame = frame
    self:SkinPanel(frame)

    -- Кнопка закрытия: кастомный крестик из двух тонких повёрнутых полос
    -- вместо текстовой «X» (она выглядела случайным символом в кнопке).
    local close = CreateFrame("Button", "EPBossAuctionCloseButton", frame)
    self.closeButton = close
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -10, -10)
    close:SetScript("OnClick", function() frame:Hide() end)
    self:SkinButton(close)
    local closeColors = self.theme.colors
    local function MakeCloseBar(rotation)
        local bar = close:CreateTexture(nil, "OVERLAY")
        bar:SetSize(11, 2)
        bar:SetPoint("CENTER", close, "CENTER", 0, 0)
        bar:SetTexture("Interface\\Buttons\\WHITE8x8")
        bar:SetVertexColor(closeColors.accent[1], closeColors.accent[2], closeColors.accent[3], 1)
        bar:SetRotation(rotation)
        return bar
    end
    close.crossA = MakeCloseBar(math.rad(45))
    close.crossB = MakeCloseBar(math.rad(-45))
    close:HookScript("OnEnter", function()
        GameTooltip:SetOwner(close, "ANCHOR_LEFT")
        GameTooltip:AddLine("Закрыть")
        GameTooltip:AddLine("Окно можно снова открыть с кнопки у миникарты или командой /epba", 0.5, 1, 0.5, true)
        GameTooltip:Show()
        close.crossA:SetVertexColor(1, 1, 1, 1)
        close.crossB:SetVertexColor(1, 1, 1, 1)
    end)
    close:HookScript("OnLeave", function()
        GameTooltip:Hide()
        close.crossA:SetVertexColor(closeColors.accent[1], closeColors.accent[2], closeColors.accent[3], 1)
        close.crossB:SetVertexColor(closeColors.accent[1], closeColors.accent[2], closeColors.accent[3], 1)
    end)
    close:HookScript("OnHide", function() GameTooltip:Hide() end)

    -- Кнопка "Меню" в шапке: по клику — список "Настройки" / "Справка" /
    -- "Что нового" / "Нашли баг?" (раньше это были отдельные кнопки).
    local menuBtn = CreateFrame("Button", "EPBossAuctionMenuButton", frame)
    menuBtn:SetSize(64, 22)
    menuBtn:SetPoint("TOPRIGHT", close, "TOPLEFT", -8, 0)
    menuBtn:SetText("Меню")
    menuBtn:SetNormalFontObject(GameFontNormal)
    self:SkinButton(menuBtn)
    local mainMenu = CreateFrame("Frame", "EPBossAuctionMainMenu", UIParent, "UIDropDownMenuTemplate")
    UIDropDownMenu_Initialize(mainMenu, function(menu, level)
        local items = {
            { "Настройки", function() auction:OpenOptions() end },
            { "Справка", function() auction:ShowHelpWindow() end },
            { "Что нового (список изменений)", function() auction:ShowWhatsNewWindow(true) end },
            { "Нашли баг?", function() auction:ShowContactsWindow() end },
        }
        for _, item in ipairs(items) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = item[1]
            info.notCheckable = true
            info.func = item[2]
            UIDropDownMenu_AddButton(info, level)
        end
    end, "MENU")
    menuBtn:SetScript("OnClick", function()
        ToggleDropDownMenu(1, nil, mainMenu, menuBtn, 0, 0)
    end)
    menuBtn:HookScript("OnEnter", function()
        local c = auction.theme and auction.theme.colors
        if c then
            menuBtn:SetBackdropColor(c.buttonHover[1], c.buttonHover[2], c.buttonHover[3], c.buttonHover[4])
        end
        GameTooltip:SetOwner(menuBtn, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Меню")
        GameTooltip:AddLine("Настройки, справка, список изменений, контакты для сообщений об ошибках", 0.5, 1, 0.5)
        GameTooltip:Show()
    end)
    menuBtn:HookScript("OnLeave", function()
        local c = auction.theme and auction.theme.colors
        if c then
            menuBtn:SetBackdropColor(c.button[1], c.button[2], c.button[3], c.button[4])
        end
        GameTooltip:Hide()
    end)
    self.menuBtn = menuBtn

    -- Логотип-бренд в шапке окна (тот же logo.tga, что в левой панели «Ставок»).
    -- Виден на всех вкладках, кроме «Ставки»: там уже большой логотип.
    -- Клик открывает «Главную».
    local brand = CreateFrame("Button", "EPBossAuctionBrandButton", frame)
    brand:SetSize(66, 33)
    brand:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -6)
    local brandLogo = brand:CreateTexture(nil, "ARTWORK")
    brandLogo:SetAllPoints(brand)
    brandLogo:SetTexture(self.BRAND_LOGO_TEXTURE or "Interface\\AddOns\\EPBossAuction\\media\\logo.tga")
    if not brandLogo:GetTexture() then
        brandLogo:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
        brandLogo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    brand.logo = brandLogo
    brand:SetScript("OnClick", function() auction:OpenBidsWindow() end)
    brand:SetScript("OnEnter", function()
        GameTooltip:SetOwner(brand, "ANCHOR_RIGHT")
        GameTooltip:AddLine("EPBossAuction")
        GameTooltip:AddLine("Открыть вкладку «Ставки»", 0.5, 1, 0.5)
        GameTooltip:Show()
        brandLogo:SetVertexColor(1, 0.93, 0.82)
    end)
    brand:SetScript("OnLeave", function()
        GameTooltip:Hide()
        brandLogo:SetVertexColor(1, 1, 1)
    end)
    self.brandButton = brand

    -- ======================
    -- ЛЕВАЯ ПАНЕЛЬ УПРАВЛЕНИЯ
    -- ======================
    local leftPanel = CreateFrame("Frame", "EPBossAuctionLeftPanel", frame)
    leftPanel:SetWidth(170)
    local margin = self.LEFT_PANEL_MARGIN
    leftPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", margin, -margin)
    leftPanel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", margin, margin)
    auction:Shape(leftPanel)
    leftPanel:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    leftPanel:SetBackdropColor(unpack(auction.theme.colors.surface))
    leftPanel:SetBackdropBorderColor(0,0,0,1)
    self.leftPanel = leftPanel
    self:SkinPanel(leftPanel)

    -- Статус в шапке окна (над таблицей, только на вкладке «Ставки»):
    -- выбранный босс и состояние ставок. Раньше об этом говорили только
    -- галочка «Блок» и чат; теперь статус виден всем, включая игроков без
    -- прав ЛМ (у них сам блок ЛМ скрыт).
    local bidHeader = CreateFrame("Frame", "EPBossAuctionBidHeader", frame)
    bidHeader:SetPoint("TOPLEFT", leftPanel, "TOPRIGHT", 10, 4)
    bidHeader:SetPoint("TOPRIGHT", menuBtn, "TOPLEFT", -10, 0)
    bidHeader:SetHeight(30)
    local headerBoss = bidHeader:CreateFontString("EPBossAuctionHeaderBoss", "OVERLAY", "GameFontNormal")
    headerBoss:SetPoint("TOPLEFT", bidHeader, "TOPLEFT", 0, 0)
    headerBoss:SetPoint("TOPRIGHT", bidHeader, "TOPRIGHT", 0, 0)
    headerBoss:SetJustifyH("LEFT")
    headerBoss:SetWordWrap(false)
    headerBoss:SetText("Босс не выбран")
    headerBoss:SetTextColor(0.6, 0.6, 0.6)
    local headerStatus = bidHeader:CreateFontString("EPBossAuctionHeaderStatus", "OVERLAY", "GameFontNormalSmall")
    headerStatus:SetPoint("TOPLEFT", headerBoss, "BOTTOMLEFT", 0, -2)
    headerStatus:SetJustifyH("LEFT")
    headerStatus:SetWordWrap(false)
    self.bidHeader = bidHeader
    self.headerBossText = headerBoss
    self.headerStatusText = headerStatus

    -- Шапка панели: только логотип. Надпись EPBA уже нарисована внутри
    -- картинки, отдельный текст «EPBossAuction» больше не выводим.
    -- media/logo.tga — 512x256, 32-битный несжатый TGA (PNG клиент 5.4.8
    -- текстурой не читает, поэтому исходник icon2.png сначала обрезан по
    -- содержимому и сконвертирован в TGA с прозрачным фоном).
    local header = CreateFrame("Frame", "EPBossAuctionLeftHeader", leftPanel)
    header:SetSize(132, 66)
    header:SetPoint("TOP", leftPanel, "TOP", 0, -4)
    local logo = header:CreateTexture(nil, "ARTWORK")
    logo:SetAllPoints(header)
    logo:SetTexture("Interface\\AddOns\\EPBossAuction\\media\\logo.tga")
    if not logo:GetTexture() then   -- файла нет в папке аддона
        logo:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
        logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    self.leftPanelLogo = logo

    local c = auction.theme.colors
    -- Заголовок смыслового блока — как Header в options.lua: акцентный текст
    -- и тонкая полупрозрачная линия под ним. Позиционирует вызывающий код
    -- (якорь задаёт вертикаль и центр по ширине 140).
    local function MakeSectionHeader(parent, text)
        local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetWidth(140)
        label:SetJustifyH("LEFT")
        label:SetText(text)
        label:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
        local line = parent:CreateTexture(nil, "ARTWORK")
        line:SetTexture(c.accent[1], c.accent[2], c.accent[3], 0.35)
        line:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
        line:SetSize(140, 1)
        return label, line
    end

    -- 0. Выбор босса: одно двухуровневое меню Подземелье -> Босс
    -- (как на вкладках Attendance и «Резерв»). Подземелье — пункт первого
    -- уровня со стрелкой, боссы выбранного подземелья — второй уровень.
    local bossLabel = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bossLabel:SetPoint("TOP", header, "BOTTOM", 0, -1)
    bossLabel:SetJustifyH("CENTER")
    bossLabel:SetText("Босс:")
    local dropdown = CreateFrame("Frame", "EPBossDropdown", leftPanel, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOP", bossLabel, "BOTTOM", 0, 0)
    UIDropDownMenu_SetWidth(dropdown, 116)
    UIDropDownMenu_SetText(dropdown, "Выбрать босса")
    UIDropDownMenu_Initialize(dropdown, function(selfDD, level)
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
            local instanceName = UIDROPDOWNMENU_MENU_VALUE
            for _, bossName in ipairs(auction.instances[instanceName] or {}) do
                local boss = bossName
                local info = UIDropDownMenu_CreateInfo()
                -- Боссы без заведённых предметов помечаем серой пометкой в списке.
                -- Само имя (boss) остаётся чистым ключом auction.bosses — иначе
                -- выбор босса не находит его предметы и сбрасывается (RefreshTable).
                local bossItems = auction.bosses[boss]
                if bossItems and #bossItems == 0 then
                    info.text = boss.." |cff888888(не заполнено)|r"
                else
                    info.text = boss
                end
                info.func = function()
                    CloseDropDownMenus()
                    auction.selectedInstance = instanceName
                    auction.selectedBoss = boss
                    auction.selectedItem = nil
                    auction:UpdateBossDropdownText()
                    if auction.itemDropdown then
                        UIDropDownMenu_SetText(auction.itemDropdown, "Выбрать предмет")
                        UIDropDownMenu_Refresh(auction.itemDropdown)
                    end
                    auction:RequestRefresh()
                    auction:RefreshSignupButtons()
                end
                info.checked = (auction.selectedBoss == boss)
                UIDropDownMenu_AddButton(info, 2)
            end
        end
    end)
    self.bossDropdown = dropdown
    self.instanceDropdown = nil -- отдельного списка подземелий больше нет
    -- Компактное поле выбора босса: та же высота 22 px, что у остальных
    -- выпадающих списков настроек (а не высокий стандартный шаблон Blizzard).
    self.uiHelpers.LockDropdownHeight(dropdown)
    self:SkinDropdown(dropdown)

    -- 2. Выбор предмета
    local itemLabel = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    itemLabel:SetPoint("TOP", dropdown, "BOTTOM", 0, -15)
    itemLabel:SetJustifyH("CENTER")
    itemLabel:SetText("Предмет:")
    local itemDrop = CreateFrame("Frame", "EPItemDropdown", leftPanel, "UIDropDownMenuTemplate")
    itemDrop:SetPoint("TOP", itemLabel, "BOTTOM", 0, -6)
    UIDropDownMenu_SetWidth(itemDrop, 116)
    UIDropDownMenu_SetText(itemDrop, "Выбрать предмет")
    UIDropDownMenu_Initialize(itemDrop, function(selfDD, level)
        if not auction.selectedBoss then return end
        local items = auction.bosses[auction.selectedBoss]
        if not items then return end
        for _, itemID in ipairs(items) do
            local id = itemID
            local itemName = auction:GetCachedItemName(id)
            local info = UIDropDownMenu_CreateInfo()
            info.text = itemName
            info.func = function()
                auction.selectedItem = id
                UIDropDownMenu_SetText(auction.itemDropdown, itemName)
                auction:HighlightSelectedRow(id)
                auction.bidBox:SetFocus()
            end
            info.checked = (auction.selectedItem == id)
            UIDropDownMenu_AddButton(info)
        end
    end)
    self.itemDropdown = itemDrop
    self:SkinDropdown(itemDrop)

    -- Визуально скрыт: выбор предмета происходит кликом по строке в
    -- таблице (см. leftClick в CreateRowTemplate), дропдаун дублирует
    -- этот выбор и не нужен. Код НЕ удалён специально: auction.itemDropdown
    -- используется в других местах (клик по строке зовёт
    -- UIDropDownMenu_SetText(auction.itemDropdown, ...) для синхронизации
    -- текста, reserve.lua делает то же). На раскладку он не влияет: блок
    -- «Ставка» строится от выпадающего списка босса, а не от него. Чтобы
    -- вернуть видимость, уберите две строки ниже и встройте itemLabel/itemDrop
    -- в блок «Ставка» перед подписью выбранного предмета.
    itemLabel:Hide()
    itemDrop:Hide()

    -- Блок «Ставка»: крупная подпись выбранного предмета. Раньше после клика
    -- по строке оставалась только подсветка, а сам предмет был виден лишь в
    -- скрытом дропдауне — теперь всегда понятно, на что уйдёт ставка.
    local bidSectionLabel, bidSectionLine = MakeSectionHeader(leftPanel, "СТАВКА")
    bidSectionLabel:SetPoint("TOP", dropdown, "BOTTOM", 0, -4)
    local selectedItemText = leftPanel:CreateFontString("EPBossAuctionSelectedItemText", "OVERLAY", "GameFontNormal")
    selectedItemText:SetPoint("TOP", bidSectionLine, "BOTTOM", 0, -3)
    selectedItemText:SetWidth(148)
    selectedItemText:SetHeight(28)
    selectedItemText:SetJustifyH("CENTER")
    selectedItemText:SetJustifyV("TOP")
    selectedItemText:SetWordWrap(true)
    selectedItemText:SetMaxLines(2)
    selectedItemText:SetText("Кликните предмет в таблице")
    selectedItemText:SetTextColor(0.6, 0.6, 0.6)
    self.selectedItemText = selectedItemText

    -- Статус своей ставки по выбранному предмету: «Вы лидируете» / «Вас
    -- перебили» / «Вы ещё не ставили». Высота фиксированная (две строки
    -- даже в пустом состоянии), чтобы поле ставки не прыгало при обновлении.
    local bidStatusText = leftPanel:CreateFontString("EPBossAuctionBidStatusText", "OVERLAY", "GameFontNormalSmall")
    bidStatusText:SetPoint("TOP", selectedItemText, "BOTTOM", 0, -1)
    bidStatusText:SetWidth(150)
    bidStatusText:SetHeight(28)
    bidStatusText:SetJustifyH("CENTER")
    bidStatusText:SetJustifyV("TOP")
    bidStatusText:SetWordWrap(false)
    bidStatusText:SetText("")
    self.bidStatusText = bidStatusText

    -- 3. Поле ввода ставки
    local bidLabel = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bidLabel:SetPoint("TOP", bidStatusText, "BOTTOM", 0, -1)
    bidLabel:SetJustifyH("CENTER")
    bidLabel:SetText("Сумма ставки:")
    local editBox = CreateFrame("EditBox", "EPBidEditBox", leftPanel, "InputBoxTemplate")
    editBox:SetSize(140, 25)
    editBox:SetPoint("TOP", bidLabel, "BOTTOM", 0, -2)
    editBox:SetAutoFocus(false)
    editBox:SetNumeric(true)
    editBox:SetMaxLetters(6)
    editBox:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        if #text > 6 then
            self:SetText(string.sub(text, 1, 6))
            self:SetCursorPosition(6)
        end
        local amount = tonumber(text) or 0
        local isOffspec = auction.offspecCheckbox and auction.offspecCheckbox:GetChecked() or false
        local maxBid = auction:GetMaxBidAmount(isOffspec)
        if amount > 0 and amount > maxBid then
            self:SetTextColor(1, 0, 0)
            auction.myEPText:SetTextColor(1, 0, 0)
            if auction.maxBidText then
                auction.maxBidText:SetTextColor(1, 0, 0)
            end
        else
            self:SetTextColor(1, 1, 1)
            auction.myEPText:SetTextColor(1, 1, 1)
            if auction.maxBidText then
                auction.maxBidText:SetTextColor(0.7, 0.7, 0.7)
            end
        end
    end)
    editBox:SetScript("OnEnterPressed", function()
        auction:SendBidLocal()
    end)
    self.bidBox = editBox
    self:SkinInput(editBox)

    -- 4. Кнопка "Сделать ставку"
    local button = CreateFrame("Button", "EPBossAuctionBidButton", leftPanel, "UIPanelButtonTemplate")
    self.bidButton = button
    button:SetSize(140, 25)
    button:SetPoint("TOP", editBox, "BOTTOM", 0, -4)
    button:SetText("Сделать ставку")
    button:SetScript("OnClick", function()
        auction:SendBidLocal()
    end)
    self:SkinButton(button)

    -- 5. Доступный ЕП и максимальная ставка
    local epText = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    epText:SetPoint("TOP", button, "BOTTOM", 0, -5)
    epText:SetJustifyH("CENTER")
    epText:SetText("Ваш ЕП: ...")
    auction.myEPText = epText

    -- Текст максимальной ставки
    local maxBidText = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    maxBidText:SetPoint("TOP", epText, "BOTTOM", 0, -1)
    maxBidText:SetWidth(140)   -- фиксированная ширина: от её левого края стоит чекбокс
    maxBidText:SetJustifyH("CENTER")
    maxBidText:SetText("Макс. ставка: ...")
    maxBidText:SetTextColor(0.7, 0.7, 0.7)
    auction.maxBidText = maxBidText

    -- 6. Чекбокс «Офф-спек» (в блоке ставки)
    local offspecCheckbox = CreateFrame("CheckButton", "EPBossAuctionOffspecCheckbox", leftPanel, "UICheckButtonTemplate")
    offspecCheckbox:SetPoint("TOPLEFT", maxBidText, "BOTTOMLEFT", 0, -5)
    offspecCheckbox:SetSize(20, 20)
    local offspecText = offspecCheckbox:CreateFontString("EPBossAuctionOffspecCheckboxText", "OVERLAY", "GameFontNormal")
    offspecText:SetPoint("LEFT", offspecCheckbox, "RIGHT", 2, 0)
    offspecText:SetText("Офф-спек")
    offspecCheckbox:SetChecked(false)
    offspecCheckbox:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        if auction.myEP > 0 then
            auction:UpdateMaxBidDisplay()
        end
        local amount = tonumber(auction.bidBox:GetText()) or 0
        local maxBid = auction:GetMaxBidAmount(checked)
        if amount > 0 and amount > maxBid then
            auction.bidBox:SetTextColor(1, 0, 0)
        else
            auction.bidBox:SetTextColor(1, 1, 1)
        end
    end)
    self.offspecCheckbox = offspecCheckbox
    self:SkinCheckbox(offspecCheckbox)

    -- 7. Явка на босса (хочу бить / хочу отдохнуть) — отдельным блоком.
    -- Невидимый якорь шириной 140: заголовок и кнопки явки должны
    -- центрироваться по панели, а не по чекбоксу «Офф-спек» (он шириной
    -- 20 px стоит слева — из-за привязки к нему блок съезжал влево).
    local afterOffspec = CreateFrame("Frame", nil, leftPanel)
    afterOffspec:SetSize(140, 1)
    afterOffspec:SetPoint("TOPLEFT", offspecCheckbox, "BOTTOMLEFT", 0, -5)
    local signupHeading, signupLine = MakeSectionHeader(leftPanel, "ЯВКА")
    signupHeading:SetPoint("TOP", afterOffspec, "BOTTOM", 0, 0)
    self:CreateSignupButtons(leftPanel, signupLine, -3)

    -- 8. Блок «Лут-мастер»: только у ЛМ. Обычным игрокам «Блок» и «Очистить
    -- таблицу» не показываем (раньше они висели неактивными и загромождали
    -- панель). Состояние блокировки все видят в шапке окна.
    local lmSection = CreateFrame("Frame", "EPBossAuctionLMSection", leftPanel)
    lmSection:SetSize(170, 72)
    lmSection:SetPoint("TOP", self.signupButtons[#self.signupButtons], "BOTTOM", 0, -6)
    self.lmSection = lmSection

    local lmHeading, lmLine = MakeSectionHeader(lmSection, "ЛУТ-МАСТЕР")
    lmHeading:SetPoint("TOP", lmSection, "TOP", 0, 0)

    local lockCheckbox = CreateFrame("CheckButton", "EPBossAuctionLockCheckbox", lmSection, "UICheckButtonTemplate")
    lockCheckbox:SetPoint("TOPLEFT", lmLine, "BOTTOMLEFT", 0, -4)
    lockCheckbox:SetSize(20, 20)
    local lockText = lockCheckbox:CreateFontString("EPBossAuctionLockCheckboxText", "OVERLAY", "GameFontNormal")
    lockText:SetPoint("LEFT", lockCheckbox, "RIGHT", 2, 0)
    lockText:SetText("Блок")
    lockCheckbox:SetChecked(self.bidsLocked or false)
    lockCheckbox.text = lockText
    -- Обработчик ставим один раз и не перевешиваем в UpdateLockCheckbox:
    -- SkinCheckbox/SkinToggle добавляет сюда HookScript для отрисовки галочки
    -- или ползунка, а повторный SetScript("OnClick") стирает этот хук.
    lockCheckbox:SetScript("OnClick", function(self)
        if not auction:IsLootMaster() then return end
        local state = self:GetChecked() and true or false
        auction:SetBidsLocked(state)
        auction:Send("LOCK;"..(state and "true" or "false"), "RAID", nil, 0, "LOCK")
        auction:AnnounceToRaid(state and "Ставки ЗАБЛОКИРОВАНЫ" or "Ставки ОТКРЫТЫ", "lock")
    end)
    self.lockCheckbox = lockCheckbox
    self:SkinCheckbox(lockCheckbox)

    -- 9. Кнопка "Очистить таблицу" (только в блоке ЛМ)
    local endButton = CreateFrame("Button", "EPBossAuctionEndButton", lmSection, "UIPanelButtonTemplate")
    endButton:SetSize(140, 25)
    endButton:SetPoint("TOP", lmLine, "BOTTOM", 0, -28)
    endButton:SetText("Очистить таблицу")
    endButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    endButton:SetScript("OnClick", function(_, clickButton)
        if not auction:IsLootMaster() then return end
        if clickButton == "RightButton" then
            if not auction.selectedBoss then return end
            local bossName = auction.selectedBoss
            StaticPopupDialogs["EPBA_CONFIRM_CLEAR_BOSS"] = {
                text = "Очистить ставки по боссу\n\""..bossName.."\"?",
                button1 = "Да", button2 = "Отмена",
                OnAccept = function()
                    auction:EndAuctionLocal(bossName)
                    auction:Send("END;"..bossName, "RAID", nil, 0, "END:"..bossName)
                    auction:AnnounceToRaid("Ставки по \""..bossName.."\" очищены", "clear")
                end,
                timeout = 0, whileDead = true, hideOnEscape = true,
            }
            StaticPopup_Show("EPBA_CONFIRM_CLEAR_BOSS")
        else
            StaticPopupDialogs["EPBA_CONFIRM_CLEAR_ALL"] = {
                text = "Очистить ставки по ВСЕМ боссам?\nЭто затронет всех в рейде.\n\n(ПКМ по кнопке — очистить только текущего босса)",
                button1 = "Да, все", button2 = "Отмена",
                OnAccept = function()
                    auction:EndAuctionAllLocal()
                    auction:Send("END_ALL", "RAID", nil, 0, "END_ALL")
                    auction:AnnounceToRaid("Ставки по всем боссам очищены", "clear")
                end,
                timeout = 0, whileDead = true, hideOnEscape = true,
            }
            StaticPopup_Show("EPBA_CONFIRM_CLEAR_ALL")
        end
    end)
    self.endButton = endButton
    self:SkinButton(endButton)
    endButton:HookScript("OnEnter", function()
        GameTooltip:SetOwner(endButton, auction:GetTooltipAnchor())
        GameTooltip:SetText("ЛКМ — очистить всех боссов")
        GameTooltip:AddLine("ПКМ — очистить только текущего босса", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    endButton:HookScript("OnLeave", function() GameTooltip:Hide() end)

    -- 10. Низ панели (снизу вверх): версия, «Обновить таблицу», специализация, ник
    local versionText = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    versionText:SetPoint("BOTTOM", leftPanel, "BOTTOM", 0, 8)
    versionText:SetText("Версия "..self.version)

    local requestButton = CreateFrame("Button", "EPBossAuctionRequestButton", leftPanel, "UIPanelButtonTemplate")
    self.requestButton = requestButton
    requestButton:SetSize(140, 25)
    requestButton:SetPoint("BOTTOM", versionText, "TOP", 0, 6)
    requestButton:SetText("Обновить таблицу")
    requestButton:SetScript("OnClick", function()
        auction:RequestDataFromLM()
    end)
    self:SkinButton(requestButton)

    local specText = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    specText:SetPoint("BOTTOM", requestButton, "TOP", 0, 8)
    self.playerSpecText = specText

    local nameText = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameText:SetPoint("BOTTOM", specText, "TOP", 0, 3)
    self.playerNameText = nameText
    self:UpdatePlayerInfo()

    leftPanel:RegisterEvent("PLAYER_ENTERING_WORLD")
    leftPanel:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    leftPanel:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    leftPanel:SetScript("OnEvent", function() auction:UpdatePlayerInfo() end)

    -- ======================
    -- ПРАВАЯ ОБЛАСТЬ – ТАБЛИЦА
    -- ======================
    local scrollBG = CreateFrame("Frame", "EPBossAuctionScrollBG", frame)
    auction:Shape(scrollBG)
    scrollBG:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    scrollBG:SetBackdropColor(unpack(auction.theme.colors.surface))
    scrollBG:SetBackdropBorderColor(0,0,0,1)
    self.scrollBG = scrollBG
    self:SkinPanel(scrollBG)

    local scrollFrame = CreateFrame("ScrollFrame", "EPBossAuctionScrollFrame", frame, "UIPanelScrollFrameTemplate")
    self.scrollFrame = scrollFrame

    local content = CreateFrame("Frame", nil, scrollFrame)
    scrollFrame:SetScrollChild(content)
    self.content = content

    -- Неподвижная шапка таблицы: отдельная скруглённая плашка над ScrollFrame
    -- (не в прокручиваемом content, поэтому не уезжает вместе со строками).
    -- Верхняя строка — сортировка и активные фильтры, нижняя — подписи колонок.
    -- Позиции подписей/чипов пересчитывает UpdateTableHeader.
    local tableHeader = CreateFrame("Frame", "EPBossAuctionTableHeader", scrollBG)
    tableHeader:SetHeight(self.TABLE_HEADER_HEIGHT)
    tableHeader:SetPoint("BOTTOMLEFT", scrollFrame, "TOPLEFT", 0, 2)
    tableHeader:SetPoint("BOTTOMRIGHT", scrollFrame, "TOPRIGHT", 0, 2)
    self:Shape(tableHeader)
    tableHeader:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    local tableHeaderColors = self.theme.colors
    tableHeader:SetBackdropColor(tableHeaderColors.button[1], tableHeaderColors.button[2], tableHeaderColors.button[3], 0.32)
    self.tableHeader = tableHeader

    local tableHeaderItem = tableHeader:CreateFontString("EPBossAuctionTableHeaderItem", "OVERLAY", "GameFontNormalSmall")
    tableHeaderItem:SetPoint("BOTTOMLEFT", tableHeader, "BOTTOMLEFT", 10, 7)
    tableHeaderItem:SetText("Предмет")
    tableHeaderItem:SetTextColor(c.accent[1], c.accent[2], c.accent[3], 0.9)
    self.tableHeaderItem = tableHeaderItem

    local tableHeaderBids = tableHeader:CreateFontString("EPBossAuctionTableHeaderBids", "OVERLAY", "GameFontNormalSmall")
    tableHeaderBids:SetPoint("BOTTOMLEFT", tableHeader, "BOTTOMLEFT", 260, 7)
    tableHeaderBids:SetText("Ставки")
    tableHeaderBids:SetTextColor(c.accent[1], c.accent[2], c.accent[3], 0.9)
    self.tableHeaderBids = tableHeaderBids

    -- Тонкая линия-разделитель под шапкой (как полоска под заголовком в настройках).
    local tableHeaderLine = tableHeader:CreateTexture(nil, "ARTWORK")
    tableHeaderLine:SetTexture(c.accent[1], c.accent[2], c.accent[3], 0.25)
    tableHeaderLine:SetPoint("BOTTOMLEFT", tableHeader, "BOTTOMLEFT", 10, 4)
    tableHeaderLine:SetHeight(1)
    tableHeaderLine:SetWidth(100)   -- ширину/позицию ставит UpdateTableHeader
    self.tableHeaderLine = tableHeaderLine

    local tableHeaderMeta = tableHeader:CreateFontString("EPBossAuctionTableHeaderMeta", "OVERLAY", "GameFontDisableSmall")
    tableHeaderMeta:SetPoint("TOPRIGHT", tableHeader, "TOPRIGHT", -12, -13)
    tableHeaderMeta:SetJustifyH("RIGHT")
    tableHeaderMeta:SetWordWrap(false)
    self.tableHeaderMeta = tableHeaderMeta

    -- Порядок переключается кликом по кнопке (как компактный переключатель).
    local sortButton = CreateFrame("Button", "EPBossAuctionSortButton", tableHeader)
    sortButton:SetSize(160, 22)
    sortButton:SetPoint("TOPLEFT", tableHeader, "TOPLEFT", 10, -7)
    sortButton:SetNormalFontObject(GameFontNormalSmall)
    self:SkinButton(sortButton)
    sortButton:SetScript("OnClick", function() auction:CycleTableSort() end)
    sortButton:HookScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Порядок предметов")
        GameTooltip:AddLine("Нажмите, чтобы переключить: Как в списке -> По названию -> Со ставками выше -> Мои выше", 0.5, 1, 0.5, true)
        GameTooltip:Show()
    end)
    sortButton:HookScript("OnLeave", function() GameTooltip:Hide() end)
    self.tableSortButton = sortButton

    -- Кнопка «★ Мои» раньше стояла в верхней шапке окна. Теперь она живёт
    -- в строке фильтров таблицы и переключает watchlistOnly так же, как раньше.
    self:CreateWatchlistButton(tableHeader, sortButton)

    -- Чипы активных фильтров: клик по чипу сразу выключает этот фильтр.
    self.tableFilterChips = {}
    local function MakeFilterChip(text, width, isActive, disable)
        local chip = CreateFrame("Button", nil, tableHeader)
        chip:SetSize(width, 22)
        chip:SetNormalFontObject(GameFontNormalSmall)
        chip:SetText(text)
        self:SkinButton(chip)
        chip:SetScript("OnClick", function() disable() end)
        chip:HookScript("OnEnter", function(b)
            GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("Активный фильтр")
            GameTooltip:AddLine("Нажмите, чтобы отключить", 0.5, 1, 0.5, true)
            GameTooltip:Show()
        end)
        chip:HookScript("OnLeave", function() GameTooltip:Hide() end)
        chip.isActive = isActive
        self.tableFilterChips[#self.tableFilterChips + 1] = chip
        return chip
    end
    MakeFilterChip("Без ставок ×", 84,
        function() return auction.db.table.hideNoBids == true end,
        function()
            auction.db.table.hideNoBids = false
            auction:SaveSettings()
            if auction.RefreshSettings then auction:RefreshSettings() end
            auction:RequestRefresh()
        end)
    MakeFilterChip("Без резерва ×", 88,
        function() return auction.db.table.hideReserved == true end,
        function()
            auction.db.table.hideReserved = false
            auction:SaveSettings()
            if auction.RefreshSettings then auction:RefreshSettings() end
            auction:RequestRefresh()
        end)

    -- Уголок для растягивания окна: собственный чёткий рисунок из трёх светлых
    -- диагональных «стрелок» (media/resize_grip.tga, 32x32, с прозрачным фоном;
    -- размер степени двойки — требование загрузчика текстур WoW).
    -- Подсветка красит только сам рисунок стрелок (sizerTexture), без квадратной
    -- подложки: в покое — светлый нейтральный, на наведении — акцент палитры,
    -- при перетаскивании — его более яркий оттенок.
    local sizer = CreateFrame("Button", "EPBossAuctionSizer", frame)
    sizer:SetSize(24, 24)
    sizer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
    local sizerTexture = sizer:CreateTexture(nil, "BACKGROUND")
    sizerTexture:SetAllPoints(sizer)
    sizerTexture:SetTexture("Interface\\AddOns\\EPBossAuction\\media\\resize_grip.tga")
    if not sizerTexture:GetTexture() then
        -- запасной вариант, если файл не установлен
        sizerTexture:SetTexture("Interface\\Tooltips\\UI-Tooltip-Border")
        sizerTexture:SetTexCoord(0.05, 0.5, 0.05, 0.5, 0.05, 0.5, 0.5, 0.5)
    end
    sizer.texture = sizerTexture
    local sizerAccent = self.theme.colors.accent
    local function UpdateSizerColor()
        if sizer.pressed then
            sizerTexture:SetVertexColor(1, 0.92, 0.65, 1)
        elseif sizer.hover then
            sizerTexture:SetVertexColor(sizerAccent[1], sizerAccent[2], sizerAccent[3], 1)
        else
            sizerTexture:SetVertexColor(0.96, 0.93, 0.85, 1)
        end
    end
    UpdateSizerColor()
    sizer:SetScript("OnEnter", function(self)
        self.hover = true
        UpdateSizerColor()
    end)
    sizer:SetScript("OnLeave", function(self)
        self.hover = false
        UpdateSizerColor()
    end)
    sizer:SetScript("OnMouseDown", function(self)
        self.pressed = true
        UpdateSizerColor()
        local frame = self:GetParent()
        -- Сначала фиксируем TOPLEFT: окно, которое ещё не двигали, стоит на
        -- CENTER, и первый StartSizing мог резко расширить его.
        if auction.NormalizeMainWindowAnchorForResize then
            auction:NormalizeMainWindowAnchorForResize()
        end
        frame:StartSizing("BOTTOMRIGHT")
    end)
    sizer:SetScript("OnMouseUp", function(self)
        self.pressed = false
        self:GetParent():StopMovingOrSizing()
        UpdateSizerColor()
        local frame = self:GetParent()
        if auction.SaveWindowPosition then auction:SaveWindowPosition() end
        auction.db.window.width = frame:GetWidth()
        auction.db.window.height = frame:GetHeight()
        auction:SaveSettings()
        auction:RequestRefresh()
    end)
    self.sizer = sizer

    frame:SetResizable(true)
    frame:SetMinResize(650, 605)
    frame:SetMaxResize(1200, 900)

    -- HookScript, не SetScript: Shape уже повесил сюда пересчёт скруглённых
    -- текстур, и SetScript стёр бы его при изменении размера окна.
    frame:HookScript("OnSizeChanged", function()
        -- Как «Главная»: таблица «Ставок» перекладывается сразу во время drag,
        -- не дожидаясь дебаунса. Тяжёлый RefreshTable и колбэки модулей — ниже.
        if auction.frame and auction.frame:IsShown() and auction.RelayoutBidsTable then
            auction:RelayoutBidsTable()
        end
        if auction.resizeTimer then
            auction:CancelTimer(auction.resizeTimer)
            auction.resizeTimer = nil
        end
        local now = GetTime()
        auction.lastResize = now
        auction.resizeTimer = auction:ScheduleTimer(function()
            if GetTime() - (auction.lastResize or 0) > 0.25 then
                if auction.frame and auction.frame:IsShown() then
                    auction:UpdateScrollFrameSize()
                    auction:Fire("WINDOW_RESIZED")   -- модули перерисовывают таблицы под новую ширину
                    auction:RequestRefresh()
                end
            end
            auction.resizeTimer = nil
        end, 0.25)
    end)

    self:UpdateScrollFrameSize()

    local scrollBar = _G["EPBossAuctionScrollFrameScrollBar"]
    if scrollBar then self:SkinScrollBar(scrollBar) end

    self:UpdateLockCheckbox()
    self:UpdateLMButtonsState()
    self:UpdateSelectedItemDisplay()

    -- Slash команды
    SLASH_EPBA1 = "/epba"
    SlashCmdList["EPBA"] = function(msg)
        msg = strlower(strtrim(msg or ""))
        if msg == "bug" then
            auction:ShowContactsWindow()
            return
        elseif msg == "help" then
            auction:ShowHelpWindow()
            return
        elseif msg == "new" or msg == "changelog" then
            auction:ShowWhatsNewWindow(true)
            return
        elseif msg == "modules" or msg == "module" then
            auction:ShowModulesWindow()   -- module.lua
            return
        elseif msg:sub(1, 4) == "diag" then
            auction:DiagCommand(msg:sub(5))   -- diag.lua
            return
        end
        if frame:IsShown() then frame:Hide() else frame:Show(); auction:ForceEPUpdate() end
    end
    SLASH_EPGP_FIND1 = "/epgpfind"
    SlashCmdList["EPGP_FIND"] = function()
        auction:FindEPGP()
    end
    SLASH_EPBA_SAVE1 = "/epbasave"
    SlashCmdList["EPBA_SAVE"] = function()
        auction:ForceSave()
    end
    SLASH_EPBA_UPDATE1 = "/epbaupdate"
    SlashCmdList["EPBA_UPDATE"] = function()
        auction:ForceEPUpdate(function(success, ep) end)
    end
    SLASH_EPBA_ZOOM_IN1 = "/epbazoom+"
    SlashCmdList["EPBA_ZOOM_IN"] = function()
        auction:ZoomIn()
        print("|cff00ff00[EPBA]|r Масштаб: "..math.floor(auction.windowScale * 100).."%")
    end
    SLASH_EPBA_ZOOM_OUT1 = "/epbazoom-"
    SlashCmdList["EPBA_ZOOM_OUT"] = function()
        auction:ZoomOut()
        print("|cff00ff00[EPBA]|r Масштаб: "..math.floor(auction.windowScale * 100).."%")
    end
    SLASH_EPBA_ZOOM_RESET1 = "/epbazoomreset"
    SlashCmdList["EPBA_ZOOM_RESET"] = function()
        auction:ResetZoom()
        print("|cff00ff00[EPBA]|r Масштаб сброшен до 100%")
    end
    SLASH_EPBA_OPTIONS1 = "/epbaoptions"
    SlashCmdList["EPBA_OPTIONS"] = function()
        auction:OpenOptions()
    end
    -- Вкладки главного окна и их панели (tabs.lua); вкладки модулей добавляются при их подключении
    self:CreateTabs(frame)

    frame:SetScript("OnShow", function()
        auction:UpdateMainTabs()
        auction:ForceClickable()
        auction:UpdateLockCheckbox()
        auction:UpdateLMButtonsState()
        auction:UpdateSelectedItemDisplay()
        auction:UpdateTableHeader()
        auction:ForceEPUpdate()
        auction:UpdatePlayerInfo()
        if auction.selectedBoss then
            auction:RefreshTable()
        end
    end)

end

-- ======================
-- Персонаж внизу левой панели
-- ======================
-- Ник цветом класса и текущая специализация.
function auction:UpdatePlayerInfo()
    if not self.playerNameText then return end
    local _, class = UnitClass("player")
    local color = class and RAID_CLASS_COLORS[class]
    self.playerNameText:SetText(UnitName("player") or "")
    if color then
        self.playerNameText:SetTextColor(color.r, color.g, color.b)
    end
    local index = GetSpecialization()
    local specName
    if index then
        local _, name = GetSpecializationInfo(index)
        specName = name
    end
    self.playerSpecText:SetText(specName or "Без специализации")
end

-- ======================
-- Обновление размеров скролл-фрейма
-- ======================
-- Лёгкая перекладка уже созданных строк «Ставок» прямо во время растягивания
-- окна: меняем только геометрию (ширины/якоря/колонки), без возврата строк в
-- пул и без пересборки текстов/ставок. Полный RefreshTable остаётся на дебаунсе
-- в OnSizeChanged (0.25 с), чтобы данные и модули обновились после drag.
function auction:RelayoutBidsTable()
    if not self.frame or not self.frame:IsShown() or self.activeTab ~= "bids" then return end
    if not self.scrollFrame or not self.content then return end
    self:UpdateScrollFrameSize()
    local metrics = self:GetTableLayoutMetrics()
    local availableWidth = metrics.availableWidth
    self.content:SetWidth(availableWidth)
    local iconSize = math.max(14, math.min(22, metrics.rowHeight - 2))
    for _, row in ipairs(self.activeRows or {}) do
        if row.itemID then
            row:SetSize(availableWidth, metrics.rowHeight)
            local nameStart = 10
            if metrics.showIcons and row.icon and row.icon:IsShown() then
                nameStart = 9 + iconSize + 6
            end
            row.itemName:SetWidth(math.max(40, metrics.itemWidth - nameStart - self.STAR_SPACE))
            row.bidsStr:ClearAllPoints()
            row.bidsStr:SetPoint("LEFT", row, "LEFT", metrics.itemWidth + 12, 0)
            row.bidsStr:SetWidth(math.max(10, availableWidth - metrics.itemWidth - 24))
            row.leftClick:ClearAllPoints()
            row.leftClick:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
            row.leftClick:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", metrics.itemWidth, 0)
            row.rightClick:ClearAllPoints()
            row.rightClick:SetPoint("TOPLEFT", row, "TOPLEFT", metrics.itemWidth, 0)
            row.rightClick:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
            self:LayoutRowStar(row, metrics.itemWidth)
        end
    end
end

function auction:UpdateScrollFrameSize()
    if not self.frame or not self.scrollFrame then return end
    -- Сверху место под кнопки шапки («Меню», закрыть) и
    -- неподвижный заголовок колонок; сам ScrollFrame начинается под ним.
    local headerH = self.TABLE_HEADER_HEIGHT or 56
    self.scrollFrame:SetPoint("TOPLEFT", self.leftPanel, "TOPRIGHT", 10, self.LEFT_PANEL_MARGIN - 45 - headerH)
    self.scrollFrame:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -16, 16)
    if self.scrollBG then
        -- Фон таблицы поднимается на высоту шапки и остаётся под ней.
        self.scrollBG:SetPoint("TOPLEFT", self.scrollFrame, "TOPLEFT", -2, 2 + headerH)
        self.scrollBG:SetPoint("BOTTOMRIGHT", self.scrollFrame, "BOTTOMRIGHT", 2, -2)
    end
    if self.UpdateTableHeader then self:UpdateTableHeader() end
end

-- ======================
-- Обновление отображения максимальной ставки
-- ======================
-- Обновляет текст максимально допустимой ставки под текущий режим (обычная/офф-спек, по чекбоксу).
function auction:UpdateMaxBidDisplay()
    if not self.maxBidText then return end
    
    local isOffspec = self.offspecCheckbox and self.offspecCheckbox:GetChecked() or false
    local maxBid = self:GetMaxBidAmount(isOffspec)
    local currentBid = tonumber(self.bidBox:GetText()) or 0
    
    self.maxBidText:SetText(string.format("Макс. ставка: %s", self:FormatNumber(maxBid)))
    
    if currentBid > 0 and currentBid > maxBid then
        self.maxBidText:SetTextColor(1, 0, 0)
    else
        self.maxBidText:SetTextColor(0.7, 0.7, 0.7)
    end
    self:FavoritesUpdateBar()   -- та же информация на вкладке «Избранное»
end

-- ======================
-- Установка состояния блокировки
-- ======================
-- Устанавливает состояние блокировки ставок (self.bidsLocked) и
-- синхронизирует чекбокс/доступность кнопки ставки в UI под это состояние.
function auction:SetBidsLocked(state)
    state = state and true or false
    self.bidsLocked = state
    if self.lockCheckbox then
        -- SetChecked сам по себе не обновляет кастомную галочку/тугл:
        -- вызываем общий helper, который дергает _epbaRefresh у скина.
        if self.uiHelpers and self.uiHelpers.SetCheckboxChecked then
            self.uiHelpers.SetCheckboxChecked(self.lockCheckbox, state)
        else
            self.lockCheckbox:SetChecked(state)
        end
    end
    if self.bidButton then
        if state then
            self.bidButton:Disable()
            self.bidButton:SetAlpha(0.5)
        else
            self.bidButton:Enable()
            self.bidButton:SetAlpha(1.0)
        end
    end
    self:FavoritesUpdateBar()   -- кнопка ставки на вкладке «Избранное»
    self:UpdateHeaderStatus()
    self:Debug("Блокировка ставок: "..tostring(state))
end

-- ======================
-- Обновление состояния чекбокса
-- ======================
-- Включает/выключает доступность чекбокса блокировки под роль, не трогая
-- его OnClick: у ЛМ весь блок «ЛУТ-МАСТЕР» видим; у остальных блок скрыт
-- целиком. Отдельно освежаем скин, чтобы тугл/галочка совпадали с
-- self.bidsLocked и после смены роли, и после программного SetBidsLocked.
function auction:UpdateLockCheckbox()
    if not self.lockCheckbox then return end
    local isLM = self:IsLootMaster()
    if self.lmSection then
        if isLM then self.lmSection:Show() else self.lmSection:Hide() end
    end
    if isLM then
        self.lockCheckbox:Enable()
        self.lockCheckbox:SetAlpha(1.0)
    else
        self.lockCheckbox:Disable()
        self.lockCheckbox:SetAlpha(0.5)
    end
    if self.lockCheckbox._epbaRefresh then self.lockCheckbox._epbaRefresh(self.lockCheckbox) end
    if self.bidButton then
        if self.bidsLocked then
            self.bidButton:Disable()
            self.bidButton:SetAlpha(0.5)
        else
            self.bidButton:Enable()
            self.bidButton:SetAlpha(1.0)
        end
    end
    self:UpdateHeaderStatus()
end

-- ======================
-- Обновление состояния кнопок для лутера
-- ======================
-- Показывает/скрывает весь блок «ЛУТ-МАСТЕР» в зависимости от роли и
-- включает/выключает кнопку "Очистить таблицу" (доступна только ЛМ).
function auction:UpdateLMButtonsState()
    local isLM = self:IsLootMaster()
    if self.lmSection then
        if isLM then self.lmSection:Show() else self.lmSection:Hide() end
    end
    if self.endButton then
        if isLM then self.endButton:Enable() else self.endButton:Disable() end   -- SetEnabled в 3.3.5 нет
        if isLM then
            self.endButton:SetAlpha(1.0)
        else
            self.endButton:SetAlpha(0.5)
        end
    end
    self:UpdateHeaderStatus()
end

-- ======================
-- Статус в шапке окна
-- ======================
-- Строка над таблицей (только на вкладке «Ставки»): выбранный босс и
-- состояние ставок — роль ЛМ и блокировка. Зовётся при выборе босса,
-- смене роли/блокировки и показе вкладки; при отсутствии виджетов молчит.
function auction:UpdateHeaderStatus()
    if not self.bidHeader or not self.headerBossText or not self.headerStatusText then return end
    local c = self.theme.colors
    if self.selectedBoss then
        self.headerBossText:SetText("Босс: "..self.selectedBoss)
        self.headerBossText:SetTextColor(c.accent[1], c.accent[2], c.accent[3], 1)
    else
        self.headerBossText:SetText("Босс не выбран")
        self.headerBossText:SetTextColor(0.6, 0.6, 0.6)
    end
    local isLM = self:IsLootMaster()
    local text, r, g, b
    if isLM and self.bidsLocked then
        text, r, g, b = "Вы — лутмастер  •  Ставки закрыты", 1, 0.38, 0.32
    elseif isLM then
        text, r, g, b = "Вы — лутмастер  •  Ставки открыты", c.accent[1], c.accent[2], c.accent[3]
    elseif self.bidsLocked then
        text, r, g, b = "Ставки закрыты", 1, 0.38, 0.32
    else
        text, r, g, b = "Ставки открыты", 0.65, 0.65, 0.65
    end
    self.headerStatusText:SetText(text)
    self.headerStatusText:SetTextColor(r, g, b, 1)
    if self.HomeRefreshSoon then self:HomeRefreshSoon() end
end

-- ======================
-- Кэширование информации о предмете
-- ======================
-- Название + иконка предмета с кэшированием (self.itemInfoCache), с учётом
-- легаси-переопределения имени через GetConfiguredItemName (сейчас всегда
-- nil). Основной источник для отрисовки строки таблицы (RenderItemRow).
function auction:GetCachedItemInfo(itemID, bossName)
    if not itemID then return nil, nil end
    local configuredName = self:GetConfiguredItemName(bossName or self.selectedBoss, itemID)
    local cached = self.itemInfoCache[itemID]
    if cached then
        return configuredName or cached.name, cached.icon
    end
    local name, link = GetItemInfo(itemID)
    local icon = GetItemIcon(itemID)
    if name then
        self.itemInfoCache[itemID] = { name = name, icon = icon, link = link }
    else
        self:RequestItemInfo(itemID)   -- запрос у сервера через скрытый тултип (см. core.lua)
    end
    return configuredName or name, icon
end

-- Обёртка над GetCachedItemInfo, отбрасывающая иконку — там, где нужно
-- только имя (тултип, текст строки без иконки).
function auction:GetCachedItemName(itemID, bossName)
    local name = self:GetCachedItemInfo(itemID, bossName)
    return name or ("item:"..tostring(itemID))
end

-- Полная ссылка на предмет (цвет + имя) для чата и примерочной. Если
-- GetItemInfo ещё не вернул данные, просим их через скрытый тултип и даём
-- минимальную ссылку "item:ID" — она тоже принимается DressUp и чатом.
function auction:GetItemLink(itemID)
    if not itemID then return nil end
    local cached = self.itemInfoCache[itemID]
    if cached and cached.link then return cached.link end
    local name, link = GetItemInfo(itemID)
    if link then
        if cached then
            cached.link = link
        else
            self.itemInfoCache[itemID] = { name = name, icon = GetItemIcon(itemID), link = link }
        end
        return link
    end
    self:RequestItemInfo(itemID)
    return "item:" .. tostring(itemID)
end

-- Обрабатывает Shift+ЛКМ (ссылка в чат) и Ctrl+ЛКМ (примерка) на строке
-- предмета. Возвращает true, если обычный выбор предмета надо отменить.
-- Клавиши берутся из штатных привязок WoW (CHATLINK/DRESSUP), поэтому
-- работают и если игрок переназначил модификатор в настройках игры.
function auction:HandleItemModifiedClick(itemID)
    if not itemID then return false end
    local chatLink = IsModifiedClick("CHATLINK")
    local dressUp = IsModifiedClick("DRESSUP")
    if not chatLink and not dressUp then return false end

    local link = self:GetItemLink(itemID)
    if not link then return false end
    if dressUp then
        DressUpItemLink(link)
        return true
    end

    -- Если чат сейчас не открыт, штатный ChatEdit_InsertLink вернёт false.
    -- Сами открываем строку ввода и вставляем ссылку (как Shift+ЛКМ по
    -- предмету в сумке).
    if not ChatEdit_GetActiveWindow() then
        ChatFrame_OpenChat("", DEFAULT_CHAT_FRAME)
    end
    ChatEdit_InsertLink(link)
    return true
end

function auction:AppendItemClickHint()
    GameTooltip:AddLine("Shift+ЛКМ — ссылка в чат, Ctrl+ЛКМ — примерка", 0.55, 0.8, 0.55, true)
end

-- ======================
-- Явка на босса (хочу бить / хочу отдохнуть)
-- ======================
-- Создаёт кнопки явки (по auction.SIGNUP_CATEGORIES) под указанным
-- якорем, каждая — со своим ручным скином (см. комментарий про SkinButton
-- в theme.lua), обработчиком клика (ToggleSignup) и тултипом со списком
-- отметившихся.
function auction:CreateSignupButtons(parent, anchorAbove, offsetY)
    local c = self.theme.colors
    self.signupButtons = {}
    local prevAnchor = anchorAbove

    for i, cat in ipairs(self.SIGNUP_CATEGORIES) do
        local btn = CreateFrame("Button", nil, parent)
        btn:SetSize(140, 22)
        if i == 1 then
            btn:SetPoint("TOP", prevAnchor, "BOTTOM", 0, offsetY or -14)
        else
            btn:SetPoint("TOP", self.signupButtons[i - 1], "BOTTOM", 0, -4)
        end

        auction:Shape(btn)
        btn:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 }
        })
        btn:SetBackdropColor(c.button[1], c.button[2], c.button[3], c.button[4])
        btn:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])

        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("LEFT", 5, 0)
        icon:SetTexture(cat.icon)
        btn.icon = icon

        local text = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        text:SetPoint("LEFT", icon, "RIGHT", 5, 0)
        text:SetJustifyH("LEFT")
        btn.text = text

        btn.category = cat.key
        btn.label = cat.label

        btn:SetScript("OnClick", function()
            if not auction.selectedBoss then return end
            auction:ToggleSignup(auction.selectedBoss, cat.key)
            auction:RefreshSignupButtons()
        end)

        btn:SetScript("OnEnter", function()
            if not auction.selectedBoss then
                btn:SetBackdropColor(c.buttonHover[1], c.buttonHover[2], c.buttonHover[3], c.buttonHover[4])
                return
            end
            btn:SetBackdropColor(c.buttonHover[1], c.buttonHover[2], c.buttonHover[3], c.buttonHover[4])
            GameTooltip:SetOwner(btn, auction:GetTooltipAnchor())
            GameTooltip:SetText(cat.label)
            local names = auction:GetSignupNames(auction.selectedBoss, cat.key)
            if #names == 0 then
                GameTooltip:AddLine("Пока никто не отметился", 0.6, 0.6, 0.6)
            else
                GameTooltip:AddLine(table.concat(names, ", "), 1, 1, 1, true)
            end
            GameTooltip:Show()
        end)

        btn:SetScript("OnLeave", function()
            GameTooltip:Hide()
            auction:RefreshSignupButtons()
        end)

        self.signupButtons[i] = btn
    end

    self:RefreshSignupButtons()
end

-- Обновляет счётчик ("Хочу бить (7)") и подсветку "нажато" на своей отметке.
-- Перерисовывает текст/подсветку кнопок явки под текущего выбранного
-- босса: счётчик в скобках и "нажатое" состояние своей отметки. Дёргается
-- после любого изменения явки или смены босса.
function auction:RefreshSignupButtons()
    if not self.signupButtons then return end
    local c = self.theme.colors
    local playerName = UnitName("player")
    for _, btn in ipairs(self.signupButtons) do
        if not auction.selectedBoss then
            btn.text:SetText(btn.label)
            btn:SetBackdropColor(c.buttonDisabled[1], c.buttonDisabled[2], c.buttonDisabled[3], c.buttonDisabled[4])
            btn:Disable()
        else
            btn:Enable()
            local count = self:GetSignupCount(auction.selectedBoss, btn.category)
            btn.text:SetText(btn.label.." ("..count..")")
            local mine = self:IsSignedUp(auction.selectedBoss, btn.category, playerName)
            if mine then
                btn:SetBackdropColor(c.accent[1], c.accent[2], c.accent[3], 0.9)
                btn.text:SetTextColor(0, 0, 0)
            else
                btn:SetBackdropColor(c.button[1], c.button[2], c.button[3], c.button[4])
                btn.text:SetTextColor(1, 1, 1)
            end
        end
    end
end

-- ======================
-- Пул строк и создание шаблона
-- ======================
-- Спокойная палитра строк: зебра почти незаметна, наведение — лёгкое
-- нейтральное, выбранная строка — полупрозрачный акцент темы. Старые
-- db.table.*RowColor больше не задают вид main-таблицы (они остались для
-- «Избранных предметов» и совместимости).
function auction:GetTableRowColors()
    local c = self.theme.colors
    return {
        even = { 1, 1, 1, 0.02 },
        odd = { 0, 0, 0, 0 },
        selected = { c.accent[1], c.accent[2], c.accent[3], 0.15 },
        hover = { 1, 1, 1, 0.07 },
        leading = { 0.42, 0.96, 0.55, 0.075 },
        outbid = { 1.0, 0.47, 0.34, 0.065 },
        leadingHover = { 0.42, 0.96, 0.55, 0.14 },
        outbidHover = { 1.0, 0.47, 0.34, 0.13 },
    }
end

-- Статус МОЕЙ ставки на предмет: "leading" / "outbid" / nil. Используется
-- только для мягкой подсветки фона строки в main-таблице.
function auction:GetMyBidRowState(bossName, itemID)
    if not bossName or not itemID then return nil end
    local key = bossName..":"..itemID
    local myBid = tonumber(self.myBidCache[key]) or 0
    if myBid <= 0 then return nil end
    if myBid >= (tonumber(self.maxBidCache[key]) or 0) then return "leading" end
    return "outbid"
end

-- Базовый (не hover) фон строки: выбранная строка важнее статуса моей ставки.
function auction:GetTableRowBaseColor(row, colors)
    colors = colors or self:GetTableRowColors()
    if row.itemID and row.itemID == self.selectedItem then return colors.selected end
    if row.bidStatus == "leading" then return colors.leading end
    if row.bidStatus == "outbid" then return colors.outbid end
    return (row.index % 2 == 0) and colors.even or colors.odd
end

-- Красит фон строки. В круглой теме строка рисуется Shape-подложкой
-- (row._epbaRoundBG), поэтому обычная зебра, наведение и выбранная строка
-- получают скруглённые углы; в квадратной теме по-прежнему используется
-- плоская текстура row.bg.
function auction:SetRowBackground(row, r, g, b, a)
    if not row then return end
    if row._epbaRoundBG then
        row:SetBackdropColor(r, g, b, a)
    elseif row.bg then
        row.bg:SetTexture(r, g, b, a)
    end
    if row.selectionBar then
        if row.itemID and row.itemID == self.selectedItem then
            row.selectionBar:Show()
        else
            row.selectionBar:Hide()
        end
    end
end

function auction:SetRowHoverBackground(row)
    local colors = self:GetTableRowColors()
    local hover = colors.hover
    if row.bidStatus == "leading" then hover = colors.leadingHover
    elseif row.bidStatus == "outbid" then hover = colors.outbidHover end
    self:SetRowBackground(row, hover[1], hover[2], hover[3], hover[4])
end

-- Создаёт ОДИН шаблон строки таблицы предметов (используется пулом,
-- см. GetRowFromPool/ReturnRowsToPool — строки переиспользуются, а не
-- создаются заново на каждый рефреш). Каждая строка разбита на две
-- кликабельные зоны: левая (leftClick, 250px) — выбор предмета под ставку
-- + тултип самого предмета; правая (rightClick, остаток ширины) — тултип
-- со списком всех ставок (ShowBidsTooltip). Правый клик в обеих зонах —
-- скрыть предмет из таблицы на сессию (HideItemForSession).
function auction:CreateRowTemplate()
    local row = CreateFrame("Button", nil, self.content)
    row:SetSize(100, 20)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    row.bg = bg
    if self:IsRound() then
        self:Shape(row)
        row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        row._epbaRoundBG = true
        bg:Hide()
    end

    local rowAccent = self.theme.colors.accent
    local selectionBar = row:CreateTexture(nil, "OVERLAY")
    selectionBar:SetTexture(rowAccent[1], rowAccent[2], rowAccent[3], 1)
    selectionBar:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -5)
    selectionBar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 5)
    selectionBar:SetWidth(3)
    selectionBar:Hide()
    row.selectionBar = selectionBar

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", row, "LEFT", 9, 0)
    icon:Hide()
    row.icon = icon

    local itemName = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    itemName:SetPoint("LEFT", 10, 0)
    itemName:SetJustifyH("LEFT")
    itemName:SetWordWrap(false)
    row.itemName = itemName

    local bidsStr = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bidsStr:SetPoint("LEFT", row, "LEFT", 250, 0)
    bidsStr:SetJustifyH("LEFT")
    bidsStr:SetWordWrap(false)
    row.bidsStr = bidsStr

    -- Левая кликабельная область (выбор предмета)
    local leftClick = CreateFrame("Button", nil, row)
    leftClick:SetPoint("TOPLEFT")
    leftClick:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", 250, 0)
    leftClick:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    leftClick:SetScript("OnClick", function(_, button)
        if not row.itemID then return end
        if button == "LeftButton" and auction:HandleItemModifiedClick(row.itemID) then return end
        if button == "RightButton" and auction.selectedBoss then
            auction:HideItemForSession(auction.selectedBoss, row.itemID)
            if auction.selectedItem == row.itemID then
                auction.selectedItem = nil
                UIDropDownMenu_SetText(auction.itemDropdown, "Выбрать предмет")
            end
            auction:RefreshTable()
            return
        end
        if auction.selectedBoss and auction:IsReserved(auction.selectedBoss, row.itemID) then
            auction:ReserveClickNotice()
            return
        end
        auction.selectedItem = row.itemID
        UIDropDownMenu_SetText(auction.itemDropdown, auction:GetCachedItemName(row.itemID))
        auction:HighlightSelectedRow(row.itemID)
        auction.bidBox:SetFocus()
    end)
    leftClick:SetScript("OnEnter", function()
        if not row.itemID then return end
        GameTooltip:SetOwner(leftClick, auction:GetTooltipAnchor())
        GameTooltip:SetHyperlink("item:"..row.itemID)
        auction:AppendReserveTooltip(row.itemID)
        auction:AppendItemClickHint()
        GameTooltip:Show()
        if row.itemID ~= auction.selectedItem then
            auction:SetRowHoverBackground(row)
        end
    end)
    leftClick:SetScript("OnLeave", function()
        GameTooltip:Hide()
        auction:RestoreRowBackground(row)
    end)
    row.leftClick = leftClick

    -- Правая область (тултип ставок)
    local rightClick = CreateFrame("Button", nil, row)
    rightClick:SetPoint("TOPLEFT", row, "TOPLEFT", 250, 0)
    rightClick:SetPoint("BOTTOMRIGHT")
    rightClick:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    rightClick:SetScript("OnClick", function(_, button)
        if not row.itemID then return end
        if button == "LeftButton" and auction:HandleItemModifiedClick(row.itemID) then return end
        if button == "RightButton" and auction.selectedBoss then
            auction:HideItemForSession(auction.selectedBoss, row.itemID)
            if auction.selectedItem == row.itemID then
                auction.selectedItem = nil
                UIDropDownMenu_SetText(auction.itemDropdown, "Выбрать предмет")
            end
            auction:RefreshTable()
            return
        end
        if auction.selectedBoss and auction:IsReserved(auction.selectedBoss, row.itemID) then
            auction:ReserveClickNotice()
            return
        end
        auction.selectedItem = row.itemID
        UIDropDownMenu_SetText(auction.itemDropdown, auction:GetCachedItemName(row.itemID))
        auction:HighlightSelectedRow(row.itemID)
        auction.bidBox:SetFocus()
    end)
    rightClick:SetScript("OnEnter", function()
        if not row.itemID then return end
        GameTooltip:SetOwner(rightClick, auction:GetTooltipAnchor())
        auction:ShowBidsTooltip(row.itemID)
        if row.itemID ~= auction.selectedItem then
            auction:SetRowHoverBackground(row)
        end
    end)
    rightClick:SetScript("OnLeave", function()
        GameTooltip:Hide()
        auction:RestoreRowBackground(row)
    end)
    row.rightClick = rightClick

    self:CreateRowStar(row)   -- звёздочка белого списка (watchlist.lua)

    return row
end

-- Достаёт свободную строку из пула или создаёт новую (CreateRowTemplate), если пул пуст.
function auction:GetRowFromPool()
    if #self.rowPool > 0 then
        return table.remove(self.rowPool, 1)
    end
    return self:CreateRowTemplate()
end

-- Прячет и очищает все активные строки (self.activeRows) и возвращает их в пул для переиспользования.
function auction:ReturnRowsToPool()
    if not self.activeRows then return end
    for _, row in ipairs(self.activeRows) do
        row:Hide()
        row.itemID = nil
        row:SetScript("OnUpdate", nil)
        self:SetRowBackground(row, 0, 0, 0, 0)
        row.itemName:SetText("")
        row.bidsStr:SetText("")
        row.icon:Hide()
        table.insert(self.rowPool, row)
    end
    wipe(self.activeRows)
    self.lastHighlightedRow = nil
end

-- Скрыт ли предмет из таблицы в этой игровой сессии (см. HideItemForSession — не сохраняется между входами).
function auction:IsItemHiddenForSession(bossName, itemID)
    return self.hiddenItems and self.hiddenItems[bossName] and self.hiddenItems[bossName][itemID] == true
end

-- Отмечает предмет как скрытый на текущую сессию (правый клик по строке) — только в памяти, не в SavedVariables.
function auction:HideItemForSession(bossName, itemID)
    if not bossName or not itemID then return end
    self.hiddenItems[bossName] = self.hiddenItems[bossName] or {}
    self.hiddenItems[bossName][itemID] = true
end

-- Возвращает фон строки к нормальному состоянию (зебра-полоска чёт/нечет
-- или подсветка выбранного предмета) — вызывается при уходе курсора со
-- строки (OnLeave), чтобы снять временный hover-цвет.
function auction:RestoreRowBackground(row)
    if not row or not row.bg or not row.index then return end
    local color = self:GetTableRowBaseColor(row)
    self:SetRowBackground(row, color[1], color[2], color[3], color[4])
end

-- Собирает все параметры разметки таблицы (ширины колонок, размеры
-- шрифтов, цвета строк и т.п.) в один стол metrics — считается один раз
-- перед отрисовкой всех строк (RefreshTable), а не заново для каждой.
function auction:GetTableLayoutMetrics()
    local dbTable = self.db.table
    local scrollWidth = self.scrollFrame and self.scrollFrame:GetWidth() or 0
    if scrollWidth < 100 then scrollWidth = 580 end

    local availableWidth = scrollWidth - (self.TABLE_RIGHT_RESERVE or 0)

    local itemWidth = math.floor(availableWidth * (self.TABLE_ITEM_COLUMN_FRACTION or 0.58))
    itemWidth = math.max(180, math.min(itemWidth, availableWidth - 150))
    local rowHeight = dbTable.rowHeight or 20
    local rowGap = self.TABLE_ROW_GAP or 2
    local rowColors = self:GetTableRowColors()

    return {
        dbTable = dbTable,
        rowHeight = rowHeight,
        rowGap = rowGap,
        rowStep = rowHeight + rowGap,
        showIcons = dbTable.showIcons ~= false,
        showTopBids = dbTable.showTopBids or 2,
        evenColor = rowColors.even,
        oddColor = rowColors.odd,
        selectedColor = rowColors.selected,
        hoverColor = rowColors.hover,
        itemFontSize = dbTable.itemFontSize or 12,
        bidFontSize = dbTable.bidFontSize or 12,
        colorMode = dbTable.itemColorMode or "gold",
        availableWidth = availableWidth,
        itemWidth = itemWidth,
    }
end

function auction:GetTableSortLabel(mode)
    return TABLE_SORT_LABELS[mode] or TABLE_SORT_LABELS.list
end

function auction:CycleTableSort()
    local current = self.db.table.sortMode or "list"
    local nextMode = TABLE_SORT_ORDER[1]
    for i, mode in ipairs(TABLE_SORT_ORDER) do
        if mode == current then
            nextMode = TABLE_SORT_ORDER[(i % #TABLE_SORT_ORDER) + 1]
            break
        end
    end
    self.db.table.sortMode = nextMode
    self:SaveSettings()
    if self.RefreshSettings then self:RefreshSettings() end
    self:UpdateTableToolbar()
    self:RequestRefresh()
end

function auction:UpdateTableToolbar()
    local header = self.tableHeader
    if not header then return end
    if self.tableSortButton then
        self.tableSortButton:SetText("Порядок: " .. self:GetTableSortLabel(self.db.table.sortMode or "list"))
    end
    local chips = self.tableFilterChips
    local x = -10
    local usedWidth = 0
    if chips then
        for i = #chips, 1, -1 do
            local chip = chips[i]
            if chip.isActive and chip.isActive() then
                local width = chip:GetWidth() or 0
                chip:ClearAllPoints()
                chip:SetPoint("TOPRIGHT", header, "TOPRIGHT", x, -7)
                chip:Show()
                x = x - width - 4
                usedWidth = usedWidth + width + 4
            else
                chip:Hide()
            end
        end
    end
    -- Постоянная кнопка «★ Мои» теперь часть строки фильтров: ставим её
    -- сразу слева от активных чипов и учитываем её ширину для счётчика.
    if self.watchButton then
        local width = self.watchButton:GetWidth() or 0
        self.watchButton:ClearAllPoints()
        self.watchButton:SetPoint("TOPRIGHT", header, "TOPRIGHT", x, -7)
        x = x - width - 4
        usedWidth = usedWidth + width + 4
    end

    -- Счётчик — в верхней строке слева от чипов. Длинный вариант только если
    -- реально помещается между кнопкой порядка и чипами; иначе короткий/скрыт.
    -- Так он больше не наезжает на подпись «Ставки» в нижней строке.
    local meta = self.tableHeaderMeta
    if meta then
        local stats = self.tableStats
        local sortRight = 10 + (self.tableSortButton and self.tableSortButton:GetWidth() or 0)
        local metaRight = -10 - usedWidth - (usedWidth > 0 and 4 or 0)
        local available = header:GetWidth() + metaRight - sortRight - 8
        meta:ClearAllPoints()
        if stats and available >= 60 then
            local full, short
            if stats.visible == stats.total then
                full = string.format("%d предметов • %d со ставками", stats.total, stats.withBids)
                short = string.format("%d со ставками", stats.withBids)
            else
                full = string.format("%d из %d • %d со ставками", stats.visible, stats.total, stats.withBids)
                short = string.format("%d из %d", stats.visible, stats.total)
            end
            meta:SetText(available >= 190 and full or short)
            local measured = meta:GetStringWidth()
            if type(measured) == "number" and measured > available then meta:SetText("") end
            meta:SetPoint("TOPRIGHT", header, "TOPRIGHT", metaRight, -13)
            meta:Show()
        else
            meta:SetText("")
        end
    end
end

-- Раскладывает подписи неподвижной шапки таблицы по тем же колонкам, что и
-- строки (itemWidth/availableWidth из GetTableLayoutMetrics). Зовётся при
-- изменении размера окна и перед каждой перерисовкой таблицы.
function auction:UpdateTableHeader()
    if not self.tableHeader or not self.tableHeaderItem or not self.tableHeaderBids then return end
    local metrics = self:GetTableLayoutMetrics()
    self.tableHeaderItem:ClearAllPoints()
    self.tableHeaderItem:SetPoint("BOTTOMLEFT", self.tableHeader, "BOTTOMLEFT", 10, 7)
    self.tableHeaderItem:SetJustifyH("LEFT")
    self.tableHeaderBids:ClearAllPoints()
    self.tableHeaderBids:SetPoint("BOTTOMLEFT", self.tableHeader, "BOTTOMLEFT", metrics.itemWidth + 12, 7)
    self.tableHeaderBids:SetWidth(math.max(10, metrics.availableWidth - metrics.itemWidth - 24))
    self.tableHeaderBids:SetJustifyH("LEFT")
    if self.tableHeaderLine then
        self.tableHeaderLine:ClearAllPoints()
        self.tableHeaderLine:SetPoint("BOTTOMLEFT", self.tableHeader, "BOTTOMLEFT", 10, 4)
        self.tableHeaderLine:SetWidth(math.max(10, metrics.availableWidth - 20))
    end
    self:UpdateTableToolbar()
end

-- Заполняет одну строку данными предмета (имя/иконка/цвет/позиция) и
-- ставками (через UpdateBidRowColors косвенно). Возвращает true, если
-- имя/иконка предмета ещё не были в кэше (GetItemInfo вернул nil) — тогда
-- вызывающий код (RefreshRowForItem) планирует повторную отрисовку позже,
-- когда клиент догрузит данные предмета.
function auction:RenderItemRow(row, itemID, index, metrics)
    if not row or not itemID or not metrics then return false end

    local yOffset = -(metrics.rowStep or (metrics.rowHeight + (metrics.rowGap or 0))) * (index - 1)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, yOffset)
    row:SetSize(metrics.availableWidth, metrics.rowHeight)

    row.itemID = itemID
    row.index = index
    row.bidStatus = self:GetMyBidRowState(self.selectedBoss, itemID)
    local rowColor = self:GetTableRowBaseColor(row)
    self:SetRowBackground(row, rowColor[1], rowColor[2], rowColor[3], rowColor[4])

    local itemName, itemIcon = self:GetCachedItemInfo(itemID)
    local hasPendingItemInfo = not itemName
    if not itemName then
        itemName = "Загрузка..."
    end

    row.itemName:SetText(itemName)
    row.itemName:SetFont(GameFontNormal:GetFont(), metrics.itemFontSize)
    row.itemName:ClearAllPoints()

    if metrics.colorMode == "gold" then
        if itemID == self.selectedItem then
            local ac = self.theme.colors.accent
            row.itemName:SetTextColor(ac[1], ac[2], ac[3])
        else
            row.itemName:SetTextColor(0.95, 0.93, 0.86)
        end
    else
        local _, _, quality = GetItemInfo(itemID)
        if quality and ITEM_QUALITY_COLORS[quality] then
            local c = ITEM_QUALITY_COLORS[quality]
            row.itemName:SetTextColor(c.r, c.g, c.b)
        else
            row.itemName:SetTextColor(1, 1, 1)
        end
    end

    local iconSize = math.max(14, math.min(22, metrics.rowHeight - 2))
    local nameStart = metrics.showIcons and (9 + iconSize + 6) or 10
    row.itemName:SetWidth(math.max(40, metrics.itemWidth - nameStart - self.STAR_SPACE))
    if metrics.showIcons and itemIcon then
        row.icon:SetTexture(itemIcon)
        row.icon:SetSize(iconSize, iconSize)
        row.icon:Show()
        row.itemName:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    else
        row.icon:Hide()
        row.itemName:SetPoint("LEFT", row, "LEFT", 10, 0)
    end

    local topText = self:BuildBidsText(self.selectedBoss, itemID, metrics.showTopBids, false)
    row.bidsStr:SetText(topText)

    row.bidsStr:SetFont(GameFontNormal:GetFont(), metrics.bidFontSize)
    self:ApplyReserveMark(row, self.selectedBoss, itemID)
    row.bidsStr:ClearAllPoints()
    row.bidsStr:SetPoint("LEFT", row, "LEFT", metrics.itemWidth + 12, 0)
    row.bidsStr:SetWidth(math.max(10, metrics.availableWidth - metrics.itemWidth - 24))

    row.leftClick:ClearAllPoints()
    row.leftClick:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.leftClick:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", metrics.itemWidth, 0)

    row.rightClick:ClearAllPoints()
    row.rightClick:SetPoint("TOPLEFT", row, "TOPLEFT", metrics.itemWidth, 0)
    row.rightClick:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)

    self:LayoutRowStar(row, metrics.itemWidth)
    self:UpdateRowStar(row)

    row:Show()
    return hasPendingItemInfo
end

-- Ищет уже отрисованную строку (среди self.activeRows) по itemID — без похода в GetRowFromPool.
function auction:FindActiveRowByItemID(itemID)
    if not self.activeRows or not itemID then return nil end
    for _, row in ipairs(self.activeRows) do
        if row.itemID == itemID then
            return row
        end
    end
    return nil
end

-- Точечно перерисовывает ОДНУ строку (если она сейчас видна), не трогая
-- остальную таблицу — быстрее, чем полный RefreshTable, используется
-- после изменения ставок по одному предмету (Handle_BID/Handle_SYNC/
-- ApplyBidChange). Возвращает false, если строка не найдена/не видна —
-- тогда вызывающий код сам должен вызвать RequestRefresh() как фолбэк.
function auction:RefreshRowForItem(itemID)
    if not self.frame or not self.frame:IsShown() then return false end
    if not self.selectedBoss or not itemID then return false end

    local items = self.bosses[self.selectedBoss]
    if not items then return false end

    local row = self:FindActiveRowByItemID(itemID)
    if not row then return false end

    -- Индекс берём у самой строки: RefreshTable раскладывает только видимые
    -- предметы (без скрытых и, при hideNoBids, без пустых), и позиция в полном
    -- списке items с ней не совпадает.
    local index = row.index
    if not index then return false end

    local needsDelayedRefresh = self:RenderItemRow(row, itemID, index, self:GetTableLayoutMetrics())
    if needsDelayedRefresh and not self.itemInfoRefreshTimer then
        self.itemInfoRefreshTimer = self:ScheduleTimer(function()
            self.itemInfoRefreshTimer = nil
            if self.frame and self.frame:IsShown() and self.selectedBoss then
                self:RefreshTable()
            end
        end, 0.5)
    end
    if itemID == self.selectedItem then
        self:UpdateBidStatusDisplay()
    end

    return true
end

-- Показывает тултип с полным списком ставок по предмету (все, не только
-- топ-N из таблицы) — цвет EP игрока красный/зелёный в зависимости от
-- того, хватает ли ему EP на собственную ставку. Вызывается по наведению
-- на правую зону строки (rightClick в CreateRowTemplate).
function auction:ShowBidsTooltip(itemID, bossName)
    local boss = bossName or self.selectedBoss   -- bossName — вкладка «Избранное» (предметы разных боссов)
    if boss and self:IsReserved(boss, itemID) then
        GameTooltip:AddLine("Предмет зарезервирован", 1, 0.5, 0.2)
        GameTooltip:AddLine("Ставки на него закрыты.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
        return
    end
    if boss and self:IsPartlyReserved(boss, itemID) then
        GameTooltip:AddLine("В резерве "..self:GetReserveQty(boss, itemID).." из "..self:GetItemCopies(itemID).." копий", 1, 0.5, 0.2)
        GameTooltip:AddLine("Ставки на остальные копии открыты.", 0.8, 0.8, 0.8)
    end
    local bids = self.sortedBids[boss] and self.sortedBids[boss][itemID] or {}
    if #bids == 0 then
        GameTooltip:SetText("Нет ставок")
        return
    end
    GameTooltip:AddLine("Ставки на предмет", 1, 0.8, 0)
    GameTooltip:AddLine(" ")
    for _, bid in ipairs(bids) do
        local coloredName = self:FormatColoredName(bid.player)
        local ep = self:GetPlayerEP(bid.player, false)
        local epColor = (ep >= bid.amount) and "|cff00ff00" or "|cffff0000"
        local offspecMark = bid.isOffspec and " (O)" or ""
        GameTooltip:AddLine(string.format("%s|r - %s EP%s", coloredName, self:FormatNumber(bid.amount), offspecMark))
        -- Посещаемость за 30 дней (только при доступе к Attendance, у остальных GetAttendancePercentFor вернёт nil)
        local attendancePct = self.GetAttendancePercentFor and self:GetAttendancePercentFor(bid.player)   -- модуль «Посещаемость»
        local attendanceText = attendancePct and string.format("   |cff9fd0ffПосещаемость: %d%%|r", attendancePct) or ""
        GameTooltip:AddLine(string.format("  EP: %s%s|r%s", epColor, self:FormatNumber(ep), attendanceText), 0.8, 0.8, 0.8)
        GameTooltip:AddLine(" ")
    end
    GameTooltip:Show()
end

-- ======================
-- Обновление таблицы (переработано с пулом)
-- ======================
-- Полная перерисовка таблицы предметов текущего босса: возвращает старые
-- строки в пул (ReturnRowsToPool), затем заново раздаёт из пула и
-- заполняет (RenderItemRow) по каждому предмету. Тяжелее RefreshRowForItem,
-- используется при смене босса или когда точечное обновление невозможно.
function auction:RefreshTable()
    if not self.selectedBoss then return end
    local items = self.bosses[self.selectedBoss]
    if not items then
        self:Debug("Ошибка: нет предметов для босса "..tostring(self.selectedBoss))
        self.selectedBoss = nil
        return
    end

    -- === ВАЖНО: возвращаем текущие активные строки в пул ===
    self:ReturnRowsToPool()

    local dbTable = self.db.table
    local metrics = self:GetTableLayoutMetrics()
    local rowHeight = metrics.rowHeight
    local rowGap = metrics.rowGap
    local showIcons = metrics.showIcons
    local showTopBids = metrics.showTopBids
    local evenColor = metrics.evenColor
    local oddColor = metrics.oddColor
    local selectedColor = metrics.selectedColor
    local itemFontSize = metrics.itemFontSize
    local bidFontSize = metrics.bidFontSize
    local colorMode = metrics.colorMode
    local availableWidth = metrics.availableWidth
    local itemWidth = metrics.itemWidth

    local visibleItems = {}
    local hideNoBids = dbTable.hideNoBids == true
    local watchOnly = self:IsWatchlistOnly()   -- только отмеченные ★ (watchlist.lua)
    local hideReserved = dbTable.hideReserved == true
    local hiddenBySession = 0
    local visibleWithBids = 0
    for _, itemID in ipairs(items) do
        local bidsForItem = self.sortedBids[self.selectedBoss] and self.sortedBids[self.selectedBoss][itemID] or {}
        local hasBids = bidsForItem and #bidsForItem > 0
        local hiddenForSession = self:IsItemHiddenForSession(self.selectedBoss, itemID)
        if hiddenForSession then hiddenBySession = hiddenBySession + 1 end
        if not hiddenForSession and (not hideNoBids or hasBids) and (not watchOnly or self:IsWatched(itemID))
           and not (hideReserved and self:IsReserved(self.selectedBoss, itemID)) then
            table.insert(visibleItems, itemID)
            if hasBids then visibleWithBids = visibleWithBids + 1 end
        end
    end
    -- Сортировка (настройка «Порядок предметов»): по умолчанию — как в списке босса.
    local sortMode = dbTable.sortMode
    if sortMode == "name" then
        table.sort(visibleItems, function(a, b)
            local na, nb = self:GetCachedItemInfo(a), self:GetCachedItemInfo(b)
            na, nb = na or ("~"..a), nb or ("~"..b)
            if na == nb then return a < b end
            return na < nb
        end)
    elseif sortMode == "bids" or sortMode == "mine" then
        local sorted = self.sortedBids[self.selectedBoss] or {}
        local order = {}
        for idx, id in ipairs(visibleItems) do order[id] = idx end
        local function weight(id)
            local list = sorted[id]
            if sortMode == "mine" then
                if self:IsWatched(id) then return 2 end
                if (self.myBidCache[self.selectedBoss..":"..id] or 0) > 0 then return 1 end
                return 0
            end
            return (list and #list > 0) and 1 or 0
        end
        table.sort(visibleItems, function(a, b)
            local wa, wb = weight(a), weight(b)
            if wa ~= wb then return wa > wb end
            return order[a] < order[b]
        end)
    end

    self.tableStats = { visible = #visibleItems, total = #items, withBids = visibleWithBids }
    self.content:SetHeight(math.max(1, (rowHeight + rowGap) * #visibleItems))
    self.content:SetWidth(availableWidth)

    -- Заглушка для боссов без заведённых предметов (например, новые боссы,
    -- которым ещё не проставили ID лута) — без неё таблица выглядит как
    -- будто аддон сломался, а не "предметов пока нет".
    if not self.emptyBossText then
        local text = self.content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        text:SetPoint("TOP", self.content, "TOP", 0, -20)
        text:SetTextColor(0.6, 0.6, 0.6)
        text:SetJustifyH("CENTER")
        text:SetJustifyV("TOP")
        self.emptyBossText = text
    end
    self.emptyBossText:SetWidth(availableWidth)
    if #items == 0 then
        self.emptyBossText:SetText("Предметы для этого босса ещё не добавлены")
        self.emptyBossText:Show()
    elseif #visibleItems == 0 then
        -- Пустая таблица после фильтров — объясняем, какой именно фильтр
        -- сработал, чтобы игрок не искал поломку аддона.
        local lines = { "Нет предметов для показа" }
        if watchOnly then
            lines[#lines+1] = "• включён фильтр «★ Мои» — отметьте нужные предметы звёздочкой"
        end
        if hideNoBids then
            lines[#lines+1] = "• скрыты предметы без ставок"
        end
        if hideReserved then
            lines[#lines+1] = "• скрыты зарезервированные предметы"
        end
        if hiddenBySession > 0 then
            lines[#lines+1] = "• скрыто правым кликом в этой сессии: "..hiddenBySession.." (вернутся после перезахода)"
        end
        if watchOnly or hideNoBids or hideReserved then
            lines[#lines+1] = "Измените фильтры в настройках."
        end
        self.emptyBossText:SetText(table.concat(lines, "\n"))
        self.emptyBossText:Show()
    else
        self.emptyBossText:Hide()
    end

    -- Обновляем выпадающий список предметов
    if self.itemDropdown then
        UIDropDownMenu_Refresh(self.itemDropdown)
    end

    local needDelayedRefresh = false

    for i, itemID in ipairs(visibleItems) do
        local row = self:GetRowFromPool()
        local yOffset = -(rowHeight + rowGap) * (i - 1)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, yOffset)
        row:SetSize(availableWidth, rowHeight)
        row.itemID = itemID
        row.index = i
        row.bidStatus = self:GetMyBidRowState(self.selectedBoss, itemID)
        local rowColor = self:GetTableRowBaseColor(row)
        self:SetRowBackground(row, rowColor[1], rowColor[2], rowColor[3], rowColor[4])

        local itemName, itemIcon = self:GetCachedItemInfo(itemID)
        if not itemName then
            if (self.itemInfoRetries or 0) < self.ITEM_INFO_MAX_RETRIES then
                itemName = "Загрузка..."
                needDelayedRefresh = true
            else
                itemName = "item:"..itemID   -- предмет так и не загрузился — не перерисовываем таблицу вечно
            end
        end
        row.itemName:SetText(itemName)
        row.itemName:SetFont(GameFontNormal:GetFont(), itemFontSize)
        row.itemName:ClearAllPoints()

        if colorMode == "gold" then
            if itemID == self.selectedItem then
                local ac = self.theme.colors.accent
                row.itemName:SetTextColor(ac[1], ac[2], ac[3])
            else
                row.itemName:SetTextColor(0.95, 0.93, 0.86)
            end
        else
            local _, _, quality = GetItemInfo(itemID)
            if quality and ITEM_QUALITY_COLORS[quality] then
                local c = ITEM_QUALITY_COLORS[quality]
                row.itemName:SetTextColor(c.r, c.g, c.b)
            else
                row.itemName:SetTextColor(1, 1, 1)
            end
        end

        local iconSize = math.max(14, math.min(22, rowHeight - 2))
        local nameStart = showIcons and (9 + iconSize + 6) or 10
        row.itemName:SetWidth(math.max(40, itemWidth - nameStart - self.STAR_SPACE))
        if showIcons and itemIcon then
            row.icon:SetTexture(itemIcon)
            row.icon:SetSize(iconSize, iconSize)
            row.icon:Show()
            row.itemName:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        else
            row.icon:Hide()
            row.itemName:SetPoint("LEFT", row, "LEFT", 10, 0)
        end

        local topText = self:BuildBidsText(self.selectedBoss, itemID, showTopBids, false)
        row.bidsStr:SetText(topText)
        row.bidsStr:SetFont(GameFontNormal:GetFont(), bidFontSize)
        self:ApplyReserveMark(row, self.selectedBoss, itemID)
        row.bidsStr:ClearAllPoints()
        row.bidsStr:SetPoint("LEFT", row, "LEFT", itemWidth + 12, 0)
        row.bidsStr:SetWidth(math.max(10, availableWidth - itemWidth - 24))

        row.leftClick:ClearAllPoints()
        row.leftClick:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        row.leftClick:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", itemWidth, 0)

        row.rightClick:ClearAllPoints()
        row.rightClick:SetPoint("TOPLEFT", row, "TOPLEFT", itemWidth, 0)
        row.rightClick:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)

        row.itemID = itemID
        row.index = i
        self:LayoutRowStar(row, itemWidth)
        self:UpdateRowStar(row)
        row:Show()
        table.insert(self.activeRows, row)
    end

    self:UpdateTableHeader()
    self:UpdateSelectedItemDisplay()
    self:UpdateScrollFrameSize()

    if not needDelayedRefresh then self.itemInfoRetries = 0 end
    if needDelayedRefresh and not self.itemInfoRefreshTimer then
        -- Если какие-то предметы не загружены, запланируем повторное обновление через 0.5 сек
        -- (не более ITEM_INFO_MAX_RETRIES раз подряд — потом показываем item:ID)
        self.itemInfoRetries = (self.itemInfoRetries or 0) + 1
        self.itemInfoRefreshTimer = self:ScheduleTimer(function()
            self.itemInfoRefreshTimer = nil
            if self.frame and self.frame:IsShown() and self.selectedBoss then
                self:RefreshTable()
            end
        end, 0.5)
    end
end

-- Подсвечивает строку выбранного предмета акцентным цветом, снимая подсветку со всех остальных строк.
function auction:HighlightSelectedRow(selectedItemID)
    if not self.activeRows then return end
    local selectedColor = self:GetTableRowColors().selected

    -- Снимаем подсветку со ВСЕХ остальных строк, а не только с lastHighlightedRow.
    -- Полный RefreshTable/возврат строк в пул обнуляет lastHighlightedRow, но
    -- выбранную строку при этом красит заново; после этого выбор другого
    -- предмета оставлял старую строку акцентной до первого наведения на неё.
    for _, row in ipairs(self.activeRows) do
        if row.itemID ~= selectedItemID then
            self:RestoreRowBackground(row)
        end
    end

    -- Находим новую строку
    local newRow
    for i, row in ipairs(self.activeRows) do
        if row.itemID == selectedItemID then
            newRow = row
            break
        end
    end

    if newRow then
        self:SetRowBackground(newRow, selectedColor[1], selectedColor[2], selectedColor[3], selectedColor[4])
        self.lastHighlightedRow = newRow
    else
        self.lastHighlightedRow = nil
    end
    -- В «светлом» режиме имя выбранного предмета становится акцентным,
    -- остальные возвращаются к нейтральному цвету (без перерисовки всей таблицы).
    if (self.db.table.itemColorMode or "gold") == "gold" then
        local accent = self.theme.colors.accent
        for _, row in ipairs(self.activeRows) do
            if row.itemName then
                if row.itemID == selectedItemID then
                    row.itemName:SetTextColor(accent[1], accent[2], accent[3])
                else
                    row.itemName:SetTextColor(0.95, 0.93, 0.86)
                end
            end
        end
    end
    -- Подпись выбранного предмета в блоке «Ставка» (левая панель).
    self:UpdateSelectedItemDisplay()
end

-- Заглушка (историческая) — раньше принудительно чинила кликабельность кнопок, сейчас не нужна, оставлена как no-op на случай, если что-то её ещё вызывает.
function auction:ForceClickable()
    -- больше не нужно, кнопки уже есть
end

-- ======================
-- Локальные функции ставок
-- ======================
-- Обработка клика по кнопке ставки: валидирует сумму (не ниже MIN_BID,
-- не выше GetMaxBidAmount по актуальному EP — сначала форсит ForceEPUpdate,
-- чтобы не свериться с устаревшим кэшем), затем либо сразу спрашивает
-- подтверждение (если confirmBid включён в настройках), либо сразу шлёт
-- через SendBidAfterConfirm.
function auction:SendBidLocal()
    if not self.selectedBoss or not self.selectedItem then return end
    local amount = tonumber(self.bidBox:GetText())
    local isOffspec = self.offspecCheckbox and self.offspecCheckbox:GetChecked() or false
    self:PlaceBid(self.selectedBoss, self.selectedItem, amount, isOffspec)
end

-- Общая точка ставки: проверки (блок, резерв, минимум, максимум по ЕП), подтверждение и
-- отправка. Её зовут и основная таблица (SendBidLocal), и вкладка «Избранное»
-- (favorites.lua), где предметы разных боссов, поэтому босс и предмет передаются явно.
-- onSent необязателен: что сделать после отправки (по умолчанию очищается поле ставки
-- в левой панели).
function auction:PlaceBid(bossName, itemID, amount, isOffspec, onSent)
    if self.bidsLocked then return end
    if not bossName or not itemID then return end
    if not amount or amount < 0 then return end
    if amount > 0 and self:IsReserved(bossName, itemID) then
        self:ReserveClickNotice()
        return
    end
    if amount ~= 0 and amount < self.MIN_BID then
        print("|cff00ff00[EPBA]|r Минимальная ставка — "..self.MIN_BID.." EP (0 = отмена ставки)")
        return
    end
    self:ForceEPUpdate(function(success, currentEP)
        if not success then
            print("|cffff0000[EPBA]|r Не удалось получить ваш ЕП (EPGP-аддон не найден или не отвечает) — ставка не отправлена")
            return
        end
        local maxBid = self:GetMaxBidAmount(isOffspec)
        if amount > maxBid then
            local modeText = isOffspec and " (офф-спек)" or ""
            print(string.format("|cffff0000[EPBA]|r Недостаточно EP%s для ставки! Максимум: %s EP", modeText, self:FormatNumber(maxBid)))
            return
        end
        if self:ShouldConfirmBid(amount, currentEP) then
            StaticPopupDialogs["EPBA_CONFIRM_BID"] = {
                text = "Подтвердите ставку\nПредмет: "..self:GetCachedItemName(itemID, bossName).."\nСумма: "..amount.." EP" .. (isOffspec and "\n(Офф-спек, максимум: "..self:FormatNumber(maxBid).." EP)" or ""),
                button1 = "Да", button2 = "Нет",
                OnAccept = function() auction:SendBidAfterConfirm(amount, currentEP, isOffspec, bossName, itemID, onSent) end,
                timeout = 0, whileDead = true, hideOnEscape = true,
            }
            StaticPopup_Show("EPBA_CONFIRM_BID")
        else
            self:SendBidAfterConfirm(amount, currentEP, isOffspec, bossName, itemID, onSent)
        end
    end)
end

-- Фактическая отправка ставки после (не)обязательного подтверждения:
-- если я сам ЛМ — применяю локально (ApplyBidChange) без похода в сеть,
-- иначе шлю BID лутеру (SendToLootMaster). bossName/itemID по умолчанию — выбранные
-- в основной таблице; onSent — что сделать после отправки (по умолчанию очистить поле ставки).
function auction:SendBidAfterConfirm(amount, currentEP, isOffspec, bossName, itemID, onSent)
    bossName = bossName or auction.selectedBoss
    itemID = itemID or auction.selectedItem
    local playerName = UnitName("player")
    if auction:IsLootMaster() then
        auction:ApplyBidChange(bossName, itemID, playerName, amount, isOffspec)
    else
        local offspecStr = isOffspec and "true" or "false"
        auction:SendToLootMaster("BID;"..bossName..";"..itemID..";"..playerName..";"..amount..";"..offspecStr)
    end
    if onSent then onSent() else auction.bidBox:SetText("") end
end

-- "Очистить таблицу", ПКМ — только текущий выбранный босс (после подтверждающего StaticPopup в обработчике кнопки).
-- bossName необязателен: по умолчанию берётся выбранный босс. Посещаемость
-- (Attendance) здесь не пишется: килл записывают вручную на вкладке Attendance.
function auction:EndAuctionLocal(bossName)
    bossName = bossName or self.selectedBoss
    if not bossName then return end
    self:ClearBossLocal(bossName)
    self:RequestRefresh()
    self:RefreshSignupButtons()
    self:RequestSaveData()
end

-- Общая часть очистки одного босса (без Refresh/Save — вызывающий сам решает, когда их дергать)
function auction:ClearBossLocal(bossName)
    self.bids[bossName] = {}
    self:ResetOutbidNotified(bossName)   -- после очистки новое перебитие снова должно уведомить
    self.signups = self.signups or {}
    self.signups[bossName] = nil
    if self.bosses[bossName] then
        for _, itemID in ipairs(self.bosses[bossName]) do
            self:UpdateSortedBids(bossName, itemID)
            self:UpdateBidCaches(bossName, itemID)
        end
    end
end

-- "Очистить таблицу", ЛКМ — сразу все боссы (после подтверждающего StaticPopup в обработчике кнопки).
-- Посещаемость (Attendance) здесь не пишется.
function auction:EndAuctionAllLocal()
    for bossName in pairs(self.bosses) do
        self:ClearBossLocal(bossName)
    end
    self:RequestRefresh()
    self:RefreshSignupButtons()
    self:RequestSaveData()
end

-- Нужно ли подтверждение ставки: confirmBid + порог (general.confirmThreshold):
-- 0 — всегда; число — только ставки не меньше N ЕП; -1 — только если ставка
-- больше половины моего ЕП.
function auction:ShouldConfirmBid(amount, currentEP)
    local g = self.db.general
    if not g.confirmBid or not amount or amount <= 0 then return false end
    local th = tonumber(g.confirmThreshold) or 0
    if th == 0 then return true end
    if th < 0 then return amount * 2 > (tonumber(currentEP) or 0) end
    return amount >= th
end

-- Текст ставок для строки таблицы: топ-N в формате «сумма - ник | сумма - ник»;
-- colorByEP — красить имя красным, если у игрока не хватает ЕП на свою ставку.
-- Собственная ставка показывается как «сумма - Вы» цветом её состояния:
-- зелёным — лидируете, оранжевым — перебита. Если включено «Всегда показывать
-- мою ставку» и она не вошла в топ-N, в конец добавляется «сумма - Вы (#место)».
function auction:BuildBidsText(bossName, itemID, showTopBids, colorByEP)
    local bidsForItem = self.sortedBids[bossName] and self.sortedBids[bossName][itemID] or {}
    if not bidsForItem[1] then return "|cff707070—|r" end
    local parts = {}
    local me = UnitName("player")
    local topAmount = bidsForItem[1] and bidsForItem[1].amount or 0
    -- ASCII-разделитель: символ средней точки (U+00B7) в шрифте строки ставок обрывал отрисовку
    -- после первой ставки. Цветовая разметка и остальной вид — как раньше.
    local BID_SEP = " | "
    for j = 1, showTopBids do
        local bid = bidsForItem[j]
        if bid then
            local lowEP = colorByEP and (self:GetPlayerEP(bid.player, false) or 0) < bid.amount
            local amountText = self:FormatNumber(bid.amount)..(bid.isOffspec and " (O)" or "")
            if bid.player == me then
                local ownColor = lowEP and "|cffff0000" or (bid.amount >= topAmount and BID_LEADING_HEX or BID_OUTBID_HEX)
                parts[#parts + 1] = ownColor..amountText.." - Вы|r"
            elseif lowEP then
                parts[#parts + 1] = "|cffff0000"..amountText.." - "..bid.player.."|r"
            elseif j > 1 then
                parts[#parts + 1] = "|cff8a8a8a"..amountText.." - "..bid.player.."|r"
            else
                parts[#parts + 1] = amountText.." - "..self:FormatColoredName(bid.player).."|r"
            end
        end
    end
    local shown = math.min(showTopBids, #bidsForItem)
    local extra = #bidsForItem - shown
    if self.db.table.alwaysShowMyBid then
        for idx = showTopBids + 1, #bidsForItem do
            local bid = bidsForItem[idx]
            if bid.player == me then
                local lowEP = colorByEP and (self:GetPlayerEP(me, false) or 0) < bid.amount
                local amountText = self:FormatNumber(bid.amount)..(bid.isOffspec and " (O)" or "")
                local ownColor = lowEP and "|cffff0000" or BID_OUTBID_HEX
                parts[#parts + 1] = ownColor..amountText.." - Вы (#"..idx..")|r"
                extra = extra - 1
                break
            end
        end
    end
    if extra > 0 then
        parts[#parts + 1] = "|cff8a8a8a+"..extra.."|r"
    end
    return table.concat(parts, BID_SEP)
end

-- Перестраивает текст топ-ставок (row.bidsStr) во всех видимых строках по
-- self.db.table.showTopBids — красит имя красным, если у игрока сейчас
-- не хватает EP на собственную ставку. Вызывается при любом изменении EP
-- (своего или чужого), не только ставок.
function auction:UpdateBidRowColors()
    if self.HomeRefreshSoon then self:HomeRefreshSoon() end
    if not self.activeRows or not self.selectedBoss then return end
    local showTopBids = self.db.table.showTopBids or 2
    for i, row in ipairs(self.activeRows) do
        local itemID = row.itemID
        local topText = self:BuildBidsText(self.selectedBoss, itemID, showTopBids, true)
        if row.bidsStr then row.bidsStr:SetText(topText) end
    end
end

-- Единая точка применения изменения ставки К ДАННЫМ (добавить/обновить/
-- удалить при amount==0) — вызывается и когда ставлю я сам (если я ЛМ,
-- из SendBidAfterConfirm), и как общий код для отражения результата.
-- В отличие от Handle_BID (comm.lua) не парсит сетевое сообщение и не
-- шлёт BIDOK — просто меняет self.bids и запускает синхронизацию
-- (QueueSync), если я ЛМ.
function auction:ApplyBidChange(bossName, itemID, playerName, amount, isOffspec)
    if not bossName or not itemID or not playerName then
        return
    end

    self.bids[bossName] = self.bids[bossName] or {}
    self.bids[bossName][itemID] = self.bids[bossName][itemID] or {}

    local bids = self.bids[bossName][itemID]
    local existingBidIndex = nil

    for i, bid in ipairs(bids) do
        if bid.player == playerName then
            existingBidIndex = i
            break
        end
    end

    if amount == 0 then
        if existingBidIndex then
            table.remove(bids, existingBidIndex)
        end
    elseif existingBidIndex then
        bids[existingBidIndex].amount = amount
        bids[existingBidIndex].isOffspec = isOffspec and true or false
    else
        table.insert(bids, {
            player = playerName,
            amount = amount,
            isOffspec = isOffspec and true or false,
        })
    end

    self:UpdateSortedBids(bossName, itemID)
    self:UpdateBidCaches(bossName, itemID)
    self:CheckIfOutbid(bossName, itemID)
    if bossName == self.selectedBoss then
        if not self:RefreshRowForItem(itemID) then
            self:RequestRefresh()
        end
    end
    self:FavoritesBidsChanged(bossName, itemID)   -- вкладка «Избранное» (favorites.lua)
    self:RequestSaveData()

    if self:IsLootMaster() then
        self:QueueSync(bossName, itemID)
    end
end

-- ======================
-- Окно "Что нового?"
-- ======================
-- Возвращает ВСЕ версии из auction.changelog, что не новее текущей
-- (self.version) — то есть полный журнал изменений целиком, а не только
-- новые с прошлого входа. Так игрок, пропустивший несколько обновлений
-- (или у кого SavedVariables повреждены/сброшены), всё равно видит
-- историю, а не пустое окно.
function auction:GetChangelogVersions()
    local versions = {}
    for v in pairs(self.changelog or {}) do
        -- Показываем полный журнал изменений, а не только изменения после
        -- последней сохранённой версии: игрок может пропустить несколько
        -- обновлений и должен увидеть все заметки.
        if self:CompareVersions(self.version, v) >= 0 then
            table.insert(versions, v)
        end
    end
    -- Сортировка от новой версии к старой — в окне "Что нового?" свежие
    -- изменения должны быть сверху.
    table.sort(versions, function(a, b) return self:CompareVersions(a, b) > 0 end)
    return versions
end

-- Строит (лениво, один раз — self.whatsNewFrame) и показывает окно
-- "Что нового?": заголовок, текущая версия, прокручиваемый список
-- изменений (GetChangelogVersions) и кнопка "Понятно". Вызывается через
-- ScheduleTimer из events.lua при обнаружении новой версии после входа.
-- manual = true — открыто вручную (кнопка "Меню" -> "Что нового", /epba new): показываем
-- список и тогда, когда новой версии нет (автоматический показ — только если
-- events.lua выставил pendingWhatsNew).
function auction:ShowWhatsNewWindow(manual)
    local lastSeen = self.pendingWhatsNew
    self.pendingWhatsNew = nil
    if not lastSeen and not manual then return end

    local versions = self:GetChangelogVersions()
    if #versions == 0 then return end

    local c = self.theme.colors
    local WHATSNEW_W, WHATSNEW_H = 820, 540
    local WHATSNEW_LEFT, WHATSNEW_RIGHT = 16, 14
    if not self.whatsNewFrame then
        local frame = CreateFrame("Frame", "EPBossAuctionWhatsNewFrame", UIParent)
        -- Широкое окно: длинные строки changelog читаются без частых переносов,
        -- а полоса прокрутки стоит у самого края (раньше справа оставалось 34 px).
        frame:SetSize(WHATSNEW_W, WHATSNEW_H)
        frame:SetPoint("CENTER")
        self:SetupWindow(frame)
        self:SkinPanel(frame)
        self:AddWindowBrandLogo(frame)
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -16)
        title:SetText("Что нового в EPBossAuction")
        title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
        frame.title = title

        local versionText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        versionText:SetPoint("TOP", title, "BOTTOM", 0, -4)
        frame.versionText = versionText

        local scrollFrame = CreateFrame("ScrollFrame", "EPBossAuctionWhatsNewScroll", frame, "UIPanelScrollFrameTemplate")
        scrollFrame:SetPoint("TOPLEFT", WHATSNEW_LEFT, -60)
        scrollFrame:SetPoint("BOTTOMRIGHT", -WHATSNEW_RIGHT, 50)

        local scrollBar = _G[scrollFrame:GetName() .. "ScrollBar"]
        if scrollBar then
            self:SkinScrollBar(scrollBar)
        end

        local body = CreateFrame("Frame", nil, scrollFrame)
        body:SetSize(WHATSNEW_W - WHATSNEW_LEFT - WHATSNEW_RIGHT - (self.SCROLLBAR_GUTTER or 12), 1) -- запас под полосу прокрутки
        scrollFrame:SetScrollChild(body)
        frame.body = body
        frame.textBlocks = {}   -- пул FontString: по одному на блок текста

        local closeButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        closeButton:SetSize(120, 24)
        closeButton:SetPoint("BOTTOM", 0, 16)
        closeButton:SetText("Понятно")
        self:SkinButton(closeButton)
        closeButton:SetScript("OnClick", function() frame:Hide() end)

        self.whatsNewFrame = frame
    end

    local frame = self.whatsNewFrame
    frame.versionText:SetText("Версия "..self.version)

    -- Текст собираем несколькими FontString-блоками: клиент обрезает слишком
    -- длинный текст одного FontString (из-за этого список обрывался примерно
    -- на 4.1.0). BuildChangelogTextChunks режет строки по границам на куски
    -- до CHANGELOG_CHUNK_BYTES байт, каждый показываем своим блоком.
    local chunks = self:BuildChangelogTextChunks(versions)
    local body = frame.body
    local blocks = frame.textBlocks
    local y = 0
    for i, chunk in ipairs(chunks) do
        local block = blocks[i]
        if not block then
            block = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            block:SetNonSpaceWrap(false)
            block:SetJustifyH("LEFT")
            block:SetJustifyV("TOP")
            block:SetSpacing(4)
            blocks[i] = block
        end
        block:ClearAllPoints()
        block:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
        block:SetWidth(body:GetWidth() - 4)
        block:SetText(chunk)
        block:Show()
        local blockHeight = block:GetStringHeight() or 0
        y = y - blockHeight - 4
    end
    for i = #chunks + 1, #blocks do
        blocks[i]:Hide()
        blocks[i]:SetText("")
    end
    body:SetHeight(math.max(1, -y + 6))

    frame:Show()
end

-- Подпись в выпадающем списке босса: имя выбранного босса или подсказка.
-- Зовётся при выборе, при восстановлении сохранённого босса (events.lua)
-- и когда ЛМ подтягивает данные (comm.lua).
function auction:UpdateBossDropdownText()
    if not self.bossDropdown then return end
    UIDropDownMenu_SetText(self.bossDropdown, self.selectedBoss or "Выбрать босса")
    self:UpdateSelectedItemDisplay()
    self:UpdateHeaderStatus()
end

-- Подпись выбранного предмета над полем ставки. Показывает имя предмета
-- светлым цветом (чтобы не сливалось с акцентным заголовком блока) или
-- подсказку, если предмет ещё не выбран. Ширина 148 и высота 28 — максимум
-- две строки, чтобы длинное имя не сдвигало поле ставки.
function auction:UpdateSelectedItemDisplay()
    local text = self.selectedItemText
    if not text then return end
    if not self.selectedBoss then
        text:SetText("Сначала выберите босса")
        text:SetTextColor(0.6, 0.6, 0.6)
    elseif self.selectedItem then
        text:SetText(self:GetCachedItemName(self.selectedItem))
        text:SetTextColor(1, 1, 1, 1)
    else
        text:SetText("Кликните предмет в таблице")
        text:SetTextColor(0.6, 0.6, 0.6)
    end
    self:UpdateBidStatusDisplay()
end

-- Статус своей ставки под названием выбранного предмета. Смотрит на полный
-- список ставок (sortedBids), поэтому работает, даже если своя ставка не
-- попала в топ-N таблицы или скрыта фильтром. Две строки фиксированной высоты
-- (см. bidStatusText в CreateUI): главная — состояние, вторая — сумма/лидер.
function auction:UpdateBidStatusDisplay()
    local text = self.bidStatusText
    if not text then return end
    if not self.selectedBoss or not self.selectedItem then
        text:SetText("")
        return
    end
    local bids = self.sortedBids[self.selectedBoss] and self.sortedBids[self.selectedBoss][self.selectedItem] or {}
    if #bids == 0 then
        text:SetText("|cff999999Ставок пока нет|r")
        return
    end
    local topAmount = bids[1].amount
    local me = UnitName("player")
    local myBid
    for _, bid in ipairs(bids) do
        if bid.player == me then
            myBid = bid.amount
            break
        end
    end
    if not myBid then
        text:SetText("|cffaaaaaaВы ещё не ставили|r\n|cff888888Лидер: "..self:FormatNumber(topAmount).."|r")
    elseif myBid >= topAmount then
        text:SetText(BID_LEADING_HEX.."Вы лидируете|r\n|cffaaaaaaВаша ставка: "..self:FormatNumber(myBid).."|r")
    else
        text:SetText(BID_OUTBID_HEX.."Вас перебили|r\n|cffaaaaaaЛидер: "..self:FormatNumber(topAmount).."|r")
    end
end
