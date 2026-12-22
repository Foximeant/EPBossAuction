local auction = EPBossAuction
if not auction then return end

-- ============================================================
-- games.lua — реестр мини-игр и экран выбора игры
-- ============================================================
-- Каждая игра лежит в своей подпапке модуля. Последний файл игры вызывает
--   auction:RegisterGame({
--       key = "chess", title = "Шахматы", desc = "пояснение на карточке", order = 10,
--       icon = "Interface\\...", iconCoords = { l, r, t, b },   -- iconCoords необязателен
--       create = function(parent) return panel end,  -- построить скрытую панель игры на всё parent
--       onShow = function() end,                     -- после показа панели
--       getStatus = function() return "строка" end,  -- подпись на карточке (например, идёт партия)
--       onCombat = function(inCombat) end,
--       onLogout = function() end,
--   })
-- Файлы игры добавляются в .toc модуля между games.lua и module.lua.
-- ============================================================

local CARD_W, CARD_H, CARD_GAP, COLUMNS = 180, 170, 14, 3

auction.games = {}       -- key -> def
local gameOrder = {}     -- defs по возрастанию order

function auction:RegisterGame(def)
    if type(def) ~= "table" or not def.key or self.games[def.key] then return end
    self.games[def.key] = def
    gameOrder[#gameOrder + 1] = def
    table.sort(gameOrder, function(a, b)
        local oa, ob = a.order or 50, b.order or 50
        if oa ~= ob then return oa < ob end
        return a.key < b.key
    end)
end

-- Зовёт def[method] у всех игр (колбэки ядра из module.lua).
function auction:ForEachGame(method, ...)
    for _, def in ipairs(gameOrder) do
        if def[method] then def[method](...) end
    end
end

local function CreateCard(self, lobby, def, index)
    local c = self.theme.colors
    local card = CreateFrame("Button", nil, lobby)
    card:SetSize(CARD_W, CARD_H)
    local column = (index - 1) % COLUMNS
    local row = math.floor((index - 1) / COLUMNS)
    card:SetPoint("TOPLEFT", lobby, "TOPLEFT", 16 + column * (CARD_W + CARD_GAP), -64 - row * (CARD_H + CARD_GAP))
    self:Shape(card)
    card:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 }
    })
    local function Paint(hover)
        local bg = hover and c.buttonHover or c.button
        local edge = hover and c.accent or c.border
        card:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
        card:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4])
    end
    Paint(false)
    card:SetScript("OnEnter", function() Paint(true) end)
    card:SetScript("OnLeave", function() Paint(false) end)

    local icon = card:CreateTexture(nil, "ARTWORK")
    icon:SetSize(64, 64)
    icon:SetPoint("TOP", card, "TOP", 0, -14)
    icon:SetTexture(def.icon)
    if def.iconCoords then icon:SetTexCoord(unpack(def.iconCoords)) end

    local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", icon, "BOTTOM", 0, -8)
    title:SetText(def.title)

    local desc = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    desc:SetPoint("TOP", title, "BOTTOM", 0, -6)
    desc:SetWidth(CARD_W - 16)
    desc:SetText(def.desc or "")

    card.status = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    card.status:SetPoint("BOTTOM", card, "BOTTOM", 0, 8)
    card.status:SetWidth(CARD_W - 16)

    card:SetScript("OnClick", function() auction:ShowGame(def.key) end)
    def.card = card
end

function auction:CreateGamesPanel(frame)
    local panel = CreateFrame("Frame", "EPBossAuctionGamesPanel", frame)
    -- Те же поля, что у остальных вкладок главного окна (home/favorites/
    -- settings/модули): 16 px слева/справа, 45 px сверху, 16 px снизу.
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -45)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 16)
    panel:Hide()
    self.gamesPanel = panel

    local lobby = CreateFrame("Frame", nil, panel)
    lobby:SetAllPoints(panel)
    self:Shape(lobby)
    self:SkinPanel(lobby)
    self.gamesLobby = lobby

    local header = lobby:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    header:SetPoint("TOPLEFT", 16, -12)
    header:SetText("Мини-игры")
    local hint = lobby:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hint:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -7)
    hint:SetText("Выберите игру.")

    for index, def in ipairs(gameOrder) do
        CreateCard(self, lobby, def, index)

        def.panel = def.create(panel)
        local back = CreateFrame("Button", nil, def.panel, "UIPanelButtonTemplate")
        back:SetSize(100, 22)
        back:SetPoint("TOPRIGHT", def.panel, "TOPRIGHT", -10, -10)
        back:SetText("К играм")
        self:SkinButton(back)
        back:SetScript("OnClick", function() auction:ShowGameLobby() end)
    end
    self:ShowGameLobby()
end

-- Экран выбора игры: прячет все игры и обновляет подписи на карточках.
function auction:ShowGameLobby()
    if not self.gamesPanel then return end
    for _, def in ipairs(gameOrder) do
        if def.panel then def.panel:Hide() end
        if def.card then def.card.status:SetText(def.getStatus and def.getStatus() or "") end
    end
    self.gamesLobby:Show()
end

function auction:ShowGame(key)
    local def = self.games[key]
    if not def or not def.panel then return end
    self:ShowGameLobby()
    self.gamesLobby:Hide()
    def.panel:Show()
    if def.onShow then def.onShow() end
end

-- Открыть окно аддона сразу на нужной игре (принят вызов, началась партия).
function auction:OpenGame(key)
    if self.frame and not self.frame:IsShown() then self.frame:Show() end
    if not self.ShowMainTab then return end
    self:ShowMainTab("games")
    self:ShowGame(key)
end
