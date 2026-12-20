local auction = EPBossAuction

-- ============================================================
-- util.lua — общие утилиты ядра для самого аддона и его модулей
-- ============================================================
-- Здесь то, чем пользуются и ядро, и модули (Посещаемость, Статистика, Резерв, BiS, Шахматы):
-- работа с UTF-8, сообщение в чат, правило офицерского доступа, очередь отправки,
-- хелперы стиля для панелей. Модули (отдельные папки аддонов) не должны зависеть друг от
-- друга — общее живёт только здесь.
-- ============================================================

-- ======================
-- UTF-8
-- ======================

-- Обрезает строку до первых n символов с учётом UTF-8 (кириллица — 2 байта на
-- символ, обычный string.sub порвал бы символ посередине).
local function Utf8Prefix(s, n)
    local i, count, len = 1, 0, #s
    while i <= len and count < n do
        local c = s:byte(i)
        if c < 0x80 then i = i + 1
        elseif c < 0xE0 then i = i + 2
        elseif c < 0xF0 then i = i + 3
        else i = i + 4 end
        count = count + 1
    end
    return s:sub(1, i - 1)
end
auction.Utf8Prefix = Utf8Prefix

-- Режет строку на куски не длиннее maxBytes, не разрывая UTF-8 символ
-- (кириллица — 2 байта): если следующий байт — "продолжение" символа,
-- кусок укорачивается до границы. Пустая строка даёт один пустой кусок.
local function SplitUtf8(str, maxBytes)
    local chunks, pos, len = {}, 1, #str
    if len == 0 then return { "" } end
    while pos <= len do
        local stop = math.min(pos + maxBytes - 1, len)
        if stop < len then
            while stop > pos do
                local nextByte = str:byte(stop + 1)
                if nextByte and nextByte >= 0x80 and nextByte < 0xC0 then stop = stop - 1 else break end
            end
        end
        chunks[#chunks + 1] = str:sub(pos, stop)
        pos = stop + 1
    end
    return chunks
end
auction.SplitUtf8 = SplitUtf8

-- Имя без суффикса "-Реалм" (игроки со связанных реалмов в клиенте 5.x приходят с суффиксом).
local function StripRealm(name)
    return name and name:match("^[^-]+") or name
end
auction.StripRealm = StripRealm

-- ======================
-- Чат, доступ, очередь отправки
-- ======================

-- Сообщение игроку в чат (одинаковый стиль для всех сообщений аддона и его модулей).
function auction:Say(text, isError)
    local color = isError and "|cffff9900" or "|cff00ff00"
    DEFAULT_CHAT_FRAME:AddMessage(color.."[EPBA]|r "..text)
end

-- Единое правило офицерского доступа: вкладки Посещаемость/Резерв/Статистика, запись истории
-- и ответы на запросы синхронизации — только у того, кто может РЕДАКТИРОВАТЬ офицерскую
-- заметку в гильдии (CanEditOfficerNote). Это не зависит от того, в рейде ли игрок и ЛМ ли
-- он. Хотите другое правило — правьте только эту функцию.
function auction:HasOfficerAccess()
    -- Режим разработчика: на тестовом сервере без гильдии считаем, что
    -- офицерские права есть. Обычная проверка ниже не меняется.
    if auction and auction.IsDeveloperMode and auction:IsDeveloperMode() then return true end
    return (IsInGuild and IsInGuild() and CanEditOfficerNote and CanEditOfficerNote()) and true or false
end

-- Отправка идёт через общую исходящую очередь (auction:Send, comm.lua), которая
-- держит темп и не даёт ЛМ/офицеру получить мут за флуд. channel — "GUILD" или
-- "WHISPER" (тогда target — имя); prio — приоритет очереди (по умолчанию 3 —
-- фоновый: синхронизация не должна задерживать ставки).
function auction:QueueSend(msg, channel, target, prio)
    self:Send(msg, channel, target, prio or 3)
end

-- ======================
-- Хелперы стиля панелей
-- ======================

-- Высота выпадающих списков тулбара (как у кнопок). UIDropDownMenu_Initialize
-- сама ставит рамке 32 px при КАЖДОМ открытии списка, поэтому высоту приходится
-- возвращать: в функции построения пунктов и по событию смены размера.
local DROPDOWN_HEIGHT = 22

-- Обрезает текст до maxChars символов с многоточием (FontString сам не обрезает —
-- длинный текст переносился бы на вторую строку и налезал на соседнюю строку таблицы).
local function Truncate(text, maxChars)
    if Utf8Prefix(text, maxChars) == text then return text end
    return Utf8Prefix(text, maxChars - 3).."..."
end

-- Кнопка тулбара в стиле остальных кнопок аддона (SkinButton).
local function MakeButton(self, parent, text, width, x, y, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, 22)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    btn:SetText(text)
    btn:SetNormalFontObject(GameFontNormal)
    self:SkinButton(btn)
    btn:SetScript("OnClick", onClick)
    return btn
end

-- Выпадающий список в стиле остальных списков аддона. Ширина рамки = innerWidth + 50
-- (так считает UIDropDownMenu_SetWidth). Initialize, LockDropdownHeight и SkinDropdown
-- вызывает вызывающий код (после того, как задана функция построения пунктов).
local function MakeDropdown(parent, name, innerWidth, x, y, text)
    local dropdown = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    UIDropDownMenu_SetWidth(dropdown, innerWidth)
    UIDropDownMenu_SetText(dropdown, text)
    return dropdown
end

-- Фиксирует высоту выпадающего списка: ставит DROPDOWN_HEIGHT сейчас и возвращает её
-- каждый раз, когда Blizzard меняет размер рамки (открытие списка).
local function LockDropdownHeight(dropdown)
    dropdown:SetHeight(DROPDOWN_HEIGHT)
    if not dropdown._epbaHeightLocked then
        dropdown._epbaHeightLocked = true
        dropdown:HookScript("OnSizeChanged", function(box, _, height)
            if height and math.abs(height - DROPDOWN_HEIGHT) > 0.5 then
                box:SetHeight(DROPDOWN_HEIGHT)
            end
        end)
    end
end

-- Ставит состояние чекбокса и обновляет галочку SkinCheckbox (на SetChecked она
-- сама не реагирует).
local function SetCheckboxChecked(box, state)
    box:SetChecked(state and true or false)
    if box._epbaRefresh then box._epbaRefresh(box) end
end

-- Хелперы стиля для вкладок ядра и модулей.
auction.uiHelpers = {
    MakeButton = MakeButton,
    MakeDropdown = MakeDropdown,
    LockDropdownHeight = LockDropdownHeight,
    Truncate = Truncate,
    SetCheckboxChecked = SetCheckboxChecked,
    DROPDOWN_HEIGHT = DROPDOWN_HEIGHT,
}
