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

function auction:Say(message, isError)
    local color = isError and "|cffff9900" or "|cff00ff00"
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(color.."[EPBA]|r "..tostring(message or ""))
    end
end
