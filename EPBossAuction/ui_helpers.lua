local auction = EPBossAuction

-- Общие UI-хелперы ядра. Они намеренно не зависят от Attendance:
-- отдельные модули Reserve и Stats используют их даже без этого модуля.
local DROPDOWN_HEIGHT = 22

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

local function MakeDropdown(parent, name, innerWidth, x, y, text)
    local dropdown = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    UIDropDownMenu_SetWidth(dropdown, innerWidth)
    UIDropDownMenu_SetText(dropdown, text)
    return dropdown
end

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

local function Utf8Prefix(text, maxChars)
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

local function Truncate(text, maxChars)
    text = tostring(text or "")
    maxChars = tonumber(maxChars) or 0
    if #Utf8Prefix(text, maxChars) == #text then return text end
    if maxChars <= 3 then return Utf8Prefix(text, maxChars) end
    return Utf8Prefix(text, maxChars - 3).."..."
end

local function SetCheckboxChecked(box, state)
    box:SetChecked(state and true or false)
    if box._epbaRefresh then box._epbaRefresh(box) end
end

auction.uiHelpers = {
    MakeButton = MakeButton,
    MakeDropdown = MakeDropdown,
    LockDropdownHeight = LockDropdownHeight,
    Truncate = Truncate,
    SetCheckboxChecked = SetCheckboxChecked,
}
