local auction = EPBossAuction

-- ============================================================
-- farewell.lua — окно «Итоги пути» (последняя номерная версия, 4.0.0)
-- ============================================================
-- Окно из трёх этапов (вкладки и кнопки «Назад»/«Дальше»):
--   1) 0.1.0 — скриншот самой первой версии (media/v010.tga);
--   2) 1.4   — реплика окна первой версии, попавшей на GitHub: собрана из
--              рамок и шаблонов Blizzard по коду первого коммита, картинки не нужно;
--   3) 4.0.0 — к чему пришли (+ кнопка «Открыть главное окно»).
-- Под этапами всегда виден блок благодарностей.
--
-- Когда показывается:
--   * один раз тем, кто ОБНОВИЛСЯ до 4.0.0 и выше (events.lua выставляет
--     auction.pendingFarewell; флаг EPBossAuctionDB.farewellSeen ставится при закрытии).
--     Новичкам окно само не открывается, они видят справку. «Что нового?» в этот
--     раз показывается сразу после закрытия окна итогов (auction.whatsNewAfterFarewell);
--   * вручную: «Меню» -> «Итоги пути» и /epba farewell.
--
-- Тексты, список благодарностей и подписи этапов правятся в таблицах ниже —
-- в коде окна ничего менять не нужно.
-- ============================================================

-- Скриншот 0.1.0: TGA 512x256, 32 бита, без сжатия. Сама картинка занимает
-- левые 467x256 (остальное прозрачное: стороны текстуры должны быть степенью двойки).
auction.FAREWELL_TEXTURE = "Interface\\AddOns\\EPBossAuction\\media\\v010.tga"
auction.FAREWELL_TEXTURE_FILE_W = 512
auction.FAREWELL_TEXTURE_IMAGE_W = 467
auction.FAREWELL_TEXTURE_IMAGE_H = 256

-- Этапы: tab — подпись вкладки, title — заголовок страницы, text — подпись/описание.
auction.FAREWELL_STAGES = {
    {
        tab = "0.1.0 — старт",
        title = "0.1.0 — с чего всё началось",
        text = "Один файл, три кнопки и поле для ставки. Так выглядел EPBossAuction в самом начале.",
    },
    {
        tab = "1.4 — GitHub",
        title = "1.4 — первая версия на GitHub (19 марта 2026)",
        text = "«Ruining System ставки EP»: таблица «Топ 2 ставки», блокировка ставок и кнопки «Очистить таблицу», «В чат» и «Запросить». Это окно собрано заново из кода первого коммита.",
    },
    {
        tab = "4.0.0 — финал",
        title = "4.0.0 — к чему пришли",
        text = table.concat({
            "Из одного окна с тремя кнопками выросло больше 25 файлов:",
            "",
            "  •  таблица ставок на предметы боссов, резерв предметов, ставки на офф-спек",
            "  •  явка на босса и Attendance — посещаемость с синхронизацией между офицерами",
            "  •  окно выдачи добычи для Loot Master со списанием ЕП",
            "  •  статистика выдач, BiS-списки, избранное и список «Мои»",
            "  •  тёмная тема и настройки на трёх страницах",
            "  •  поддержка клиента Пандарии (5.4.8)",
            "",
            "4.0.0 — последняя номерная версия для клиента 3.3.5.(от меня)",
        }, "\n"),
    },
}

-- Отдельные благодарности. note — необязательная пометка, показывается в скобках.
auction.FAREWELL_THANKS = {
    { name = "Сэднес" },
    { name = "Микелина" },
    { name = "Maksender" },
    { name = "Гарынн" },
    { name = "Ловкость" },
    { name = "Erednash" },
    { name = "Rinegan" },
}

-- Общая благодарность под списком.
auction.FAREWELL_THANKS_ALL = "И всем, кто делал ставки, находил ошибки и рейдил с аддоном, — спасибо!"

-- ======================
-- Реплика окна 1.4
-- ======================
-- Размеры и якоря — из ui.lua первого коммита (окно 640x450). Дальше всё уменьшается
-- через SetScale. Сверху лежит «щит» (Frame с EnableMouse): клики по реплике
-- ничего не делают, а выпадающим спискам не нужны обработчики.
local REPLICA_W, REPLICA_H, REPLICA_SCALE = 640, 450, 0.58

local REPLICA_ROWS = {
    { "Королевский скипетр Теренаса II", "Игрок1 (850)  Игрок2 (720)" },
    { "Падение Небес, крис вечной лжи", "Игрок3 (640)  Игрок1 (500)" },
    { "Клятвохранитель, алебарда предводителя следопытов", "Игрок2 (410)" },
}

function auction:BuildFarewellReplica(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(REPLICA_W, REPLICA_H)
    r:SetPoint("TOP", 0, -28)
    r:SetScale(REPLICA_SCALE)
    r:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 8, right = 8, top = 8, bottom = 8 },
    })
    r:SetBackdropColor(0, 0, 0, 1)

    local title = r:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -12)
    title:SetText("Ruining System ставки EP")

    local close = CreateFrame("Button", nil, r, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -5, -5)

    local bossDD = CreateFrame("Frame", "EPBossAuctionFarewellDemoBoss", r, "UIDropDownMenuTemplate")
    bossDD:SetPoint("TOPLEFT", 16, -40)
    UIDropDownMenu_SetWidth(bossDD, 200)
    UIDropDownMenu_SetText(bossDD, "Выбрать босса")

    local lock = CreateFrame("CheckButton", "EPBossAuctionFarewellDemoLock", r, "UICheckButtonTemplate")
    lock:SetPoint("LEFT", bossDD, "RIGHT", 10, 0)
    lock:SetSize(25, 25)
    local lockText = lock:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lockText:SetPoint("LEFT", lock, "RIGHT", 2, 0)
    lockText:SetText("Блокировка ставок")

    local header = CreateFrame("Frame", nil, r)
    header:SetSize(580, 22)
    header:SetPoint("TOPLEFT", 16, -80)
    local headerItem = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    headerItem:SetPoint("TOPLEFT", 10, 0)
    headerItem:SetText("Предмет")
    local headerBids = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    headerBids:SetPoint("TOPLEFT", 300, 0)
    headerBids:SetText("Топ 2 ставки")

    local bg = CreateFrame("Frame", nil, r)
    bg:SetPoint("TOPLEFT", 16, -102)
    bg:SetPoint("BOTTOMRIGHT", -30, 80)
    bg:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    bg:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
    bg:SetBackdropBorderColor(0, 0, 0, 1)

    for i, row in ipairs(REPLICA_ROWS) do
        local y = -6 - (i - 1) * 26
        local icon = bg:CreateTexture(nil, "ARTWORK")
        icon:SetSize(20, 20)
        icon:SetPoint("TOPLEFT", 6, y)
        icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        local name = bg:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        name:SetPoint("TOPLEFT", 32, y - 3)
        name:SetWidth(260)
        name:SetHeight(16)
        name:SetJustifyH("LEFT")
        name:SetText(row[1])
        local bids = bg:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        bids:SetPoint("TOPLEFT", 300, y - 3)
        bids:SetJustifyH("LEFT")
        bids:SetText(row[2])
    end

    local itemDD = CreateFrame("Frame", "EPBossAuctionFarewellDemoItem", r, "UIDropDownMenuTemplate")
    itemDD:SetPoint("BOTTOMLEFT", 16, 40)
    UIDropDownMenu_SetWidth(itemDD, 220)
    UIDropDownMenu_SetText(itemDD, "Выбрать предмет")

    local edit = CreateFrame("EditBox", "EPBossAuctionFarewellDemoEdit", r, "InputBoxTemplate")
    edit:SetSize(100, 25)
    edit:SetPoint("LEFT", itemDD, "RIGHT", 10, 0)
    edit:SetAutoFocus(false)
    edit:SetText("850")

    local ep = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ep:SetPoint("TOPLEFT", edit, "BOTTOMLEFT", 0, -5)
    ep:SetText("Ваш ЕП: 1000")

    local bidBtn = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    bidBtn:SetSize(140, 25)
    bidBtn:SetPoint("LEFT", edit, "RIGHT", 10, 0)
    bidBtn:SetText("Сделать ставку")

    local endBtn = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    endBtn:SetSize(140, 25)
    endBtn:SetPoint("LEFT", edit, "RIGHT", 10, -30)
    endBtn:SetText("Очистить таблицу")

    local chatBtn = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    chatBtn:SetSize(70, 25)
    chatBtn:SetPoint("LEFT", endBtn, "RIGHT", 10, 0)
    chatBtn:SetText("В чат")

    local reqBtn = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    reqBtn:SetSize(70, 25)
    reqBtn:SetPoint("LEFT", bidBtn, "RIGHT", 10, 0)
    reqBtn:SetText("Запросить")

    -- «Щит»: ловит клики, чтобы реплика была только картинкой.
    local shield = CreateFrame("Frame", nil, r)
    shield:SetAllPoints(r)
    shield:SetFrameLevel(r:GetFrameLevel() + 30)
    shield:EnableMouse(true)

    return r
end

-- ======================
-- Окно
-- ======================

local WINDOW_W, WINDOW_H = 680, 590
local PAGE_W, PAGE_H = 648, 330

-- Подсветка выбранной вкладки (SkinButton красит кнопку только по Enter/Leave,
-- поэтому состояние «выбрана» перекрашиваем вручную, в том числе после OnLeave).
function auction:FarewellStyleTab(tab, selected)
    local c = self.theme.colors
    tab._farewellSelected = selected
    if selected then
        tab:SetBackdropColor(c.buttonHover[1], c.buttonHover[2], c.buttonHover[3], c.buttonHover[4])
        tab:SetBackdropBorderColor(c.accent[1], c.accent[2], c.accent[3], c.accent[4])
    else
        tab:SetBackdropColor(c.button[1], c.button[2], c.button[3], c.button[4])
        tab:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
    end
end

function auction:FarewellSelectStage(index)
    local f = self.farewellFrame
    if not f then return end
    index = math.max(1, math.min(#f.pages, index))
    f.stage = index
    for i, page in ipairs(f.pages) do
        if i == index then page:Show() else page:Hide() end
    end
    for i, tab in ipairs(f.tabs) do
        self:FarewellStyleTab(tab, i == index)
    end
    if index <= 1 then f.prevBtn:Disable() else f.prevBtn:Enable() end
    if index >= #f.pages then f.nextBtn:Disable() else f.nextBtn:Enable() end
end

-- Текст блока благодарностей: имена через разделитель, у кого есть note — со скобками.
function auction:FarewellThanksLine()
    local parts = {}
    for _, t in ipairs(self.FAREWELL_THANKS or {}) do
        local s = t.name or "?"
        if t.note and t.note ~= "" then s = s.." ("..t.note..")" end
        table.insert(parts, s)
    end
    return table.concat(parts, "   •   ")
end

function auction:BuildFarewellWindow()
    local c = self.theme.colors
    local frame = CreateFrame("Frame", "EPBossAuctionFarewellFrame", UIParent)
    frame:SetSize(WINDOW_W, WINDOW_H)
    frame:SetPoint("CENTER")
    self:SetupWindow(frame)
    self:SkinPanel(frame)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    tinsert(UISpecialFrames, "EPBossAuctionFarewellFrame")   -- закрытие по Esc

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -14)
    title:SetText("EPBossAuction — итоги пути")
    title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])

    local sub = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    sub:SetPoint("TOP", title, "BOTTOM", 0, -4)
    sub:SetText("От версии 0.1.0 до 4.0.0")

    frame.pages = {}
    frame.tabs = {}

    -- Вкладки
    local stages = self.FAREWELL_STAGES
    local tabW, gap = 150, 8
    local totalW = #stages * tabW + (#stages - 1) * gap
    for i, stage in ipairs(stages) do
        local tab = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        tab:SetSize(tabW, 24)
        tab:SetPoint("TOPLEFT", (WINDOW_W - totalW) / 2 + (i - 1) * (tabW + gap), -62)
        tab:SetText(stage.tab)
        self:SkinButton(tab)
        tab:HookScript("OnLeave", function(btn)
            if btn._farewellSelected then self:FarewellStyleTab(btn, true) end
        end)
        tab:SetScript("OnClick", function() self:FarewellSelectStage(i) end)
        frame.tabs[i] = tab

        -- Страница: заголовок сверху, содержимое ниже
        local page = CreateFrame("Frame", nil, frame)
        page:SetSize(PAGE_W, PAGE_H)
        page:SetPoint("TOPLEFT", 16, -96)
        page:Hide()
        local heading = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        heading:SetPoint("TOP", 0, 0)
        heading:SetText(stage.title)
        frame.pages[i] = page
    end

    -- Страница 1: скриншот 0.1.0 с тонкой рамкой
    do
        local page = frame.pages[1]
        local imgW, imgH = self.FAREWELL_TEXTURE_IMAGE_W, self.FAREWELL_TEXTURE_IMAGE_H
        local border = CreateFrame("Frame", nil, page)
        border:SetSize(imgW + 4, imgH + 4)
        border:SetPoint("TOP", 0, -28)
        border:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        border:SetBackdropColor(0, 0, 0, 1)
        border:SetBackdropBorderColor(c.accent[1], c.accent[2], c.accent[3], 1)
        local tex = border:CreateTexture(nil, "ARTWORK")
        tex:SetSize(imgW, imgH)
        tex:SetPoint("CENTER")
        tex:SetTexture(self.FAREWELL_TEXTURE)
        tex:SetTexCoord(0, imgW / self.FAREWELL_TEXTURE_FILE_W, 0, 1)
        local cap = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        cap:SetPoint("TOP", border, "BOTTOM", 0, -8)
        cap:SetWidth(PAGE_W - 40)
        cap:SetJustifyH("CENTER")
        cap:SetSpacing(2)
        cap:SetText(stages[1].text)
    end

    -- Страница 2: реплика окна 1.4
    do
        local page = frame.pages[2]
        local replica = self:BuildFarewellReplica(page)
        local cap = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        cap:SetPoint("TOP", page, "TOP", 0, -28 - REPLICA_H * REPLICA_SCALE - 8)
        cap:SetWidth(PAGE_W - 40)
        cap:SetJustifyH("CENTER")
        cap:SetSpacing(2)
        cap:SetText(stages[2].text)
        page.replica = replica
    end

    -- Страница 3: итоги и кнопка главного окна
    do
        local page = frame.pages[3]
        local body = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        body:SetPoint("TOPLEFT", 24, -36)
        body:SetWidth(PAGE_W - 48)
        body:SetJustifyH("LEFT")
        body:SetJustifyV("TOP")
        body:SetSpacing(4)
        body:SetText(stages[3].text)
        local openBtn = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
        openBtn:SetSize(220, 24)
        openBtn:SetPoint("BOTTOM", 0, 6)
        openBtn:SetText("Открыть главное окно")
        self:SkinButton(openBtn)
        openBtn:SetScript("OnClick", function()
            if auction.frame and not auction.frame:IsShown() then
                auction.frame:Show()
                if auction.ForceEPUpdate then auction:ForceEPUpdate() end
            end
        end)
    end

    -- Благодарности: видны на всех этапах
    local thanks = CreateFrame("Frame", nil, frame)
    thanks:SetSize(PAGE_W, 100)
    thanks:SetPoint("BOTTOMLEFT", 16, 56)
    thanks:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    thanks:SetBackdropColor(c.inputBg[1], c.inputBg[2], c.inputBg[3], c.inputBg[4])
    thanks:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
    local thanksTitle = thanks:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    thanksTitle:SetPoint("TOPLEFT", 12, -10)
    thanksTitle:SetText("Отдельное спасибо")
    thanksTitle:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    local names = thanks:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    names:SetPoint("TOPLEFT", 12, -30)
    names:SetWidth(PAGE_W - 24)
    names:SetJustifyH("LEFT")
    names:SetJustifyV("TOP")
    names:SetSpacing(3)
    names:SetText(self:FarewellThanksLine())
    local all = thanks:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    all:SetPoint("BOTTOMLEFT", 12, 10)
    all:SetWidth(PAGE_W - 24)
    all:SetJustifyH("LEFT")
    all:SetText(self.FAREWELL_THANKS_ALL or "")
    frame.thanksNames = names

    -- Кнопки внизу
    local prev = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    prev:SetSize(110, 24)
    prev:SetPoint("BOTTOMLEFT", 16, 16)
    prev:SetText("Назад")
    self:SkinButton(prev)
    prev:SetScript("OnClick", function() self:FarewellSelectStage((frame.stage or 1) - 1) end)
    frame.prevBtn = prev

    local nextBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    nextBtn:SetSize(110, 24)
    nextBtn:SetPoint("BOTTOMRIGHT", -16, 16)
    nextBtn:SetText("Дальше")
    self:SkinButton(nextBtn)
    nextBtn:SetScript("OnClick", function() self:FarewellSelectStage((frame.stage or 1) + 1) end)
    frame.nextBtn = nextBtn

    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    closeBtn:SetSize(120, 24)
    closeBtn:SetPoint("BOTTOM", 0, 16)
    closeBtn:SetText("Закрыть")
    self:SkinButton(closeBtn)
    closeBtn:SetScript("OnClick", function() frame:Hide() end)

    -- После закрытия: запоминаем, что окно показывали, и (если это автопоказ
    -- после обновления) открываем «Что нового?», которое мы придержали.
    frame:SetScript("OnHide", function()
        local db = auction:GetDB()
        if db then db.farewellSeen = true end
        if auction.whatsNewAfterFarewell then
            auction.whatsNewAfterFarewell = false
            auction:ScheduleTimer(function() auction:ShowWhatsNewWindow() end, 0.3)
        end
    end)

    self.farewellFrame = frame
    return frame
end

-- Показывает окно с первого этапа.
function auction:ShowFarewellWindow()
    local frame = self.farewellFrame or self:BuildFarewellWindow()
    self:FarewellSelectStage(1)
    frame:Show()
end
