local auction = EPBossAuction

-- Общие функции ядра. Доступ к офицерским вкладкам не принадлежит
-- Attendance: он нужен ядру (резерв) и нескольким необязательным модулям.
function auction:HasOfficerAccess()
    return (IsInGuild and IsInGuild() and CanEditOfficerNote and CanEditOfficerNote()) and true or false
end

-- Совместимые имена, используемые существующими подсистемами.
function auction:HasAttendanceAccess()
    return self:HasOfficerAccess()
end

function auction:CanRecordAttendance()
    return self:HasOfficerAccess()
end

-- Общая обрезка UTF-8 по символам. Нужна ядру, резерву и BiS:
-- эти подсистемы должны работать даже без дополнительного Attendance-модуля.
function auction.Utf8Prefix(text, maxChars)
    text = tostring(text or "")
    maxChars = math.max(0, tonumber(maxChars) or 0)
    local i, count = 1, 0
    while i <= #text and count < maxChars do
        local byte = text:byte(i)
        if byte < 128 then
            i = i + 1
        elseif byte < 224 then
            i = i + 2
        elseif byte < 240 then
            i = i + 3
        else
            i = i + 4
        end
        count = count + 1
    end
    return text:sub(1, math.min(#text, i - 1))
end

function auction:Say(message, isError)
    local color = isError and "|cffff9900" or "|cff00ff00"
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(color.."[EPBA]|r "..tostring(message or ""))
    end
end

-- Совместимый интерфейс сообщений для core reserve.lua. Attendance-модуль
-- заменит этот fallback своей прежней реализацией после загрузки.
function auction:AttendanceSay(message, isError)
    return self:Say(message, isError)
end
