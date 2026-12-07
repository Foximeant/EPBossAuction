local auction = EPBossAuction

-- ============================================================
-- bis_share.lua — BiS-лист ссылкой в чате (как у WeakAuras)
-- ============================================================
-- «Поделиться» в редакторе списка отправляет в выбранный канал обычное текстовое сообщение
--     BiS-лист «Название» (Воин, Оружие), автор Ник [BiS:a1b2c3d4e5f6a7b8]
-- Сервер видит простой текст, поэтому проверка гиперссылок на нём ничего не режет.
-- У игроков с аддоном фильтр чата (ChatFrame_AddMessageEventFilter) превращает «[BiS:id]»
-- в кликабельную ссылку [Получить BiS-лист]. Клик -> аддон шлёт автору шёпотом BIS_REQ,
-- автор (если он в сети и у него есть такой список) отвечает кусками BIS_DATA, получатель
-- собирает строку формата EPBIS1 (bis.lua) и открывает окно импорта с превью.
-- Без аддона сообщение остаётся читаемым текстом.
--
-- Как и у WA, список отдаёт сам автор: ссылка работает, пока автор в сети и не удалил список.
-- Всегда отдаётся ТЕКУЩАЯ версия списка (если автор успел поправить, получатель увидит правки).
--
-- Протокол (поверх auction:Send, префикс EPBAUC, канал WHISPER; обработчики находятся по
-- имени Handle_<КОМАНДА>, см. comm.lua):
--   BIS_REQ;id                      получатель -> автор: «пришли список id»
--   BIS_DATA;id;n;всего;кусок      автор -> получатель: n-й из «всего» кусков строки экспорта
--   BIS_NONE;id                     автор -> получатель: «такого списка у меня нет»
-- Правила:
--   * получатель принимает BIS_DATA/BIS_NONE только от того, кому сам послал запрос,
--     и только по тому id, который просил (иначе чужие кусочки игнорируются);
--   * автор отвечает одному игроку по одному списку не чаще раза в SERVE_COOLDOWN секунд;
--   * кусок режется по границе UTF-8 символа, максимум MAX_CHUNKS кусков (~10 КБ);
--   * ничего не импортируется само: после сборки открывается обычное окно импорта
--     (BisShowTransfer), где видно превью, и игрок сам жмёт «Импортировать».
--
-- Ссылка в чате — локальная гиперссылка |Hepbis:id:автор|h...|h, существует только на
-- экране получателя (на сервер уходит текст [BiS:id]). Shift-клик по ней вставил бы её
-- в поле чата: такую вставку мы тут же заменяем читаемым текстом.
-- ============================================================

local LINK_TYPE = "epbis"
local REQUEST_TIMEOUT = 12     -- сек ожидания ответа автора
local SERVE_COOLDOWN = 5       -- сек между ответами одному игроку по одному списку
local MAX_CHUNKS = 48
local MAX_TOTAL_BYTES = 12000
local MAX_CHAT_BYTES = 250     -- лимит сообщения в чат 255 байт

auction.bisPending = auction.bisPending or {}   -- ["автор:id"] = { parts, have, total, bytes }
auction.bisServed = auction.bisServed or {}     -- ["игрок:id"] = время последнего ответа

local function Say(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cffff9900[EPBA]|r "..text)
end

-- Режет текст на куски не длиннее size байт, не разрывая UTF-8 символы.
local function Chunks(text, size)
    local parts, i, len = {}, 1, #text
    while i <= len do
        local j = math.min(i + size - 1, len)
        if j < len then
            -- следующий байт — продолжение символа (0x80-0xBF): отступаем к началу символа
            while j > i do
                local b = text:byte(j + 1)
                if b < 0x80 or b >= 0xC0 then break end
                j = j - 1
            end
        end
        parts[#parts + 1] = text:sub(i, j)
        i = j + 1
    end
    return parts
end
auction.BisChunks = Chunks

-- ======================
-- Отправка ссылки в чат
-- ======================

local function PlainName(s, maxChars)
    s = auction.Utf8Prefix(tostring(s or ""), maxChars)
    return (s:gsub("[%[%]|]", ""))   -- скобки сломали бы разбор «[BiS:id]», «|» — коды цвета
end

-- Текст сообщения для чата; всегда укладывается в лимит 255 байт (имя и автор укорачиваются).
function auction:BisShareText(list)
    local cls = self:BisClass(list.class)
    local spec = cls and cls.specs[list.spec]
    local nameLen, authorLen = 30, 20
    local text
    repeat
        local author = PlainName(list.author, authorLen)
        text = string.format("BiS-лист «%s» (%s, %s), автор %s [BiS:%s]",
            PlainName(list.name, nameLen), cls and cls.name or list.class, spec and spec.name or "?",
            author ~= "" and author or "—", list.id)
        if #text <= MAX_CHAT_BYTES then break end
        nameLen, authorLen = nameLen - 4, authorLen - 2
    until nameLen < 4
    return text
end

local function ChannelAvailable(channel)
    if channel == "GUILD" then return IsInGuild() and true or false end
    if channel == "RAID" then return GetNumRaidMembers() > 0 end
    if channel == "PARTY" then return GetNumPartyMembers() > 0 and GetNumRaidMembers() == 0 end
    return true
end

function auction:BisShowShareMenu(anchor, list)
    local menu = self.bisShareMenu
    if not menu then
        menu = CreateFrame("Frame", "EPBossAuctionBisShareMenu", UIParent, "UIDropDownMenuTemplate")
        self.bisShareMenu = menu
    end
    local text = self:BisShareText(list)
    local entries = {
        { "Отправить в гильдию", "GUILD" },
        { "Отправить в рейд", "RAID" },
        { "Отправить в группу", "PARTY" },
        { "Сказать (рядом стоящим)", "SAY" },
    }
    UIDropDownMenu_Initialize(menu, function(_, level)
        for _, e in ipairs(entries) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = e[1]
            info.notCheckable = true
            info.disabled = not ChannelAvailable(e[2])
            info.func = function()
                SendChatMessage(text, e[2])
                Say("Ссылка на BiS-лист отправлена. Игроки с аддоном получат список по клику, пока вы в сети.")
            end
            UIDropDownMenu_AddButton(info, level)
        end
        local info = UIDropDownMenu_CreateInfo()
        info.text = "Вставить в поле чата (выбрать канал самому)"
        info.notCheckable = true
        info.func = function() ChatFrame_OpenChat(text) end
        UIDropDownMenu_AddButton(info, level)
    end, "MENU")
    ToggleDropDownMenu(1, nil, menu, anchor, 0, 0)
end

-- ======================
-- Ссылка в чате у получателя
-- ======================

local FILTER_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL",
    "CHAT_MSG_BATTLEGROUND", "CHAT_MSG_BATTLEGROUND_LEADER",
}

-- Фильтр чата: «[BiS:id]» -> кликабельная ссылка. У исходящего шёпота (WHISPER_INFORM)
-- в arg2 стоит получатель, а список мой: владелец — я.
function auction.BisChatFilter(self, event, msg, author, ...)
    if type(msg) == "string" and msg:find("[BiS:", 1, true) then
        local owner = (event == "CHAT_MSG_WHISPER_INFORM") and UnitName("player") or author
        local new, n = msg:gsub("%[BiS:(%x+)%]", function(id)
            return "|cff33ccff|H"..LINK_TYPE..":"..id..":"..tostring(owner).."|h[Получить BiS-лист]|h|r"
        end)
        if n > 0 then return false, new, author, ... end
    end
    return false, msg, author, ...
end

if ChatFrame_AddMessageEventFilter then
    for _, event in ipairs(FILTER_EVENTS) do
        ChatFrame_AddMessageEventFilter(event, auction.BisChatFilter)
    end
end

-- Заменяет наши гиперссылки в поле чата читаемым текстом (на случай Shift-клика по ссылке).
local function StripLinks(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x|H"..LINK_TYPE..":[^|]*|h(.-)|h|r", "%1"))
end
auction.BisStripLinks = StripLinks

function auction:BisOnLinkClick(link)
    local id, owner = link:match("^"..LINK_TYPE..":(%x+):(.+)$")
    if not id then return end
    -- Стандартный SetItemRef уже показал пустую подсказку и (при Shift) вставил ссылку в чат.
    if ItemRefTooltip then ItemRefTooltip:Hide() end
    if IsModifiedClick and IsModifiedClick() then
        local box = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
        if box then
            local t = box:GetText()
            local clean = StripLinks(t)
            if clean ~= t then box:SetText(clean) end
        end
        return
    end
    self:BisRequestFromPlayer(id, owner)
end

if hooksecurefunc then
    hooksecurefunc("SetItemRef", function(link)
        if type(link) == "string" and link:sub(1, #LINK_TYPE + 1) == LINK_TYPE..":" then
            auction:BisOnLinkClick(link)
        end
    end)
end

-- ======================
-- Получатель: запрос и сборка
-- ======================

function auction:BisRequestFromPlayer(id, owner)
    if owner == UnitName("player") then
        local list = self:BisGetList(id)
        if not list then
            Say("Этот BiS-лист уже удалён.")
            return
        end
        if self.frame then self.frame:Show() end
        self:ShowMainTab("bis")
        self:BisShow("editor", list.class, list.spec, list.id)
        return
    end
    local key = owner..":"..id
    local now = GetTime()
    local old = self.bisPending[key]
    if old and now - old.started < REQUEST_TIMEOUT then
        Say("Запрос уже отправлен, подождите ответа от "..owner..".")
        return
    end
    local p = { started = now, parts = {}, have = 0, bytes = 0 }
    self.bisPending[key] = p
    self:Send("BIS_REQ;"..id, "WHISPER", owner, 1, "BISREQ:"..key, 15)
    Say("Запрошен BiS-лист у "..owner.."...")
    self:ScheduleTimer(function()
        if auction.bisPending[key] == p then
            auction.bisPending[key] = nil
            Say("Не удалось получить BiS-лист: "..owner.." не ответил (не в сети, нет аддона или версия без этой функции).")
        end
    end, REQUEST_TIMEOUT)
end

function auction:Handle_BIS_DATA(rest, sender)
    local id, n, total, chunk = rest:match("^(%x+);(%d+);(%d+);(.*)$")
    if not id then return end
    n, total = tonumber(n), tonumber(total)
    local key = sender..":"..id
    local p = self.bisPending[key]
    if not p then return end                                   -- не просили
    if total < 1 or total > MAX_CHUNKS or n < 1 or n > total then return end
    if p.total and p.total ~= total then return end
    p.total = total
    if not p.parts[n] then
        p.bytes = p.bytes + #chunk
        if p.bytes > MAX_TOTAL_BYTES then
            self.bisPending[key] = nil
            Say("Получение BiS-листа прервано: слишком большой объём данных.")
            return
        end
        p.parts[n] = chunk
        p.have = p.have + 1
    end
    if p.have == total then
        self.bisPending[key] = nil
        self:BisReceived(table.concat(p.parts), sender)
    end
end

function auction:Handle_BIS_NONE(rest, sender)
    local id = rest:match("^(%x+)")
    if not id then return end
    local key = sender..":"..id
    if self.bisPending[key] then
        self.bisPending[key] = nil
        Say(sender.." не нашёл у себя этот BiS-лист (возможно, удалил его).")
    end
end

-- Строка собрана: проверяем и открываем окно импорта с превью (сам импорт — по кнопке).
function auction:BisReceived(text, sender)
    local data, err = self:BisParse(text)
    if not data then
        Say("BiS-лист от "..sender.." не удалось разобрать: "..tostring(err ~= "" and err or "пустые данные"))
        return
    end
    self:BisShowTransfer("import", nil, text, sender)
end

-- ======================
-- Автор: отдаёт список
-- ======================

function auction:Handle_BIS_REQ(rest, sender)
    local id = rest:match("^(%x+)")
    if not id or sender == UnitName("player") then return end
    local key = sender..":"..id
    local now = GetTime()
    if self.bisServed[key] and now - self.bisServed[key] < SERVE_COOLDOWN then return end
    self.bisServed[key] = now

    local list = self:BisGetList(id)
    if not list then
        self:Send("BIS_NONE;"..id, "WHISPER", sender, 2, "BISNONE:"..key, 30)
        return
    end
    local text = self:BisExport(list)
    local head = #("BIS_DATA;"..id..";99;99;")
    local size = self.SYNC_MAX_BYTES - #self.prefix - 1 - head - 2
    local parts = Chunks(text, size)
    if #parts > MAX_CHUNKS then
        self:Send("BIS_NONE;"..id, "WHISPER", sender, 2, "BISNONE:"..key, 30)
        return
    end
    for n, part in ipairs(parts) do
        self:Send("BIS_DATA;"..id..";"..n..";"..#parts..";"..part, "WHISPER", sender, 2, "BISDATA:"..key..":"..n, 60)
    end
    self:Debug("BiS-лист "..id.." отправлен игроку "..sender.." ("..#parts.." сообщ.)")
end
