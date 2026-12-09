-- ============================================================
-- kazik_wallet.lua - кошелёк и касса The Silver Fang
-- WoW 3.3.5a / Lua 5.1
--
-- Локальный интерфейс МК. До появления авторитетного сетевого
-- банка все изменения доступны только владельцам и сохраняются
-- в SavedVariables их клиента. Игровые ставки не подключены.
-- ============================================================

local auction = EPBossAuction
if not auction or not auction.kazik then return end

local kazik = auction.kazik
kazik.wallet = kazik.wallet or {}
local wallet = kazik.wallet
local bank = kazik.bank

local function FormatAmount(value)
    value = math.floor(tonumber(value) or 0)
    local text = tostring(math.abs(value))
    local formatted = text:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", "")
    if value < 0 then formatted = "-" .. formatted end
    return formatted .. " МК"
end

local function MakeText(parent, text, size, x, y, width, height, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOP", parent, "TOP", x, y)
    fs:SetWidth(width or 420)
    fs:SetHeight(height or 22)
    fs:SetJustifyH(justify or "CENTER")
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
    if auction.SkinButton then auction:SkinButton(button) end
    return button
end

local function MakeInput(parent, width, height, x, y, numeric, maxLetters)
    local input = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    input:SetSize(width, height)
    input:SetPoint("CENTER", parent, "CENTER", x, y)
    input:SetAutoFocus(false)
    input:SetMaxLetters(maxLetters or 48)
    if numeric then input:SetNumeric(true) end
    if auction.SkinInput then auction:SkinInput(input) end
    return input
end

local function AddLedgerLine(parent, y, entry)
    local sign = entry.delta >= 0 and "+" or ""
    local color = entry.delta >= 0 and "|cff7fd6a5" or "|cffff8585"
    local when = entry.time and entry.time > 0 and date and date("%d.%m %H:%M", entry.time) or "--"
    local line = MakeText(parent,
        when .. "  " .. tostring(entry.player) .. "  " ..
        color .. sign .. FormatAmount(entry.delta) .. "|r  " ..
        tostring(entry.reason or ""),
        10, 0, y, 440, 19, "LEFT")
    line:SetJustifyV("MIDDLE")
    return line
end

function wallet:Refresh()
    if not self.frame or not bank or not bank.data then return end

    local playerKey = kazik:GetPlayerKey("player") or "unknown"
    self.balance:SetText(FormatAmount(bank:GetBalance(playerKey)))
    self.playerName:SetText(playerKey)

    for _, line in ipairs(self.ledgerLines or {}) do
        line:Hide()
    end
    self.ledgerLines = {}

    local entries = bank:GetLedger(5)
    if #entries == 0 then
        self.ledgerEmpty:Show()
    else
        self.ledgerEmpty:Hide()
        for i = #entries, 1, -1 do
            local entry = entries[i]
            table.insert(self.ledgerLines, AddLedgerLine(self.frame, -220 - (#self.ledgerLines * 21), entry))
        end
    end

    local owner = bank:CanManage()
    if owner and self.treasury then
        local stats = bank:GetStats()
        self.treasury:SetText("В обороте: " .. FormatAmount(stats.totalSupply) .. " · счетов: " .. tostring(stats.accounts))
    end
    if owner then
        self.adminPanel:Show()
        self.ownerNotice:Hide()
    else
        self.adminPanel:Hide()
        self.ownerNotice:Show()
    end
end

function wallet:AdminAction(operation)
    if not bank:CanManage() then
        self.message:SetText("|cffff7777Недостаточно полномочий.|r")
        return
    end

    local target = self.targetInput:GetText()
    local amount = tonumber(self.amountInput:GetText())
    local reason = self.reasonInput:GetText()
    if not target or target == "" or not amount or amount < 1 or amount ~= math.floor(amount) then
        self.message:SetText("|cffff7777Укажите персонажа и целую положительную сумму.|r")
        return
    end
    if reason == "" then reason = "Операция кассы The Silver Fang" end

    local ok, balanceOrError
    if operation == "credit" then
        ok, balanceOrError = bank:Credit(target, amount, reason)
    else
        ok, balanceOrError = bank:Debit(target, amount, reason)
    end

    if ok then
        self.message:SetText("|cff7fd6a5Операция проведена. Новый баланс: " .. FormatAmount(balanceOrError) .. "|r")
        self.amountInput:SetText("")
        self.reasonInput:SetText("")
        self:Refresh()
    else
        self.message:SetText("|cffff7777" .. tostring(balanceOrError) .. "|r")
    end
end

function wallet:CreateWindow()
    if self.frame then return self.frame end

    local frame = CreateFrame("Frame", "EPBAKazikWalletFrame", UIParent)
    frame:SetSize(520, 520)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(f) f:StartMoving() end)
    frame:SetScript("OnDragStop", function(f) f:StopMovingOrSizing() end)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        tile = false, edgeSize = 2,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    frame:SetBackdropColor(0.025, 0.04, 0.065, 0.98)
    frame:SetBackdropBorderColor(0.48, 0.62, 0.72, 1)
    if auction.SetupWindow then auction:SetupWindow(frame) end

    MakeText(frame, "|cffc8dce8THE SILVER FANG|r", 20, 0, -22, 470, 27)
    MakeText(frame, "|cff91b8cfМИКЕЛИНАКОИН|r", 13, 0, -51, 470, 22)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -5)

    local balancePanel = CreateFrame("Frame", nil, frame)
    balancePanel:SetSize(450, 86)
    balancePanel:SetPoint("TOP", frame, "TOP", 0, -83)
    balancePanel:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        tile = false, edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    balancePanel:SetBackdropColor(0.055, 0.085, 0.12, 1)
    balancePanel:SetBackdropBorderColor(0.28, 0.43, 0.55, 1)

    MakeText(balancePanel, "ВАШ КОШЕЛЁК", 10, 0, -10, 420, 18)
    self.balance = MakeText(balancePanel, "0 МК", 25, 0, -32, 420, 30)
    self.playerName = MakeText(balancePanel, "персонаж", 9, 0, -62, 420, 16)

    MakeText(frame, "|cffc8dce8ПОСЛЕДНИЕ ОПЕРАЦИИ|r", 11, 0, -185, 440, 20)
    self.ledgerEmpty = MakeText(frame, "Операций пока нет.", 10, 0, -220, 440, 20)
    self.ledgerLines = {}

    self.adminPanel = CreateFrame("Frame", nil, frame)
    self.adminPanel:SetSize(460, 132)
    self.adminPanel:SetPoint("BOTTOM", frame, "BOTTOM", 0, 43)
    self.adminPanel:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        tile = false, edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    self.adminPanel:SetBackdropColor(0.045, 0.065, 0.09, 1)
    self.adminPanel:SetBackdropBorderColor(0.28, 0.43, 0.55, 1)
    MakeText(self.adminPanel, "|cffc8dce8КАССА ХОЗЯЙКИ|r", 10, -145, -8, 150, 18)
    self.treasury = MakeText(self.adminPanel, "В обороте: 0 МК", 9, 125, -8, 250, 18)

    self.targetInput = MakeInput(self.adminPanel, 190, 24, -112, 28, false, 96)
    self.targetInput:SetText("")
    self.targetInput:SetTextInsets(6, 6, 0, 0)

    self.amountInput = MakeInput(self.adminPanel, 100, 24, 48, 28, true, 10)
    self.amountInput:SetText("")
    self.amountInput:SetTextInsets(6, 6, 0, 0)

    self.reasonInput = MakeInput(self.adminPanel, 300, 24, -65, -3, false, 160)
    self.reasonInput:SetText("")
    self.reasonInput:SetTextInsets(6, 6, 0, 0)

    MakeText(self.adminPanel, "Имя@Sirus x5", 8, -112, 47, 180, 14)
    MakeText(self.adminPanel, "Сумма", 8, 48, 47, 90, 14)
    MakeText(self.adminPanel, "Причина операции", 8, -65, 16, 290, 14)

    MakeButton(self.adminPanel, "НАЧИСЛИТЬ", 130, 25, -75, -43, function()
        self:AdminAction("credit")
    end)
    MakeButton(self.adminPanel, "СПИСАТЬ", 130, 25, 75, -43, function()
        self:AdminAction("debit")
    end)

    self.ownerNotice = MakeText(frame,
        "|cff8fa7b8Управление выпуском МК доступно только хозяйкам казино.|r",
        9, 0, -410, 460, 20)

    self.message = MakeText(frame, "", 9, 0, -465, 470, 20)
    MakeText(frame, "|cffffcc66ТЕСТОВЫЙ РЕЖИМ: МК условны и не имеют реальной ценности.|r\nБаланс и операции локальные, не влияют на игровые ресурсы и не дают реального выигрыша или потери.",
        8, 0, -488, 470, 26)

    self.frame = frame
    table.insert(UISpecialFrames, "EPBAKazikWalletFrame")
    frame:Hide()
    return frame
end

function wallet:Toggle()
    if not kazik:IsReady() or not bank or not bank.data then return end
    local frame = self:CreateWindow()
    if frame:IsShown() then
        frame:Hide()
    else
        self:Refresh()
        frame:Show()
    end
end

