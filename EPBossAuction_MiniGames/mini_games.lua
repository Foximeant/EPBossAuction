local auction = EPBossAuction

-- Общий экран мини-игр. Каждая игра подключается отдельным аддоном
-- и регистрирует свой экран через RegisterMiniGame().
auction.miniGames = auction.miniGames or {}
local gameOrder = {}

local function SortGames()
    table.sort(gameOrder, function(a, b)
        local left, right = auction.miniGames[a], auction.miniGames[b]
        if (left.order or 50) ~= (right.order or 50) then
            return (left.order or 50) < (right.order or 50)
        end
        return (left.title or a) < (right.title or b)
    end)
end

function auction:RegisterMiniGame(def)
    if type(def) ~= "table" or type(def.key) ~= "string"
        or type(def.title) ~= "string" or type(def.create) ~= "function" then
        return false
    end
    if self.miniGames[def.key] then return false end
    self.miniGames[def.key] = def
    table.insert(gameOrder, def.key)
    SortGames()
    if self.miniGamesPanel then self:RefreshMiniGamesList() end
    return true
end

local function MakeMiniGameButton(self, parent, title, desc, width, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 68)
    button:SetText("")
    if self.SkinButton then self:SkinButton(button) end

    local heading = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT", button, "TOPLEFT", 12, -9)
    heading:SetWidth(width - 24)
    heading:SetJustifyH("LEFT")
    heading:SetText(title)

    local detail = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    detail:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -5)
    detail:SetWidth(width - 24)
    detail:SetJustifyH("LEFT")
    detail:SetText(desc or "")

    button:SetScript("OnClick", onClick)
    button.heading = heading
    button.detail = detail
    return button
end

function auction:CreateMiniGamesPanel(frame)
    if self.miniGamesPanel then return self.miniGamesPanel end

    local panel = CreateFrame("Frame", "EPBossAuctionMiniGamesPanel", frame)
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", 15, -44)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 14)
    if self.SkinPanel then self:SkinPanel(panel) end
    panel:Hide()
    self.miniGamesPanel = panel

    local header = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -10)
    header:SetText("Мини-Игры")

    local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -7)
    hint:SetWidth(650)
    hint:SetJustifyH("LEFT")
    hint:SetText("Выберите игру. Каждый режим подключается отдельным модулем и может обновляться независимо.")

    local list = CreateFrame("Frame", nil, panel)
    list:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -12)
    list:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 10)
    self.miniGamesList = list
    self.miniGamesRows = {}

    local page = CreateFrame("Frame", "EPBossAuctionMiniGamePage", panel)
    page:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -8)
    page:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
    page:Hide()
    self.miniGamesPage = page

    local back = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    back:SetSize(132, 24)
    back:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
    back:SetText("← К списку игр")
    if self.SkinButton then self:SkinButton(back) end
    back:SetScript("OnClick", function() auction:BackToMiniGames() end)
    self.miniGamesBackButton = back

    local pageTitle = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    pageTitle:SetPoint("LEFT", back, "RIGHT", 12, 0)
    pageTitle:SetText("")
    self.miniGamesPageTitle = pageTitle

    local content = CreateFrame("Frame", "EPBossAuctionMiniGameContent", page)
    content:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -34)
    content:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    self.miniGamesContent = content

    panel:SetScript("OnShow", function()
        auction:RefreshMiniGamesList()
        if auction.activeMiniGame and auction.miniGamesPage then
            auction.miniGamesList:Hide()
            auction.miniGamesPage:Show()
            local def = auction.miniGames[auction.activeMiniGame]
            if def and def.onShow then def.onShow() end
        else
            auction.miniGamesPage:Hide()
            auction.miniGamesList:Show()
        end
    end)

    self:RefreshMiniGamesList()
    return panel
end

function auction:RefreshMiniGamesList()
    if not self.miniGamesList then return end
    local width = math.max(300, (self.miniGamesPanel:GetWidth() or 720) - 40)
    local visible = 0

    if #gameOrder == 0 then
        if not self.miniGamesEmpty then
            self.miniGamesEmpty = self.miniGamesList:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            self.miniGamesEmpty:SetPoint("TOPLEFT", self.miniGamesList, "TOPLEFT", 4, -8)
            self.miniGamesEmpty:SetText("Игровые модули пока не установлены.")
        end
        self.miniGamesEmpty:Show()
    elseif self.miniGamesEmpty then
        self.miniGamesEmpty:Hide()
    end

    for _, key in ipairs(gameOrder) do
        local def = self.miniGames[key]
        visible = visible + 1
        local button = self.miniGamesRows[visible]
        if not button then
            button = MakeMiniGameButton(self, self.miniGamesList, "", "", width, function() end)
            self.miniGamesRows[visible] = button
        end
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", self.miniGamesList, "TOPLEFT", 0, -((visible - 1) * 78))
        button:SetWidth(width)
        button.heading:SetText(def.title)
        button.detail:SetText(def.description or "")
        button:SetScript("OnClick", function() auction:OpenMiniGame(key) end)
        button:Show()
    end

    for i = visible + 1, #self.miniGamesRows do
        self.miniGamesRows[i]:Hide()
    end
end

function auction:OpenMiniGame(key)
    local def = self.miniGames and self.miniGames[key]
    if not def or not self.miniGamesPanel then return false end

    if self.frame then
        if not self.frame:IsShown() then self.frame:Show() end
        if self.activeTab ~= "minigames" then self:ShowMainTab("minigames") end
    end

    self.activeMiniGame = key
    self.miniGamesList:Hide()
    self.miniGamesPageTitle:SetText(def.title)
    self.miniGamesPage:Show()

    local panel = def.getPanel and def.getPanel() or def.panel
    if not panel then
        local ok, created = pcall(def.create, self.miniGamesContent)
        if not ok then
            self:Say("Не удалось открыть игру «"..def.title.."»: "..tostring(created), true)
            self:BackToMiniGames()
            return false
        end
        panel = created or (def.getPanel and def.getPanel()) or nil
        def.panel = panel
    end

    if panel and panel.Show then panel:Show() end
    if def.onShow then def.onShow() end
    return true
end

function auction:BackToMiniGames()
    local def = self.activeMiniGame and self.miniGames[self.activeMiniGame]
    local panel = def and (def.getPanel and def.getPanel() or def.panel)
    if panel and panel.Hide then panel:Hide() end
    self.activeMiniGame = nil
    if self.miniGamesPage then self.miniGamesPage:Hide() end
    if self.miniGamesList then self.miniGamesList:Show() end
    self:RefreshMiniGamesList()
end

function auction:OpenMiniGames()
    if self.frame then
        if not self.frame:IsShown() then self.frame:Show() end
        self:ShowMainTab("minigames")
    end
    self:BackToMiniGames()
end
