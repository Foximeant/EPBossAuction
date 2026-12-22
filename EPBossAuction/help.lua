local auction = EPBossAuction

-- ============================================================
-- help.lua — «Справка и настройка» (интерактивный онбординг)
-- ============================================================
-- Новое окно вместо простых текстовых страниц:
--   * боковое меню разделов (Start, Главная, Ставки, Избранное..., Настройка,
--     Лут-мастер, Офицерам, Помощь) — доступные разделы зависят от прав;
--   * содержимое — визуальные карточки, шаги с номерами и короткие списки;
--   * раздел «Настройка» содержит живые быстрые настройки (форма/палитра,
--     масштаб, блокировка, миникарта, уведомления, звук, таблица). Значения
--     пишутся в auction.db и сразу применяются как в options.lua; полные
--     настройки открываются кнопкой «Открыть все настройки».
-- Открывается: «Меню» -> «Справка», /epba help; новым пользователям —
-- автоматически один раз после входа (events.lua, ShowHelpWindow(true)).
-- ============================================================

local H = "|cffffd200"
local R = "|r"

local WINDOW_W, WINDOW_H = 900, 610
local SIDEBAR_X, SIDEBAR_TOP, SIDEBAR_BOTTOM = 16, -58, 56
local SIDEBAR_W = 214
local CONTENT_X = 242
local CONTENT_RIGHT = 16
local CONTENT_TOP = -58
local CONTENT_BOTTOM = 56
local CONTENT_W = WINDOW_W - CONTENT_X - CONTENT_RIGHT   -- 642
local PAGE_W = CONTENT_W - 12                            -- 630: единый резерв под полосу прокрутки и зазор

local PAGE_DEFS = {
    { key = "start",    label = "С чего начать" },
    { key = "home",     label = "Главная" },
    { key = "bids",     label = "Ставки" },
    { key = "more",     label = "Избранное и явка" },
    { key = "settings", label = "Настройка" },
    { key = "lm",       label = "Лут-мастер", access = "lm" },
    { key = "officers", label = "Офицерам", access = "officer" },
    { key = "help",     label = "Если что-то не так" },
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

local function NewLayout(content)
    return { content = content, y = -14, width = PAGE_W }
end

local function AddTitle(L, titleText, subtitle)
    local title = L.content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", L.content, "TOPLEFT", 16, L.y)
    title:SetWidth(L.width - 32)
    title:SetJustifyH("LEFT")
    title:SetTextColor(auction.theme.colors.accent[1], auction.theme.colors.accent[2], auction.theme.colors.accent[3])
    title:SetText(titleText)
    L.y = L.y - title:GetStringHeight() - 4
    if subtitle and subtitle ~= "" then
        local sub = L.content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        sub:SetPoint("TOPLEFT", L.content, "TOPLEFT", 16, L.y)
        sub:SetWidth(L.width - 32)
        sub:SetJustifyH("LEFT")
        sub:SetText(subtitle)
        L.y = L.y - sub:GetStringHeight() - 4
    end
    L.y = L.y - 8
end

local function AddHeading(L, text)
    L.y = L.y - 8
    local fs = L.content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", L.content, "TOPLEFT", 16, L.y)
    fs:SetWidth(L.width - 32)
    fs:SetJustifyH("LEFT")
    fs:SetTextColor(auction.theme.colors.accent[1], auction.theme.colors.accent[2], auction.theme.colors.accent[3])
    fs:SetText(text)
    L.y = L.y - fs:GetStringHeight() - 6
    return fs
end

local function AddParagraph(L, text, opts)
    opts = opts or {}
    local x = opts.x or 16
    local width = opts.width or (L.width - 32)
    local fs = L.content:CreateFontString(nil, "OVERLAY", opts.font or "GameFontHighlight")
    fs:SetPoint("TOPLEFT", L.content, "TOPLEFT", x, L.y)
    fs:SetWidth(width)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetSpacing(3)
    fs:SetNonSpaceWrap(false)
    fs:SetText(text)
    L.y = L.y - fs:GetStringHeight() - (opts.gap or 8)
    return fs
end

local function AddCard(L, opts)
    local c = auction.theme.colors
    local x = opts.x or 16
    local width = opts.width or (L.width - 32)
    local top = L.y
    local card = CreateFrame("Frame", nil, L.content)
    card:SetPoint("TOPLEFT", L.content, "TOPLEFT", x, top)
    card:SetWidth(width)
    Backdrop(card, opts.bg or c.inputBg, opts.border or c.border)

    local pad = opts.pad or 12
    local curY = -pad
    if opts.title and opts.title ~= "" then
        local title = card:CreateFontString(nil, "OVERLAY", opts.titleFont or "GameFontNormal")
        title:SetPoint("TOPLEFT", card, "TOPLEFT", pad, curY)
        title:SetWidth(width - pad * 2)
        title:SetJustifyH("LEFT")
        title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
        title:SetText(opts.title)
        curY = curY - title:GetStringHeight() - ((opts.text and opts.text ~= "") and 3 or 0)
    end
    local body
    if opts.text and opts.text ~= "" then
        body = card:CreateFontString(nil, "OVERLAY", opts.font or "GameFontHighlight")
        body:SetPoint("TOPLEFT", card, "TOPLEFT", pad, curY)
        body:SetWidth(width - pad * 2)
        body:SetJustifyH("LEFT")
        body:SetJustifyV("TOP")
        body:SetSpacing(3)
        body:SetNonSpaceWrap(false)
        body:SetText(opts.text)
        curY = curY - body:GetStringHeight()
    end
    local height = opts.height or (-curY + pad)
    card:SetHeight(height)
    L.y = top - height - (opts.gap or 10)
    return card, body
end

local function AddStep(L, number, titleText, text)
    local c = auction.theme.colors
    local x, width = 16, L.width - 32
    local top = L.y
    local card = CreateFrame("Frame", nil, L.content)
    card:SetPoint("TOPLEFT", L.content, "TOPLEFT", x, top)
    card:SetWidth(width)
    Backdrop(card, c.inputBg, c.border)

    local badge = CreateFrame("Frame", nil, card)
    badge:SetSize(28, 28)
    badge:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -10)
    Backdrop(badge, c.button, c.accent)
    local numberText = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    numberText:SetPoint("CENTER", badge, "CENTER", 0, 0)
    numberText:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    numberText:SetText(tostring(number))

    local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", card, "TOPLEFT", 48, -9)
    title:SetWidth(width - 60)
    title:SetJustifyH("LEFT")
    title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    title:SetText(titleText)

    local body = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    body:SetPoint("TOPLEFT", card, "TOPLEFT", 48, -9 - title:GetStringHeight() - 2)
    body:SetWidth(width - 60)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    body:SetSpacing(2)
    body:SetNonSpaceWrap(false)
    body:SetText(text)

    local h = 10 + math.max(28, title:GetStringHeight() + 2 + body:GetStringHeight()) + 10
    card:SetHeight(h)
    L.y = top - h - 8
    return card
end

local function AttachTip(widget, titleText, text)
    if not text then return end
    widget:HookScript("OnEnter", function(w)
        GameTooltip:SetOwner(w, "ANCHOR_RIGHT")
        GameTooltip:AddLine(titleText)
        GameTooltip:AddLine(text, 0.5, 1, 0.5, true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- ======================
-- Быстрые настройки (раздел «Настройка»)
-- ======================

local function MakeQuickCheck(parent, width, x, y, labelText, get, set, tip)
    local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    box:SetSize(20, 20)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    box:SetHitRectInsets(0, -(width - 24), 0, 0)

    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", box, "RIGHT", 6, 0)
    label:SetWidth(width - 28)
    label:SetJustifyH("LEFT")
    label:SetText(labelText)

    auction:SkinCheckbox(box)
    box:HookScript("OnClick", function(b)
        local state = b:GetChecked() and true or false
        auction.uiHelpers.SetCheckboxChecked(b, state)
        set(state)
    end)
    AttachTip(box, labelText, tip)
    return box
end

local function MakeQuickDropdown(parent, name, x, y, width, labelText, items, get, set, fallback)
    local Hlp = auction.uiHelpers
    local caption = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    caption:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 4)
    caption:SetWidth(84)
    caption:SetJustifyH("LEFT")
    caption:SetText(labelText)

    local function CurrentText()
        local value = get()
        for _, item in ipairs(items) do
            if item.value == value then return item.text end
        end
        return fallback or "—"
    end

    local dropdown = Hlp.MakeDropdown(parent, name, width - 84 - 50, x + 84, y, CurrentText())
    UIDropDownMenu_Initialize(dropdown, function()
        Hlp.LockDropdownHeight(dropdown)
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
    Hlp.LockDropdownHeight(dropdown)
    auction:SkinDropdown(dropdown)
    return dropdown, function() UIDropDownMenu_SetText(dropdown, CurrentText()) end
end

-- ======================
-- Страницы
-- ======================

local function BuildStartPage(L)
    AddTitle(L, "С чего начать", "Коротко о том, как работает EPBA и что нажать для первой ставки.")
    AddParagraph(L, "EPBA — таблица ставок ЕП на лут рейда. Игроки ставят ЕП на предметы, а лут-мастер (ЛМ) видит все ставки и выдаёт добычу. Ваш ЕП берётся из EPGP-аддона.")
    AddHeading(L, "Первая ставка — три шага")
    AddStep(L, 1, "Выберите босса", "На вкладке «Ставки» слева нажмите «Босс: …»: сначала выберите подземелье, затем босса. Предметы босса появятся в таблице справа.")
    AddStep(L, 2, "Выберите предмет", "Кликните по названию предмета в таблице. Строка подсветится, а название и статус вашей ставки появятся слева.")
    AddStep(L, 3, "Сделайте ставку", "Введите сумму в поле «Сумма ставки» и нажмите «Сделать ставку» (или Enter в поле). Сумма больше максимальной станет красной.")
    AddCard(L, { title = "Где что находится", text =
        "• Слева от окна — кнопки-вкладки: «Главная», «Ставки», «Избранные предметы», «Настройки» и другие. Их набор зависит от установленных модулей и ваших прав.\n" ..
        "• В шапке — логотип EPBA (клик всегда открывает «Ставки»), кнопка «Меню» и крестик закрытия. Логотип в других окнах аддона тоже ведёт на «Ставки».\n" ..
        "• Внизу слева — «Обновить таблицу»; «Блок» и «Очистить таблицу» видны только ЛМ.\n" ..
        "• Внизу справа — светлый уголок со стрелками: за него окно растягивается мышью." })
    AddParagraph(L, "Подсказка: справка всегда доступна в «Меню» -> «Справка» или командой " .. H .. "/epba help" .. R .. ".", { gap = 14 })
end

local function BuildHomePage(L)
    AddTitle(L, "Главная", "Личный дашборд: персонаж, ваши ставки, разделы и статистика рейда.")
    AddCard(L, { title = "Окно персонажа", text = "Слева — ваша 3D-модель в текущей экипировке, имя цветом класса и специализация. Модель обновляется при возврате на вкладку." })
    AddCard(L, { title = "Карточки сводки", text =
        "• «Ваш ЕП» — сколько ЕП у вас сейчас и какова максимальная ставка.\n" ..
        "• «Активные ставки» — сколько всего ваших ставок и сколько из них вы лидируете / перебито.\n" ..
        "• «Избранное» — сколько предметов отмечено звёздочкой.\n" ..
        "• На широком окне добавляются карточки «Лидируете» и «Перебиты», а сетка карточек растягивается на всю ширину." })
    AddCard(L, { title = "Мои ставки", text = "Список всех ваших ставок по всем боссам. Сначала идут перебитые. Нажмите на строку — откроется нужный босс и предмет на вкладке «Ставки», курсор встанет в поле суммы. Ширина списка подстраивается под окно." })
    AddCard(L, { title = "Разделы и статистика рейда", text = "Когда окно широкое, справа появляется сайдбар: плитки всех доступных вкладок (Ставки, Избранное, Посещения, Статистика, Прочее — набор зависит от модулей и прав) и краткая статистика журнала выдач: выдано предметов, потрачено ЕП, массовые начисления. На узком окне сайдбар скрыт, а вкладки остаются слева." })
    AddCard(L, { title = "Главная открывается первой", text = "После входа в игру и после /reload. Если перейти на другую вкладку, закрыть и снова открыть окно, выбранная вкладка сохранится; после перезахода опять откроется «Главная»." })
end

local function BuildBidsPage(L)
    AddTitle(L, "Ставки", "Выбор предмета, сумма, статусы и всё, что видно в таблице.")
    AddParagraph(L, "Ставка делается на вкладке «Ставки»: выберите босса, затем предмет в таблице и сумму.")
    AddCard(L, { title = "Статусы вашей ставки", text =
        "|cff6bf58cВы лидируете|r — ваша ставка лучшая на этот предмет.\n" ..
        "|cffff7857Вас перебили|r — кто-то поставил больше.\n" ..
        "«Вы ещё не ставили» — вашей ставки на предмет пока нет.\n" ..
        "«Ставок пока нет» — на предмет ещё никто не ставил." })
    AddHeading(L, "Правила")
    AddCard(L, { text =
        "• Минимальная ставка — " .. auction.MIN_BID .. " ЕП. Сумма " .. H .. "0" .. R .. " снимает вашу ставку.\n" ..
        "• Максимальная ставка — ваш ЕП; для офф-спека — " .. math.floor(auction.OFFSPEC_MULTIPLIER * 100 + 0.5) .. "% от ЕП.\n" ..
        "• Сумма больше максимальной станет красной — аддон её не отправит.\n" ..
        "• Зарезервированные предметы закрыты для ставок.\n" ..
        "• Если ЛМ включил «Блок», новые ставки не принимаются." })
    AddHeading(L, "Что ещё видно в таблице")
    AddCard(L, { text =
        "• В колонке «Ставки» — лучшие ставки на предмет. Ваша подписана «Вы»: зелёная — вы лидируете, оранжевая — вас перебили.\n" ..
        "• Если ваша ставка не попала в топ, включите «Всегда показывать мою ставку» в настройках.\n" ..
        "• Наведите на строку — появится подсказка со всеми ставками.\n" ..
        "• Звёздочка справа от названия добавляет предмет в избранное.\n" ..
        "• Shift+ЛКМ по строке — вставить ссылку на предмет в чат, Ctrl+ЛКМ — примерить его." })
    AddHeading(L, "Кнопки слева")
    AddCard(L, { text =
        "• «Босс: …» — выбрать подземелье, затем босса.\n" ..
        "• «Сумма ставки» и «Сделать ставку» — ваша ставка. Enter в поле тоже отправляет её.\n" ..
        "• «Офф-спек» — ставка на предмет не для основной специализации.\n" ..
        "• «Обновить таблицу» — запросить у ЛМ свежие данные; самому ЛМ не нужна.\n" ..
        "• «Блок» и «Очистить таблицу» — только у ЛМ. ЛКМ по «Очистить таблицу» сбрасывает все боссы, ПКМ — только выбранного." })
end

local function BuildMorePage(L)
    AddTitle(L, "Избранное, явка и миникарта", "Дополнительные возможности, которые помогают не потерять нужный лут.")
    AddCard(L, { title = "Избранные предметы", text = "Звёздочка справа от названия отмечает предмет. Кнопка «★ Мои» в строке фильтров над таблицей оставляет в таблице только отмеченные. Вкладка «Избранные предметы» собирает всё отмеченное со всех боссов: там можно поставить, изменить или снять ставку." })
    AddCard(L, { title = "Явка на босса", text = "В блоке «Явка» нажмите «Хочу бить» или «Хочу отдохнуть». В скобках — сколько игроков выбрали этот вариант. Явка очищается вместе со ставками." })
    AddCard(L, { title = "Кнопка у миникарты", text = "ЛКМ — открыть или закрыть окно, ПКМ — настройки. Кнопку можно перетащить по краю миникарты; её показ выключается в настройках." })
    AddCard(L, { title = "«Обновить таблицу»", text = "Кнопка внизу слева запрашивает у ЛМ актуальные ставки и явку. Если таблица пустая или данные устарели — нажмите её." })
end

local function BuildLMPage(L)
    AddTitle(L, "Лут-мастер", "Окно добычи и массовое начисление — коротко для ЛМ.")
    AddParagraph(L, "Раздел виден ЛМ и офицерам. Когда вы ЛМ и открываете добычу в рейде, рядом с обычным окном добычи появляется окно EPBA.")
    AddCard(L, { title = "Под каждым предметом", text = "Топ ставок: имя слева, ЕП игрока и сумма справа. Клик по строке выбирает победителя — она получает акцентную подложку и галочку (по умолчанию — первый по ставке; у двух копий одного предмета — разные игроки). Пометка «вне лута» — игрок далеко или не в рейде, выдать ему нельзя. Короткий бейдж справа показывает статус: «Ожидает выбора», «Выдача…», «Ждёт списания», «Готово» или «Резерв»." })
    AddCard(L, { title = "Кнопки", text =
        "• «Выдать» — отдать предмет выбранному игроку.\n" ..
        "• «Себе (без ЕП)» — взять предмет себе без списания ЕП: строка сразу пропадает из окна и не переходит к следующему боссу.\n" ..
        "• После выдачи кнопки выдачи исчезают, и главным становится «Списать N ЕП». По умолчанию списывается ставка победителя; сумму в поле можно поправить. ЕП списывается с мейна игрока. Полностью завершённые предметы сворачиваются в компактную строку." })
    AddCard(L, { title = "Босс и массовое начисление", text =
        "«Босс» определяется по выпавшим предметам; если ошиблось — выберите вручную.\n" ..
        "«ЕП за босса» подставляется из таблицы в «Настройки» -> «Loot Master» -> «ЕП за боссов» -> «Настроить» (смотреть может любой, менять значения — только ЛМ). Кнопки x1, x1.25 и x2 начисляют рейду эту сумму с коэффициентом; причина — имя босса.\n" ..
        "Эти инструменты теперь в сворачиваемом блоке «Инструменты ЛМ» вверху окна. «Создать снимок» в блоке «Посещаемость» записывает состав рейда на боссе в Attendance. Повторное начисление за того же босса переспросит." })
    AddCard(L, { title = "Важно", text = "Окно не закроется само, пока есть выданные, но не списанные предметы. Если выдача не прошла (нет места в сумке, игрок далеко), появится красная пометка — повторите. Проверить без записи в игру и в EPGP: /epbaloot test." })
end

local function BuildOfficersPage(L)
    AddTitle(L, "Офицерам", "Attendance, Резерв и Статистика — отдельные модули.")
    AddParagraph(L, "Вкладки доступны тем, кто может редактировать офицерскую заметку гильдии. Какие модули установлены, показывает /epba modules.")
    AddCard(L, { title = "Attendance", text = "История посещаемости рейдов. Сверху — сводные карточки за период и вкладки «Игроки» (рейтинг с полосой посещаемости), «Боссы» (карточки; клик открывает игроков по боссу), «Дни» (лента рейдовых дней) и «История» (матрица по датам; ПКМ по дате — удалить запись). Килл записывается вручную через «Записать килл» (нужно быть в рейде). Есть периоды, фильтр по боссу, учёт по мейнам, отчёт для копирования и синхронизация между офицерами." })
    AddCard(L, { title = "Резерв", text = "Для предметов, проданных заранее покупателям не из гильдии. Сверху — четыре карточки-сводки и вкладки «Босс» и «Все резервы» с числом активных резервов; в режиме «Все резервы» строки сгруппированы по боссам. Выберите босса и кликните по предмету: резерв включается/выключается. Зарезервированное закрыто для ставок у всего рейда; список в рейд рассылает ЛМ." })
    AddCard(L, { title = "Статистика", text = "Кто что получил и сколько ЕП потрачено. Сверху — четыре карточки-сводки за выбранный период, вкладки «Игроки», «Выдачи», «Боссы» и выпадающий список периода; при фильтре по боссу рядом появляется кнопка «×» для его сброса. Есть учёт по мейнам и текст отчёта. Данные берутся из журнала выдач: его пишет окно добычи на клиенте ЛМ (кнопки «Выдать» и «Списать ЕП», «Начислить рейду»). «*» — есть выдачи без списания ЕП." })
end

local function BuildHelpPage(L)
    AddTitle(L, "Если что-то не так", "Диагностика, команды и куда написать о проблеме.")
    AddCard(L, { title = "Диагностика", text = "Откройте «Меню» -> «Нашли баг?» -> «Полная диагностика» (или команда /epba diag). Окно собирает всё, что нужно разработчику, чтобы не переспрашивать." })
    AddCard(L, { title = "Что внутри диагностики", text =
        "• «Сводка» — версия, клиент, ваша роль (ЛМ/офицер), группа, EPGP, число ставок.\n" ..
        "• «Проверки» — автоматическая проверка аддона и сохранённых данных; «ВНИМАНИЕ» и «ОШИБКА» — то, на что стоит обратить внимание.\n" ..
        "• «Лог» и «Сеть» — что аддон делал и какие сообщения слал/получал; есть фильтр по тексту.\n" ..
        "• «Ошибки» — ошибки Lua со стеком; сохраняются и после выхода из игры.\n" ..
        "• «Рейд» — кнопка «Опросить рейд»: версии аддона, кого считают ЛМ, совпадают ли ставки.\n" ..
        "• «Отчёт» — всё важное одним текстом." })
    AddCard(L, { title = "Что отправить разработчику", text = "Откройте вкладку «Отчёт», нажмите «Выделить всё», затем Ctrl+C и вставьте текст в сообщение о баге (GitHub или Discord) с описанием, что вы делали. Если проблема повторяется — сначала нажмите «Очистить», воспроизведите её и только потом копируйте отчёт: в нём будет только нужное." })
    AddCard(L, { title = "Команды", text =
        H .. "/epba" .. R .. " — открыть или закрыть главное окно.\n" ..
        H .. "/epba help" .. R .. " — эта справка (то же: «Меню» -> «Справка»).\n" ..
        H .. "/epba new" .. R .. " — что нового: список изменений по версиям.\n" ..
        H .. "/epba bug" .. R .. " — контакты для сообщений об ошибках и предложений.\n" ..
        H .. "/epba diag" .. R .. " — диагностика (сводка, проверки, журнал, сеть, ошибки, опрос рейда).\n" ..
        H .. "/epbaoptions" .. R .. " — настройки (шестерёнка слева; то же: «Меню» -> «Настройки»).\n" ..
        H .. "/epbaloot" .. R .. " — окно добычи (только для ЛМ; «/epbaloot test» — проверка без записи).\n\n" ..
        "Нашли ошибку или чего-то не хватает? Откройте «Меню» -> «Нашли баг?»: там ссылка на GitHub, контакт в Discord и кнопка «Полная диагностика»." })
end

local function BuildSettingsPage(L)
    local c = auction.theme.colors
    local Hlp = auction.uiHelpers
    local refresh = {}

    local function ApplyQuick()
        auction:ApplySettings()
        auction:SaveSettings()
        if auction.RefreshSettings then auction:RefreshSettings() end
    end

    local function QuickCheck(parent, width, x, y, labelText, get, set, tip)
        local box = MakeQuickCheck(parent, width, x, y, labelText, get, set, tip)
        Hlp.SetCheckboxChecked(box, get())
        refresh[#refresh + 1] = function() Hlp.SetCheckboxChecked(box, get()) end
        return box
    end

    AddTitle(L, "Настройка", "Быстрая настройка прямо здесь — плюс обзор всех разделов настроек.")
    AddParagraph(L, "Меняйте параметры ниже: они сохраняются сразу. Форма и цвета применятся после перезагрузки интерфейса. Полный список настроек — по кнопке внизу.")

    local quick = AddCard(L, { title = "Быстрая настройка", height = 212 })

    local function AfterShapeChange()
        auction:SaveSettings()
        if auction.RefreshSettings then auction:RefreshSettings() end
        StaticPopup_Show("EPBA_RELOAD_THEME")
    end

    local shapeItems = {
        { value = "round", text = "Скруглённая" },
        { value = "square", text = "Квадратная" },
    }
    local _, refreshShape = MakeQuickDropdown(quick, "EPBAHelpQuickShape", 14, -36, 282, "Форма:", shapeItems,
        function() return auction.db.general.shape or "round" end,
        function(value)
            if auction.db.general.shape == value then return end
            auction.db.general.shape = value
            AfterShapeChange()
        end, "Скруглённая")
    refresh[#refresh + 1] = refreshShape

    local paletteItems = {}
    for _, key in ipairs(auction.PALETTE_ORDER) do
        paletteItems[#paletteItems + 1] = { value = key, text = auction.PALETTE_LABELS[key] }
    end
    local _, refreshPalette = MakeQuickDropdown(quick, "EPBAHelpQuickPalette", 14, -66, 282, "Цвета:", paletteItems,
        function() return auction.db.general.palette or "dark" end,
        function(value)
            if auction.db.general.palette == value then return end
            auction.db.general.palette = value
            AfterShapeChange()
        end, "Тёмная")
    refresh[#refresh + 1] = refreshPalette

    -- Масштаб: две кнопки и процент между ними.
    local scaleCaption = quick:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    scaleCaption:SetPoint("TOPLEFT", quick, "TOPLEFT", 14, -100)
    scaleCaption:SetWidth(84)
    scaleCaption:SetJustifyH("LEFT")
    scaleCaption:SetText("Масштаб:")
    local function MakeScaleButton(text, x)
        local b = CreateFrame("Button", nil, quick)
        b:SetSize(24, 22)
        b:SetPoint("TOPLEFT", quick, "TOPLEFT", x, -96)
        b:SetText(text)
        b:SetNormalFontObject(GameFontNormal)
        auction:SkinButton(b)
        return b
    end
    local minus = MakeScaleButton("-", 98)
    local scaleText = quick:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    scaleText:SetPoint("LEFT", minus, "RIGHT", 8, 0)
    scaleText:SetWidth(48)
    scaleText:SetJustifyH("CENTER")
    local plus = MakeScaleButton("+", 210)
    plus:ClearAllPoints()
    plus:SetPoint("LEFT", scaleText, "RIGHT", 4, 0)

    local function UpdateScaleText()
        local scale = tonumber(auction.db.window.scale) or 1
        scaleText:SetText(math.floor(scale * 100 + 0.5) .. "%")
    end
    local function ChangeScale(delta)
        local scale = tonumber(auction.db.window.scale) or 1
        scale = math.max(auction.minScale or 0.7, math.min(auction.maxScale or 1.5, scale + delta))
        auction.db.window.scale = math.floor(scale * 100 + 0.5) / 100
        ApplyQuick()
        UpdateScaleText()
    end
    minus:SetScript("OnClick", function() ChangeScale(-0.05) end)
    plus:SetScript("OnClick", function() ChangeScale(0.05) end)
    UpdateScaleText()
    refresh[#refresh + 1] = UpdateScaleText

    QuickCheck(quick, 282, 14, -126, "Закрепить окно",
        function() return auction.db.window.locked == true end,
        function(state) auction.db.window.locked = state; ApplyQuick() end,
        "Заблокированное окно нельзя перетаскивать и менять его размер.")

    QuickCheck(quick, 282, 14, -150, "Прятать окно в бою",
        function() return auction.db.window.hideInCombat == true end,
        function(state) auction.db.window.hideInCombat = state; ApplyQuick() end,
        "Окно будет скрываться, пока персонаж в бою.")

    QuickCheck(quick, 282, 14, -174, "Кнопка у миникарты",
        function() return auction.db.minimap.show ~= false end,
        function(state) auction.db.minimap.show = state; ApplyQuick() end,
        "Показывать кнопку EPBA у края миникарты.")

    local notifyItems = {
        { value = "screen", text = "Текст на экране" },
        { value = "chat",   text = "В чат" },
        { value = "both",   text = "Экран и чат" },
        { value = "none",   text = "Только звук" },
    }
    local _, refreshNotify = MakeQuickDropdown(quick, "EPBAHelpQuickOutbid", 306, -36, 276, "Перебили:", notifyItems,
        function() return auction.db.general.outbidNotify or "screen" end,
        function(value) auction.db.general.outbidNotify = value; ApplyQuick() end, "Текст на экране")
    refresh[#refresh + 1] = refreshNotify

    QuickCheck(quick, 276, 306, -69, "Звук при перебитии",
        function() return auction.db.general.soundEnabled ~= false end,
        function(state) auction.db.general.soundEnabled = state; ApplyQuick() end,
        "Проигрывать звук, когда вашу ставку перебили.")

    QuickCheck(quick, 276, 306, -93, "Показывать значки предметов",
        function() return auction.db.table.showIcons ~= false end,
        function(state) auction.db.table.showIcons = state; ApplyQuick() end)

    QuickCheck(quick, 276, 306, -117, "Скрывать предметы без ставок",
        function() return auction.db.table.hideNoBids == true end,
        function(state) auction.db.table.hideNoBids = state; ApplyQuick() end)

    QuickCheck(quick, 276, 306, -141, "Всегда показывать мою ставку",
        function() return auction.db.table.alwaysShowMyBid == true end,
        function(state) auction.db.table.alwaysShowMyBid = state; ApplyQuick() end,
        "Показывать вашу ставку в строке, даже если она не вошла в топ.")

    QuickCheck(quick, 276, 306, -165, "Спрашивать подтверждение ставки",
        function() return auction.db.general.confirmBid == true end,
        function(state) auction.db.general.confirmBid = state; ApplyQuick() end,
        "Перед отправкой ставки показывать окно подтверждения.")

    AddParagraph(L, "Изменения сохраняются сразу. Форма и цвета применяются после /reload.", { font = "GameFontDisable", gap = 8 })

    local allButton = Hlp.MakeButton(auction, L.content, "Открыть все настройки", 210, 16, L.y, function()
        if auction.helpFrame then auction.helpFrame:Hide() end
        auction:OpenOptions()
    end)
    L.y = L.y - 30

    AddHeading(L, "Какие ещё есть настройки")
    AddCard(L, { text =
        H .. "Окно" .. R .. " — масштаб и прозрачность, блокировка, форма и палитра, миникарта.\n" ..
        H .. "Таблица" .. R .. " — размер строк и шрифта, сортировка, скрытие предметов без ставок и резерва, значки, подсказки, «Мои предметы».\n" ..
        H .. "Ставки и уведомления" .. R .. " — подтверждение ставки, автоблокировка, уведомления о перебитии и звук, сообщения аддона, рейд-варн.\n" ..
        H .. "Loot Master" .. R .. " — окно выдачи, массовое начисление, игнорируемые предметы, списание, «ЕП за боссов»." })
    AddCard(L, { title = "Режим разработчика", text = "Галочка рядом с «Режим отладки» внизу настроек. Нужна для тестового сервера без гильдии и EPGP: аддон считает вас лутмастером и офицером, открывает офицерские вкладки, а ЕП берёт из виртуальной таблицы (по 10 000 у каждого игрока). На время режима также подставляются псевдоставки, явка, история посещаемости и журнал статистики; при выключении возвращаются настоящие данные. Списания и массовые начисления меняют только виртуальные значения в памяти. Включается сразу, без /reload; сеть и гильдейский чат не имитируются." })
    AddParagraph(L, "Полный список настроек — во вкладке с шестерёнкой слева от окна (или в «Меню» -> «Настройки»). Все изменения сохраняются автоматически; ставки и избранное настройки не затрагивают.", { gap = 12 })

    return function()
        for _, fn in ipairs(refresh) do fn() end
    end
end

local PAGE_BUILDERS = {
    start = BuildStartPage,
    home = BuildHomePage,
    bids = BuildBidsPage,
    more = BuildMorePage,
    settings = BuildSettingsPage,
    lm = BuildLMPage,
    officers = BuildOfficersPage,
    help = BuildHelpPage,
}

-- ======================
-- Доступ к разделам
-- ======================

function auction:GetAvailableHelpPages()
    local officer = self.HasOfficerAccess and self:HasOfficerAccess()
    local isLM = self.IsLootMaster and self:IsLootMaster()
    local list = {}
    for _, def in ipairs(PAGE_DEFS) do
        local ok = true
        if def.access == "lm" then
            ok = isLM or officer
        elseif def.access == "officer" then
            ok = officer
        end
        if ok then list[#list + 1] = def end
    end
    return list
end

-- ======================
-- Построение окна
-- ======================

local function CreateHelpPage(frame, key)
    local c = auction.theme.colors
    local panel = CreateFrame("Frame", nil, frame)
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", CONTENT_X, CONTENT_TOP)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -CONTENT_RIGHT, CONTENT_BOTTOM)
    Backdrop(panel, c.surface, c.surfaceBorder)

    local scroll = CreateFrame("ScrollFrame", "EPBossAuctionHelp" .. key .. "Scroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    local scrollBar = _G[scroll:GetName() .. "ScrollBar"]
    if scrollBar then auction:SkinScrollBar(scrollBar) end

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(PAGE_W, 1)
    scroll:SetScrollChild(content)
    panel:Hide()
    return { panel = panel, scroll = scroll, content = content, key = key }
end

local function CreateHelpNavButton(frame, sidebar, def)
    local c = auction.theme.colors
    local btn = CreateFrame("Button", nil, sidebar)
    btn:SetSize(SIDEBAR_W - 20, 34)
    btn.key = def.key
    auction:Shape(btn)
    btn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    btn.label:SetPoint("LEFT", btn, "LEFT", 12, 0)
    btn.label:SetWidth(SIDEBAR_W - 44)
    btn.label:SetJustifyH("LEFT")
    btn.label:SetText(def.label)
    btn.accent = btn:CreateTexture(nil, "ARTWORK")
    btn.accent:SetTexture(c.accent[1], c.accent[2], c.accent[3], 1)
    btn.accent:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -6)
    btn.accent:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 1, 6)
    btn.accent:SetWidth(2)
    btn.accent:Hide()

    btn:SetScript("OnClick", function() auction:ShowHelpPageByKey(def.key) end)
    btn:SetScript("OnEnter", function(b)
        b.hover = true
        auction:UpdateHelpNav()
    end)
    btn:SetScript("OnLeave", function(b)
        b.hover = false
        auction:UpdateHelpNav()
    end)
    frame.pageButtons[def.key] = btn
    return btn
end

function auction:UpdateHelpNav()
    local frame = self.helpFrame
    if not frame then return end
    local c = self.theme.colors
    for _, def in ipairs(PAGE_DEFS) do
        local btn = frame.pageButtons[def.key]
        if btn then
            local active = (def.key == self.helpPageKey)
            if active then
                btn:SetBackdropColor(c.panel[1], c.panel[2], c.panel[3], 1)
                btn:SetBackdropBorderColor(c.accent[1], c.accent[2], c.accent[3], 1)
                btn.label:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
                btn.accent:Show()
            elseif btn.hover then
                btn:SetBackdropColor(c.buttonHover[1], c.buttonHover[2], c.buttonHover[3], c.buttonHover[4])
                btn:SetBackdropBorderColor(c.accent[1], c.accent[2], c.accent[3], 1)
                btn.label:SetTextColor(0.95, 0.95, 0.95)
                btn.accent:Hide()
            else
                btn:SetBackdropColor(c.button[1], c.button[2], c.button[3], c.button[4])
                btn:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
                btn.label:SetTextColor(0.75, 0.75, 0.75)
                btn.accent:Hide()
            end
        end
    end
end

function auction:RefreshHelpNavigation()
    local frame = self.helpFrame
    if not frame then return end
    local visible = {}
    for _, def in ipairs(self:GetAvailableHelpPages()) do visible[def.key] = true end
    local n = 0
    for _, def in ipairs(PAGE_DEFS) do
        local btn = frame.pageButtons[def.key]
        if btn then
            if visible[def.key] then
                n = n + 1
                btn:ClearAllPoints()
                btn:SetPoint("TOPLEFT", frame.sidebar, "TOPLEFT", 10, -10 - (n - 1) * 38)
                btn:Show()
            else
                btn:Hide()
            end
        end
    end
    self:UpdateHelpNav()
end

function auction:CreateHelpWindow()
    local c = self.theme.colors
    local frame = CreateFrame("Frame", "EPBossAuctionHelpFrame", UIParent)
    frame:SetSize(WINDOW_W, WINDOW_H)
    frame:SetPoint("CENTER")
    self:SetupWindow(frame)
    self:SkinPanel(frame)
    self:AddWindowBrandLogo(frame)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    tinsert(UISpecialFrames, "EPBossAuctionHelpFrame")

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", 80, -9)
    frame.title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])
    frame.subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    frame.subtitle:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -2)
    frame.subtitle:SetTextColor(0.7, 0.7, 0.7)
    local version = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    version:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, -14)
    version:SetText("EPBossAuction " .. (self.version or ""))

    local sidebar = CreateFrame("Frame", nil, frame)
    sidebar:SetPoint("TOPLEFT", frame, "TOPLEFT", SIDEBAR_X, SIDEBAR_TOP)
    sidebar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", SIDEBAR_X, SIDEBAR_BOTTOM)
    sidebar:SetWidth(SIDEBAR_W)
    Backdrop(sidebar, c.inputBg, c.border)
    frame.sidebar = sidebar

    local sideHint = sidebar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sideHint:SetPoint("BOTTOM", sidebar, "BOTTOM", 0, 10)
    sideHint:SetWidth(SIDEBAR_W - 24)
    sideHint:SetJustifyH("CENTER")
    sideHint:SetText("Настройки можно менять в любой момент")

    frame.pageButtons = {}
    for _, def in ipairs(PAGE_DEFS) do
        CreateHelpNavButton(frame, sidebar, def)
    end

    -- Нижняя строка навигации (слева направо: Назад, Далее, счётчик) + Закрыть.
    local prevButton = CreateFrame("Button", nil, frame)
    prevButton:SetSize(90, 24)
    prevButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", CONTENT_X, 16)
    prevButton:SetText("Назад")
    prevButton:SetNormalFontObject(GameFontNormal)
    self:SkinButton(prevButton)
    prevButton:SetScript("OnClick", function() auction:ShowHelpPage((auction.helpPageIndex or 1) - 1) end)
    frame.prevButton = prevButton

    local nextButton = CreateFrame("Button", nil, frame)
    nextButton:SetSize(90, 24)
    nextButton:SetPoint("LEFT", prevButton, "RIGHT", 8, 0)
    nextButton:SetText("Далее")
    nextButton:SetNormalFontObject(GameFontNormal)
    self:SkinButton(nextButton)
    nextButton:SetScript("OnClick", function() auction:ShowHelpPage((auction.helpPageIndex or 1) + 1) end)
    frame.nextButton = nextButton

    local counter = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    counter:SetPoint("LEFT", nextButton, "RIGHT", 12, 0)
    frame.counter = counter

    local closeButton = CreateFrame("Button", nil, frame)
    closeButton:SetSize(110, 24)
    closeButton:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 16)
    closeButton:SetText("Закрыть")
    closeButton:SetNormalFontObject(GameFontNormal)
    self:SkinButton(closeButton)
    closeButton:SetScript("OnClick", function() frame:Hide() end)
    frame.closeButton = closeButton

    self.helpFrame = frame

    frame.pages = {}
    for _, def in ipairs(PAGE_DEFS) do
        local page = CreateHelpPage(frame, def.key)
        local builder = PAGE_BUILDERS[def.key]
        if builder then
            local L = NewLayout(page.content)
            local refresh = builder(L)
            page.content:SetHeight(math.max(1, -L.y + 12))
            if type(refresh) == "function" then page.refresh = refresh end
        else
            page.content:SetHeight(1)
        end
        frame.pages[def.key] = page
    end

    return frame
end

function auction:ShowHelpPageByKey(key)
    local frame = self.helpFrame
    if not frame then return end
    local visible = self:GetAvailableHelpPages()
    if #visible == 0 then return end
    local index, def
    for i, item in ipairs(visible) do
        if item.key == key then index, def = i, item break end
    end
    if not def then index, def = 1, visible[1] end
    self.helpPageKey = def.key
    self.helpPageIndex = index

    for _, page in pairs(frame.pages) do page.panel:Hide() end
    local page = frame.pages[def.key]
    if page then
        page.panel:Show()
        page.scroll:SetVerticalScroll(0)
        if page.refresh then page.refresh() end
    end

    frame.counter:SetText(index .. " / " .. #visible)
    if index <= 1 then frame.prevButton:Disable() else frame.prevButton:Enable() end
    if index >= #visible then frame.nextButton:Disable() else frame.nextButton:Enable() end
    self:UpdateHelpNav()
end

-- Показывает страницу по номеру (для кнопок «Назад»/«Далее»); индекс — среди
-- доступных текущему игроку разделов.
function auction:ShowHelpPage(pageIndex)
    local visible = self:GetAvailableHelpPages()
    if #visible == 0 then return end
    pageIndex = math.max(1, math.min(#visible, pageIndex or 1))
    self:ShowHelpPageByKey(visible[pageIndex].key)
end

-- Строит (один раз) и показывает/скрывает окно. firstRun = true — это
-- приветственный показ после первого входа (events.lua); тогда заголовок
-- меняется на приветствие, а закрытие переключателя меню не происходит.
function auction:ShowHelpWindow(firstRun)
    local frame = self.helpFrame
    if frame and frame:IsShown() then
        if firstRun then return end
        frame:Hide()
        return
    end

    if not frame then
        frame = self:CreateHelpWindow()
    end

    local welcome = firstRun == true
    frame.title:SetText(welcome and "Добро пожаловать в EPBossAuction" or "Справка и настройка EPBA")
    frame.subtitle:SetText(welcome and "Давайте коротко познакомимся с аддоном и сразу всё настроим." or "Как пользоваться аддоном и где что настроить.")
    frame.closeButton:SetText(welcome and "Понятно" or "Закрыть")

    self:RefreshHelpNavigation()
    local visible = self:GetAvailableHelpPages()
    local wanted = self.helpPageKey
    local allowed = false
    for _, def in ipairs(visible) do
        if def.key == wanted then allowed = true break end
    end
    if welcome or not allowed then wanted = "start" end
    self:ShowHelpPageByKey(wanted)
    frame:Show()
end
