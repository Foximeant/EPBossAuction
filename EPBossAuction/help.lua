local auction = EPBossAuction

-- ============================================================
-- help.lua — окно "Справка" (базовое обучение)
-- ============================================================
-- Страницы с описанием: как работает аддон, как сделать ставку, что
-- делают кнопки, что доступно ЛМ (в т.ч. окно добычи) и офицерам. Листается кнопками
-- "Назад"/"Далее". Страница про Attendance/Резерв показывается только
-- тем, у кого есть к ним доступ (HasAttendanceAccess). Страница про окно
-- добычи — ЛМ и тем же офицерам (IsLootMaster или HasAttendanceAccess).
-- Страница "Если что-то не работает" (диагностика, diag.lua) — для всех.
-- Открывается: кнопка "Меню" -> "Справка" в шапке главного окна, /epba help,
-- а новым пользователям — автоматически один раз (см. events.lua,
-- флаг EPBossAuctionDB.helpSeen).
-- Если меняется интерфейс (названия кнопок) — править текст здесь, в
-- BuildHelpPages: названия кнопок написаны в «ёлочках» как на экране.
-- ============================================================

local H = "|cffffd200"   -- цвет заголовков внутри страницы
local R = "|r"

-- Возвращает список страниц { title = ..., text = ... } под текущего игрока.
function auction:BuildHelpPages()
    local pages = {}

    table.insert(pages, {
        title = "Как это работает",
        text = "EPBA — таблица ставок ЕП на лут рейда.\n\n"
            .."Игроки ставят ЕП на предметы босса, а Loot Master (ЛМ — мастер-лутер рейда) видит все ставки и раздаёт лут. "
            .."Выдать предмет и списать ЕП ЛМ может прямо из окна добычи (отдельная страница справки для ЛМ); игрокам для ставок это не нужно.\n\n"
            ..H.."Откуда данные"..R.."\n"
            .."Ваш ЕП берётся из EPGP-аддона. Все ставки хранит и рассылает ЛМ. Если таблица пустая или данные выглядят устаревшими — нажмите «Запросить данные» (слева).\n\n"
            ..H.."Окно"..R.."\n"
            .."Слева — панель управления, справа — таблица предметов выбранного босса. Шестерёнка в колонке вкладок слева от окна открывает настройки (масштаб, прозрачность, вид таблицы, звук).",
    })

    table.insert(pages, {
        title = "Как сделать ставку",
        text = H.."1."..R.." Слева откройте меню «Босс»: наведите на подземелье и выберите босса.\n"
            ..H.."2."..R.." В таблице справа кликните по предмету.\n"
            ..H.."3."..R.." В поле «Сумма ставки» введите число. Под кнопками видно «Ваш ЕП» и «Макс. ставка»; если сумма больше максимума, она станет красной.\n"
            ..H.."4."..R.." Нажмите «Сделать ставку» (или Enter в поле).\n\n"
            ..H.."Офф-спек"..R.."\n"
            .."Галочка «Офф-спек» — ставка на предмет не для основной специализации. Максимальная ставка тогда равна вашему ЕП, умноженному на "..math.floor(self.OFFSPEC_MULTIPLIER * 100 + 0.5).."%.\n\n"
            ..H.."Что ещё важно"..R.."\n"
            .."• Если ЛМ включил «Блок», ставки не принимаются.\n"
            .."• Минимальная ставка — "..self.MIN_BID.." ЕП (0 — отмена своей ставки).\n"
            .."• Звёздочка справа от названия предмета отмечает его «своим»; кнопка «★ Мои» в шапке окна оставляет в таблице только отмеченные предметы.\n"
            .."• Вкладка «Избранные предметы» (звёздочка слева) собирает все отмеченные предметы со всех боссов в один список со ставками: выберите предмет, введите сумму и нажмите «Сделать ставку».\n"
            .."• Предметы, помеченные резервом, закрыты для ставок.\n"
            .."• Если вашу ставку перебили, придёт уведомление (звук включается в «Меню» -> «Настройки»).",
    })

    table.insert(pages, {
        title = "Явка на босса",
        text = "Под строкой «Макс. ставка» есть две кнопки явки:\n\n"
            ..H.."«Хочу бить»"..R.." — вы идёте на этого босса.\n"
            ..H.."«Хочу отдохнуть»"..R.." — вы пропускаете этого босса.\n\n"
            .."В скобках на кнопке показано, сколько игроков выбрали этот вариант. Так ЛМ и офицеры заранее видят, кто готов к бою. "
            .."Явка очищается вместе со ставками при очистке таблицы.",
    })

    table.insert(pages, {
        title = "Кнопки слева и для ЛМ",
        text = H.."«Запросить данные»"..R.." — запросить у ЛМ актуальную таблицу ставок. У самого ЛМ не работает.\n\n"
            ..H.."«Блок»"..R.." (только ЛМ) — закрыть/открыть приём ставок у всего рейда.\n\n"
            ..H.."«Очистить таблицу»"..R.." (только ЛМ)\n"
            .."• ЛКМ — очистить ставки по всем боссам.\n"
            .."• ПКМ — очистить только выбранного босса.\n"
            .."Перед очисткой будет вопрос; очищается у всех в рейде.\n\n"
            ..H.."Шапка окна"..R.."\n"
            .."«Меню» — настройки аддона, эта справка, список изменений («Что нового») и «Нашли баг?» (куда написать об ошибке и открыть диагностику).",
    })

    if self:IsLootMaster() or (self.HasAttendanceAccess and self:HasAttendanceAccess()) then
        table.insert(pages, {
            title = "Окно добычи (для ЛМ)",
            text = "Когда вы, как ЛМ, открываете добычу в рейде, рядом появляется окно EPBA с выпавшими предметами. Стандартное окно добычи остаётся и работает как раньше.\n\n"
                ..H.."Под каждым предметом"..R.."\n"
                .."Топ ставок. Клик по строке выбирает победителя (по умолчанию — первый по ставке; у двух копий одного предмета — разные игроки). Пометка «вне лута» — игрок далеко или не в рейде, выдать ему нельзя.\n\n"
                ..H.."Кнопки"..R.."\n"
                .."• «Выдать» — отдать предмет выбранному игроку.\n"
                .."• «Выдать себе» — взять предмет себе без списания ЕП: строка сразу пропадает из окна и не переходит к следующему боссу.\n"
                .."• «Списать ЕП» — активна после выдачи. По умолчанию списывается ставка победителя; сумму в поле «Списать ЕП» можно поправить. ЕП списывается с мейна игрока.\n\n"
                ..H.."Шапка окна"..R.."\n"
                .."«Босс» определяется по выпавшим предметам; если ошиблось — выберите вручную. Блок «Массовое начисление»: сумма «ЕП за босса» подставляется сама из списка, который задаётся в «Настройки» -> «ЕП за боссов» -> «Настроить»; кнопки x1, x1.25 и x2 начисляют рейду эту сумму с коэффициентом (причина — имя босса). Блок «Посещаемость» доступен при установленном модуле EPBossAuction_Attendance; кнопка «Создать снимок» записывает состав рейда на этом боссе. Повторное начисление за того же босса переспросит.\n\n"
                ..H.."Важно"..R.."\n"
                .."Окно не закроется само, пока есть выданные, но не списанные предметы. Если выдача не прошла (нет места в сумке, игрок далеко), появится красная пометка — повторите. Проверить без записи в игру и в EPGP: /epbaloot test.",
        })
    end

    -- Справка по офицерским разделам появляется только для реально загруженных модулей.
    local moduleHelp = {}
    if self:IsModuleLoaded("attendance") then
        table.insert(moduleHelp, H.."Attendance"..R.."\n"
            .."История посещаемости рейдов. Килл записывается вручную (нужно быть в рейде). "
            .."Можно смотреть проценты по периодам, боссам и дням, вести учёт по мейнам, "
            .."копировать отчёт и синхронизировать историю между офицерами.")
    end
    if self:IsModuleLoaded("reserve") then
        table.insert(moduleHelp, H.."Резерв"..R.."\n"
            .."Для предметов, проданных заранее покупателям не из гильдии. Выберите босса "
            .."и кликните по предмету: резерв включается или выключается. Зарезервированное "
            .."закрыто для ставок у всего рейда; список рассылает ЛМ.")
    end
    if self:IsModuleLoaded("stats") then
        table.insert(moduleHelp, H.."Статистика"..R.."\n"
            .."Кто что получил и сколько ЕП потрачено: виды «Игроки», «Выдачи», «Боссы», "
            .."периоды, учёт по мейнам и текстовый отчёт. Данные берутся из журнала выдач, "
            .."который записывает ядро на клиенте ЛМ.")
    end
    if #moduleHelp > 0 and self.HasOfficerAccess and self:HasOfficerAccess() then
        table.insert(pages, {
            title = "Дополнительные модули (для офицеров)",
            text = "Эти вкладки доступны тем, кто может редактировать офицерскую заметку гильдии.\n\n"
                ..table.concat(moduleHelp, "\n\n"),
        })
    end

    if self:IsModuleLoaded("chess") then
        table.insert(pages, {
            title = "Мини-Игры: Шахматы",
            text = "Вкладка «Мини-Игры» открывает раздел шахмат. Игроки находят друг друга через список доступных участников, "
                .."отправляют приглашение и после принятия играют один на один. Партия использует общий сетевой протокол EPBossAuction. "
                .."Во время боя ходы приостанавливаются до выхода обоих игроков из боя.",
        })
    end

    table.insert(pages, {
        title = "Если что-то не работает",
        text = "Откройте «Меню» -> «Нашли баг?» в шапке окна, затем «Полная диагностика» (или команда "..H.."/epba diag"..R.."). Окно собирает всё, что нужно разработчику, чтобы не переспрашивать.\n\n"
            ..H.."Вкладки"..R.."\n"
            ..H.."Сводка"..R.." — версия, клиент, ваша роль (ЛМ/офицер), группа, EPGP, число ставок.\n"
            ..H.."Проверки"..R.." — автоматическая проверка аддона и ваших сохранённых данных; «ВНИМАНИЕ» и «ОШИБКА» — то, на что стоит обратить внимание.\n"
            ..H.."Лог"..R.." и "..H.."Сеть"..R.." — что аддон делал и какие сообщения слал/получал (есть фильтр по тексту).\n"
            ..H.."Ошибки"..R.." — ошибки Lua со стеком; сохраняются и после выхода из игры.\n"
            ..H.."Рейд"..R.." — кнопка «Опросить рейд»: у кого какая версия аддона, кого он считает ЛМ и совпадают ли ставки с ЛМ. Отвечают только те, у кого стоит версия с диагностикой.\n"
            ..H.."Отчёт"..R.." — всё важное одним текстом.\n\n"
            ..H.."Что отправить разработчику"..R.."\n"
            .."Откройте вкладку «Отчёт», нажмите «Выделить всё», затем Ctrl+C и вставьте текст в сообщение о баге (GitHub или Discord) с описанием, что вы делали. Если проблема повторяется — сначала нажмите «Очистить», воспроизведите её и только потом копируйте отчёт: в нём будет только нужное.\n\n"
            ..H.."Другие команды"..R.." — "..H.."/epba diag chat"..R.." (сводка в чат), "..H.."/epba diag raid"..R.." (опрос рейда), "..H.."/epba diag clear"..R.." (очистить журнал).",
    })

    table.insert(pages, {
        title = "Команды и обратная связь",
        text = H.."/epba"..R.." — открыть или закрыть главное окно.\n"
            ..H.."/epba help"..R.." — эта справка (то же: «Меню» -> «Справка»).\n"
            ..H.."/epba new"..R.." — что нового: список изменений по версиям (то же: «Меню» -> «Что нового»).\n"
            ..H.."/epba bug"..R.." — контакты для сообщений об ошибках и предложений.\n"
            ..H.."/epba diag"..R.." — окно диагностики (сводка, проверки, журнал, сеть, ошибки, опрос рейда).\n"
            ..H.."/epbaoptions"..R.." — настройки (вкладка-шестерёнка слева от окна; то же: «Меню» -> «Настройки»).\n"
            ..H.."/epbamodules"..R.." — список установленных и доступных модулей.\n"
            ..H.."/epbaloot"..R.." — окно добычи (только для ЛМ; «/epbaloot test» — проверка без записи).\n\n"
            .."Нашли ошибку или чего-то не хватает? Откройте «Меню» -> «Нашли баг?» в шапке окна: там ссылка на GitHub, контакт в Discord и кнопка «Полная диагностика» (подробности — на предыдущей странице).",
    })

    return pages
end

-- Показывает страницу pageIndex (с учётом границ) в уже созданном окне.
function auction:ShowHelpPage(pageIndex)
    local frame = self.helpFrame
    if not frame then return end
    local pages = self.helpPages or {}
    local total = #pages
    if total == 0 then return end
    pageIndex = math.max(1, math.min(total, pageIndex or 1))
    self.helpPageIndex = pageIndex

    local page = pages[pageIndex]
    frame.pageTitle:SetText(page.title)
    frame.counter:SetText(pageIndex.." / "..total)
    frame.body.text:SetText(page.text)
    frame.body:SetHeight(frame.body.text:GetStringHeight() + 10)
    frame.scroll:SetVerticalScroll(0)

    if pageIndex <= 1 then frame.prevButton:Disable() else frame.prevButton:Enable() end
    if pageIndex >= total then frame.nextButton:Disable() else frame.nextButton:Enable() end
end

-- Строит (один раз) и показывает/скрывает окно справки. Список страниц
-- пересобирается при каждом открытии (набор зависит от прав игрока).
function auction:ShowHelpWindow()
    if self.helpFrame and self.helpFrame:IsShown() then
        self.helpFrame:Hide()
        return
    end

    if not self.helpFrame then
        local c = self.theme.colors
        local frame = CreateFrame("Frame", "EPBossAuctionHelpFrame", UIParent)
        frame:SetSize(460, 400)
        frame:SetPoint("CENTER")
        self:SetupWindow(frame)
        self:SkinPanel(frame)
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
        tinsert(UISpecialFrames, "EPBossAuctionHelpFrame") -- закрытие по Esc

        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -16)
        title:SetText("Справка EPBA")
        title:SetTextColor(c.accent[1], c.accent[2], c.accent[3])

        local pageTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        pageTitle:SetPoint("TOP", title, "BOTTOM", 0, -8)
        frame.pageTitle = pageTitle

        local scroll = CreateFrame("ScrollFrame", "EPBossAuctionHelpScroll", frame, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 20, -70)
        scroll:SetPoint("BOTTOMRIGHT", -36, 56)
        local scrollBar = _G[scroll:GetName() .. "ScrollBar"]
        if scrollBar then self:SkinScrollBar(scrollBar) end
        frame.scroll = scroll

        local body = CreateFrame("Frame", nil, scroll)
        body:SetSize(460 - 20 - 36, 1) -- совпадает с отступами scroll выше
        scroll:SetScrollChild(body)
        frame.body = body

        local bodyText = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        bodyText:SetPoint("TOPLEFT", 0, 0)
        bodyText:SetWidth(body:GetWidth() - 4)
        bodyText:SetNonSpaceWrap(false)
        bodyText:SetJustifyH("LEFT")
        bodyText:SetJustifyV("TOP")
        bodyText:SetSpacing(3)
        body.text = bodyText

        local prevButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        prevButton:SetSize(90, 24)
        prevButton:SetPoint("BOTTOMLEFT", 20, 16)
        prevButton:SetText("Назад")
        self:SkinButton(prevButton)
        prevButton:SetScript("OnClick", function() auction:ShowHelpPage((auction.helpPageIndex or 1) - 1) end)
        frame.prevButton = prevButton

        local nextButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        nextButton:SetSize(90, 24)
        nextButton:SetPoint("LEFT", prevButton, "RIGHT", 8, 0)
        nextButton:SetText("Далее")
        self:SkinButton(nextButton)
        nextButton:SetScript("OnClick", function() auction:ShowHelpPage((auction.helpPageIndex or 1) + 1) end)
        frame.nextButton = nextButton

        local counter = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        counter:SetPoint("LEFT", nextButton, "RIGHT", 12, 0)
        frame.counter = counter

        local closeButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        closeButton:SetSize(100, 24)
        closeButton:SetPoint("BOTTOMRIGHT", -20, 16)
        closeButton:SetText("Закрыть")
        self:SkinButton(closeButton)
        closeButton:SetScript("OnClick", function() frame:Hide() end)

        self.helpFrame = frame
    end

    self.helpPages = self:BuildHelpPages()
    self:ShowHelpPage(1)
    self.helpFrame:Show()
end
