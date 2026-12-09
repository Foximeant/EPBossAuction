-- ============================================================
-- kazik_slot.lua — подпольное казино: однорукий бандит
-- Совместимо с WoW 3.3.5a / Lua 5.1.
-- Первый этап: интерфейс и математика автомата. Денежные операции
-- намеренно не выполняются до подключения авторитетного банка Илну.
-- ============================================================

local auction = EPBossAuction
if not auction then return end

auction.kazik = auction.kazik or {}
local kazik = auction.kazik
kazik.slot = kazik.slot or {}

local slot = kazik.slot
slot.symbols = {
    { id = "cherry", label = "ВИШНЯ", weight = 4000, payout = 6 },
    { id = "lemon",  label = "ЛИМОН", weight = 3000, payout = 10 },
    { id = "grape",  label = "ВИНОГРАД", weight = 2000, payout = 20 },
    { id = "bell",   label = "КОЛОКОЛ", weight = 800,  payout = 80 },
    { id = "seven",  label = "СЕМЁРКА", weight = 200,  payout = 300 },
}
slot.houseEdgeTarget = 0.1426 -- теоретическое преимущество казино около 14,26%

local function RollSymbol()
    local roll = math.random(1, 10000)
    local total = 0
    for _, symbol in ipairs(slot.symbols) do
        total = total + symbol.weight
        if roll <= total then return symbol end
    end
    return slot.symbols[1]
end

function slot:Spin(bet)
    bet = tonumber(bet)
    if not bet or bet < 1 or bet > 1000000 or bet ~= math.floor(bet) then
        return nil, "Ставка должна быть целым числом от 1 до 1 000 000 МК."
    end

    local a, b, c = RollSymbol(), RollSymbol(), RollSymbol()
    local payout = 0
    if a.id == b.id and b.id == c.id then
        payout = bet * a.payout
    end

    return {
        reels = { a, b, c },
        bet = bet,
        payout = payout,
        net = payout - bet,
        won = payout > 0,
    }
end

local function MakeText(parent, text, size, x, y, width, height)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOP", parent, "TOP", x, y)
    fs:SetWidth(width or 400)
    fs:SetHeight(height or 24)
    fs:SetJustifyH("CENTER")
    fs:SetText(text)
    if size then fs:SetFont("Fonts\\FRIZQT__.TTF", size, "OUTLINE") end
    return fs
end

local function MakeButton(parent, label, width, height, x, y, callback)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, height)
    button:SetPoint("CENTER", parent, "CENTER", x, y)
    button:SetText(label)
    button:SetScript("OnClick", callback)
    return button
end

function slot:CreateWindow()
    if self.frame then return self.frame end

    local frame = CreateFrame("Frame", "EPBAKazikSlotFrame", UIParent)
    frame:SetSize(480, 350)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(f) f:StartMoving() end)
    frame:SetScript("OnDragStop", function(f) f:StopMovingOrSizing() end)
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 11, top = 11, bottom = 11 },
    })
    if auction.SetupWindow then auction:SetupWindow(frame) end

    MakeText(frame, "|cffffd700КАБИНЕТ ИЛНУ|r", 22, 0, -28, 420, 30)
    MakeText(frame, "ОДНОРУКИЙ БАНДИТ", 15, 0, -61, 420, 24)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -5)

    local reels = {}
    local reelX = { -125, 0, 125 }
    for i = 1, 3 do
        local panel = CreateFrame("Frame", nil, frame)
        panel:SetSize(112, 82)
        panel:SetPoint("CENTER", frame, "CENTER", reelX[i], 28)
        panel:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = false, edgeSize = 12,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        panel:SetBackdropColor(0.035, 0.045, 0.07, 1)
        local label = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("CENTER")
        label:SetWidth(104)
        label:SetFont("Fonts\\FRIZQT__.TTF", 15, "OUTLINE")
        label:SetText("♦")
        reels[i] = label
    end
    self.reelLabels = reels

    MakeText(frame, "СТАВКА В МИКЕЛИНАКОИНАХ", 12, 0, -48, 400, 20)
    local bet = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    bet:SetSize(90, 28)
    bet:SetPoint("CENTER", frame, "CENTER", 0, -82)
    bet:SetAutoFocus(false)
    bet:SetNumeric(true)
    bet:SetMaxLetters(7)
    bet:SetText("10")
    self.betInput = bet

    self.status = MakeText(frame, "Сделайте ставку и испытайте удачу.", 12, 0, -126, 430, 24)
    self.payoutText = MakeText(frame, "ТРИ ОДИНАКОВЫХ СИМВОЛА = ВЫПЛАТА", 11, 0, -153, 430, 20)

    self.spinButton = MakeButton(frame, "КРУТИТЬ", 150, 34, 0, -116, function()
        self:OnSpin()
    end)

    MakeText(frame, "|cffffcc66ТЕСТОВЫЙ РЕЖИМ|r\nСтавки условные: МК не имеют реальной ценности. Ничего не списывается, не начисляется, не выигрывается и не теряется.", 9, 0, -201, 438, 34)

    local paytable = "ВИШНЯ x6   ЛИМОН x10   ВИНОГРАД x20   КОЛОКОЛ x80   СЕМЁРКА x300"
    MakeText(frame, paytable, 9, 0, -236, 440, 28)

    self.frame = frame
    table.insert(UISpecialFrames, "EPBAKazikSlotFrame")
    frame:Hide()
    return frame
end

function slot:FinishSpin(result)
    for i = 1, 3 do
        self.reelLabels[i]:SetText(result.reels[i].label)
    end

    if result.won then
        self.status:SetText("|cff55ff55ВЫПЛАТА: "..result.payout.." МК!|r")
    else
        self.status:SetText("|cffff7777Сегодня банк Илну улыбается.|r")
    end
    self.payoutText:SetText("Ставка: "..result.bet.." МК   |   Выплата: "..result.payout.." МК")
    if self.spinButton then self.spinButton:Enable() end
    if self.frame then self.frame:SetScript("OnUpdate", nil) end
    self.isSpinning = false
    auction:Debug("Kazik slot demo: bet="..result.bet..", payout="..result.payout)
end

function slot:OnSpin()
    if self.isSpinning then return end
    local bet = tonumber(self.betInput and self.betInput:GetText())
    local result, err = self:Spin(bet)
    if not result then
        self.status:SetText("|cffff5555"..tostring(err).."|r")
        return
    end

    self.isSpinning = true
    self.pendingResult = result
    self.animationElapsed = 0
    self.animationTicks = 0
    if self.spinButton then self.spinButton:Disable() end
    self.status:SetText("|cffffd700Барабаны вращаются...|r")

    -- Короткая локальная анимация. Итог уже рассчитан один раз и не
    -- меняется во время прокрутки.
    self.frame:SetScript("OnUpdate", function(frame, elapsed)
        self.animationElapsed = self.animationElapsed + elapsed
        if self.animationElapsed < 0.07 then return end
        self.animationElapsed = self.animationElapsed - 0.07
        self.animationTicks = self.animationTicks + 1

        for i = 1, 3 do
            local symbol = RollSymbol()
            self.reelLabels[i]:SetText(symbol.label)
        end

        if self.animationTicks >= 18 then
            self:FinishSpin(self.pendingResult)
            self.pendingResult = nil
        end
    end)
end

function slot:Toggle()
    local frame = self:CreateWindow()
    if frame:IsShown() then frame:Hide() else frame:Show() end
end

-- Официального входа пока нет. Окно доступно только внутреннему
-- коду казино; способ открытия будет добавлен отдельным обновлением.

-- Не используем глобальный math.randomseed повторно: не вмешиваемся
-- в генераторы случайных чисел других модулей/аддонов.
