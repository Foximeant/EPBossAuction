-- ============================================================
-- kazik_fang.lua - «Клык удачи» для The Silver Fang
-- WoW 3.3.5a / Lua 5.1
--
-- Три закрытые карты: крупный выигрыш, возврат ставки или проигрыш.
-- Пока работает только в демо-режиме: МК не списываются и не
-- начисляются. Официального способа входа намеренно нет.
-- ============================================================

local auction = EPBossAuction
if not auction then return end

auction.kazik = auction.kazik or {}
local kazik = auction.kazik
kazik.fang = kazik.fang or {}
local fang = kazik.fang

fang.MIN_BET = 1
fang.MAX_BET = 1000000
fang.WIN_MULTIPLIER = 1.8 -- итоговая выплата, включая ставку
fang.REFUND_MULTIPLIER = 1
fang.houseEdge = 1 - ((fang.WIN_MULTIPLIER + fang.REFUND_MULTIPLIER) / 3)

local OUTCOMES = {
    { id = "fang", title = "СЕРЕБРЯНЫЙ КЛЫК", description = "Большой выигрыш!", multiplier = fang.WIN_MULTIPLIER },
    { id = "silver", title = "СЕРЕБРО", description = "Ставка возвращена.", multiplier = fang.REFUND_MULTIPLIER },
    { id = "shadow", title = "ТЕНЬ", description = "На этот раз удача отвернулась.", multiplier = 0 },
}

local function Shuffle(source)
    local result = {}
    for i = 1, #source do result[i] = source[i] end
    for i = #result, 2, -1 do
        local j = math.random(1, i)
        result[i], result[j] = result[j], result[i]
    end
    return result
end

function fang:Play(bet, choice)
    bet = tonumber(bet)
    choice = tonumber(choice)
    if not bet or bet ~= math.floor(bet) or bet < self.MIN_BET or bet > self.MAX_BET then
        return nil, "Ставка должна быть целым числом от 1 до 1 000 000 МК."
    end
    if not choice or choice ~= math.floor(choice) or choice < 1 or choice > 3 then
        return nil, "Выберите одну из трёх карт."
    end

    local cards = Shuffle(OUTCOMES)
    local outcome = cards[choice]
    local payout = math.floor(bet * outcome.multiplier)

    return {
        bet = bet,
        choice = choice,
        cards = cards,
        outcome = outcome,
        payout = payout,
        net = payout - bet,
        won = payout > bet,
        refunded = payout == bet,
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

function fang:CreateWindow()
    if self.frame then return self.frame end

    local frame = CreateFrame("Frame", "EPBAKazikFangFrame", UIParent)
    frame:SetSize(500, 370)
    frame:SetPoint("CENTER")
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

    MakeText(frame, "|cffffd700THE SILVER FANG|r", 21, 0, -27, 450, 28)
    MakeText(frame, "КЛЫК УДАЧИ", 16, 0, -57, 450, 24)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -5)

    MakeText(frame, "Под одной картой скрыт серебряный клык. Найдёте его?", 12, 0, -88, 450, 24)
    MakeText(frame, "СТАВКА В МИКЕЛИНАКОИНАХ", 11, 0, -119, 420, 20)

    local bet = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    bet:SetSize(100, 28)
    bet:SetPoint("CENTER", frame, "CENTER", 0, 65)
    bet:SetAutoFocus(false)
    bet:SetNumeric(true)
    bet:SetMaxLetters(7)
    bet:SetText("10")
    self.betInput = bet

    self.cardButtons = {}
    local cardX = { -145, 0, 145 }
    for i = 1, 3 do
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(122, 104)
        button:SetPoint("CENTER", frame, "CENTER", cardX[i], -25)
        button:SetText("|cffc0c0c0✦|r\n\n|cffffffffКАРТА "..i.."|r")
        button:SetScript("OnClick", function()
            self:Choose(i)
        end)
        self.cardButtons[i] = button
    end

    self.status = MakeText(frame, "Выберите карту.", 12, 0, -105, 450, 25)
    self.detail = MakeText(frame, "Клык: x1,8   |   Серебро: возврат   |   Тень: проигрыш", 10, 0, -134, 460, 24)
    self.resetButton = MakeButton(frame, "НОВЫЙ РАУНД", 145, 30, 0, -160, function()
        self:ResetRound()
    end)
    self.resetButton:Hide()

    MakeText(frame, "|cffffcc66ТЕСТОВЫЙ РЕЖИМ|r\nСтавки условные: МК не имеют реальной ценности. Ничего не списывается, не начисляется, не выигрывается и не теряется.", 9, 0, -201, 468, 34)
    MakeText(frame, "Теоретическое преимущество казино: 6,67%", 9, 0, -230, 460, 20)

    self.frame = frame
    table.insert(UISpecialFrames, "EPBAKazikFangFrame")
    frame:Hide()
    return frame
end

function fang:ResetRound()
    self.result = nil
    self.status:SetText("Выберите карту.")
    self.detail:SetText("Клык: x1,8   |   Серебро: возврат   |   Тень: проигрыш")
    self.resetButton:Hide()
    for i = 1, 3 do
        local button = self.cardButtons[i]
        button:Enable()
        button:SetText("|cffc0c0c0✦|r\n\n|cffffffffКАРТА "..i.."|r")
    end
end

function fang:Choose(index)
    if self.result then return end
    local bet = tonumber(self.betInput and self.betInput:GetText())
    local result, err = self:Play(bet, index)
    if not result then
        self.status:SetText("|cffff5555"..tostring(err).."|r")
        return
    end

    self.result = result
    for i = 1, 3 do
        local card = result.cards[i]
        local label = card.title
        if card.id == "fang" then
            label = "|cffffd700"..label.."|r"
        elseif card.id == "silver" then
            label = "|cffc0c0c0"..label.."|r"
        else
            label = "|cff888888"..label.."|r"
        end
        self.cardButtons[i]:SetText(label.."\n\n"..card.description)
        self.cardButtons[i]:Disable()
    end

    if result.won then
        self.status:SetText("|cff55ff55Вы нашли Клык! Выплата: "..result.payout.." МК.|r")
    elseif result.refunded then
        self.status:SetText("|cffc0c0c0Серебро возвращает вашу ставку: "..result.payout.." МК.|r")
    else
        self.status:SetText("|cffff7777Тень забрала ставку. Удача ещё вернётся.|r")
    end
    self.detail:SetText("Ставка: "..result.bet.." МК   |   Выплата: "..result.payout.." МК   |   Итог: "..result.net.." МК")
    self.resetButton:Show()
    auction:Debug("Kazik Fang demo: bet="..result.bet..", outcome="..result.outcome.id..", payout="..result.payout)
end

function fang:Toggle()
    local frame = self:CreateWindow()
    if frame:IsShown() then frame:Hide() else frame:Show() end
end

-- Внутренний Toggle существует для будущего входа из общего интерфейса.
-- Slash-команд, кнопок меню и иных официальных точек входа здесь нет.
