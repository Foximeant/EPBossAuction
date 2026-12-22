local auction = EPBossAuction

-- ============================================================
-- minimap.lua — кнопка на миникарте в стиле LibDBIcon
-- ============================================================
-- Круглая кнопка 31x31 на краю миникарты: фон и ободок Blizzard,
-- внутри — компактная иконка аддона 20x20 (media/minimap_icon.tga,
-- отдельный TGA 64x64 RGBA). Крупный исходник icon.tga не используется.
-- Кнопка перетаскивается по краю миникарты; угол в
-- градусах хранится в auction.db.minimap.position.angle. Позиция
-- учитывает форму миникарты (GetMinimapShape, если клиент её даёт).
--
-- ЛКМ — открыть/закрыть главное окно, ПКМ — настройки.
-- ============================================================

local BUTTON_SIZE = 31
local ICON_SIZE = 20
local ICON_CROP = 0.04          -- обычное состояние чуть обрезает края иконки
local BUTTON_MARGIN = 5         -- выступ кнопки за полуширину/полувысоту миникарты
local DEFAULT_ANGLE = 0
local ICON_TEXTURE = "Interface\\AddOns\\EPBossAuction\\media\\minimap_icon.tga"

-- Какие квадранты миникарты круглые: {низ-право, низ-лево, верх-лево, верх-право}.
-- Та же раскладка форм, что использует LibDBIcon-1.0: у квадратных и
-- угловатых миникарт кнопку нельзя загонять в острый угол.
local MINIMAP_SHAPES = {
    ROUND = { true, true, true, true },
    SQUARE = { false, false, false, false },
    ["CORNER-TOPLEFT"] = { false, false, false, true },
    ["CORNER-TOPRIGHT"] = { false, false, true, false },
    ["CORNER-BOTTOMLEFT"] = { false, true, false, false },
    ["CORNER-BOTTOMRIGHT"] = { true, false, false, false },
    ["SIDE-LEFT"] = { false, true, false, true },
    ["SIDE-RIGHT"] = { true, false, true, false },
    ["SIDE-TOP"] = { false, false, true, true },
    ["SIDE-BOTTOM"] = { true, true, false, false },
    ["TRICORNER-TOPLEFT"] = { false, true, true, true },
    ["TRICORNER-TOPRIGHT"] = { true, false, true, true },
    ["TRICORNER-BOTTOMLEFT"] = { true, true, false, true },
    ["TRICORNER-BOTTOMRIGHT"] = { true, true, true, false },
}

-- Ставит кнопку на угол angleDeg относительно центра миникарты. Для круглых
-- квадрантов — по эллипсу (полуширина/полувысота + запас), для угловатых —
-- с ограничением по квадрату, как в LibDBIcon.
local function PositionButton(button, angleDeg)
    local angle = math.rad(tonumber(angleDeg) or DEFAULT_ANGLE)
    local x, y, q = math.cos(angle), math.sin(angle), 1
    if x < 0 then q = q + 1 end
    if y > 0 then q = q + 2 end

    local shape = (GetMinimapShape and GetMinimapShape()) or "ROUND"
    local quadTable = MINIMAP_SHAPES[shape] or MINIMAP_SHAPES.ROUND
    local w = (Minimap:GetWidth() / 2) + BUTTON_MARGIN
    local h = (Minimap:GetHeight() / 2) + BUTTON_MARGIN

    if quadTable[q] then
        x, y = x * w, y * h
    else
        local diagW = math.sqrt(2 * w * w) - 10
        local diagH = math.sqrt(2 * h * h) - 10
        x = math.max(-w, math.min(x * diagW, w))
        y = math.max(-h, math.min(y * diagH, h))
    end

    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- Куда прикрепить подсказку, чтобы она не улетала за край экрана: в
-- зависимости от положения кнопки относительно центра UIParent.
local function GetTooltipAnchor(button)
    local x, y = button:GetCenter()
    if not x or not y then return "ANCHOR_LEFT" end
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local hside = (x > w * 2 / 3) and "RIGHT" or (x < w / 3) and "LEFT" or ""
    local vside = (y > h / 2) and "TOP" or "BOTTOM"
    return vside..hside, (vside == "TOP" and "BOTTOM" or "TOP")..hside
end

-- Создаёт кнопку на миникарте один раз; повторный вызов только
-- перечитывает настройки и позицию.
function auction:CreateMinimapButton()
    if self.minimapButton then
        self:UpdateMinimapButton()
        return
    end

    local button = CreateFrame("Button", "EPBAMinimapButton", Minimap)
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

    -- Стандартная «обвязка» кнопки миникарты: фон, ободок и иконка.
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("TOPLEFT", 7, -5)
    button.background = background

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")
    button.border = border

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetTexture(ICON_TEXTURE)
    -- Центрируем по внутреннему кругу-фону: иконка заполняет его почти
    -- целиком (в LibDBIcon она 17 px и выглядит мельче из-за прозрачных краёв).
    icon:SetPoint("CENTER", background, "CENTER", 0, 0)
    button.icon = icon

    -- Слегка приближаем иконку в обычном состоянии; при нажатии показываем
    -- её целиком (как у LibDBIcon). Так кнопка визуально отзывается на клик.
    local function SetIconPressed(pressed)
        local pad = pressed and 0 or ICON_CROP
        icon:SetTexCoord(pad, 1 - pad, pad, 1 - pad)
    end
    SetIconPressed(false)
    button:SetScript("OnMouseDown", function() SetIconPressed(true) end)
    button:SetScript("OnMouseUp", function() SetIconPressed(false) end)

    local isDragging = false
    local function UpdateDrag(self)
        local mx, my = Minimap:GetCenter()
        local px, py = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        if not mx or not my or not px or not py or not scale or scale == 0 then return end
        px, py = px / scale, py / scale

        local angle = math.deg(math.atan2(py - my, px - mx)) % 360
        local position = auction.db.minimap.position
        if type(position) ~= "table" then
            position = { angle = angle }
            auction.db.minimap.position = position
        end
        position.angle = angle
        auction.minimapButtonPosition = position
        PositionButton(self, angle)
    end

    button:SetScript("OnDragStart", function(self)
        isDragging = true
        GameTooltip:Hide()
        self:SetScript("OnUpdate", UpdateDrag)
    end)
    button:SetScript("OnDragStop", function(self)
        isDragging = false
        self:SetScript("OnUpdate", nil)
        SetIconPressed(false)
        auction:SaveSettings()
    end)

    -- Клики: ЛКМ — главное окно, ПКМ — сразу вкладка «Настройки».
    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            if auction.OpenOptions then auction:OpenOptions() end
            return
        end
        if not auction.frame then return end
        if auction.frame:IsShown() then
            auction.frame:Hide()
        else
            auction.frame:Show()
        end
    end)

    button:SetScript("OnEnter", function(self)
        if isDragging then return end
        local point, relativePoint = GetTooltipAnchor(self)
        GameTooltip:SetOwner(self, "ANCHOR_NONE")
        if relativePoint then
            GameTooltip:SetPoint(point, self, relativePoint, 0, 0)
        else
            GameTooltip:SetOwner(self, point)
        end
        GameTooltip:AddLine("EP Boss Auction")
        GameTooltip:AddLine("ЛКМ — открыть или закрыть окно", 0.5, 1, 0.5)
        GameTooltip:AddLine("ПКМ — настройки", 0.5, 1, 0.5, true)
        GameTooltip:AddLine("Перетащите кнопку, чтобы изменить положение", 0.7, 0.7, 0.7, true)
        if auction:IsLootMaster() then
            GameTooltip:AddLine("Вы — лутмастер", 1, 0.82, 0)
        elseif auction.bidsLocked then
            GameTooltip:AddLine("Ставки закрыты", 1, 0.38, 0.32)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    self.minimapButton = button
    self:UpdateMinimapButton()
    self:Debug("Кнопка миникарты создана")
end

-- Применяет настройки кнопки (показ/скрытие и сохранённый угол). Зовётся из
-- ApplySettings после сброса настроек/позиции и при создании кнопки.
function auction:UpdateMinimapButton()
    local button = self.minimapButton
    if not button then return end
    local minimapSettings = self.db and self.db.minimap
    if not minimapSettings or minimapSettings.show == false then
        button:Hide()
        return
    end
    if type(minimapSettings.position) ~= "table" then
        minimapSettings.position = { angle = DEFAULT_ANGLE }
    end
    self.minimapButtonPosition = minimapSettings.position
    button:Show()
    PositionButton(button, minimapSettings.position.angle or DEFAULT_ANGLE)
end
