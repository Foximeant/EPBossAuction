local auction = EPBossAuction
local Engine = auction.DurakEngine

local CARD_WIDTH = 46
local CARD_HEIGHT = 62
local CARD_GAP = 5

local function MakeButton(self, parent, label, width, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 24)
    button:SetText(label)
    if self.SkinButton then self:SkinButton(button) end
    button:SetScript("OnClick", onClick)
    return button
end

local SUIT_ATLAS = "Interface\\AddOns\\EPBossAuction_Durak\\media\\suits.tga"

local function SetCardFace(button, card)
    local suit = select(1, Engine.cardInfo(card))
    button.card = card
    button.text:SetText(Engine.cardRankLabel(card))
    if suit then
        local left = (suit - 1) / 4
        button.suitIcon:SetTexCoord(left, left + 0.25, 0, 1)
        button.suitIcon:Show()
    else
        button.suitIcon:Hide()
    end
    if suit == 1 or suit == 2 then
        button.text:SetTextColor(0.75, 0.10, 0.12, 1)
    else
        button.text:SetTextColor(0.08, 0.08, 0.08, 1)
    end
end

local function MakeCardButton(parent, card, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(CARD_WIDTH, CARD_HEIGHT)
    button:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    button:SetBackdropColor(0.92, 0.90, 0.82, 1)
    button:SetBackdropBorderColor(0.18, 0.16, 0.14, 1)

    local text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    text:SetPoint("CENTER", button, "CENTER", -8, 0)
    text:SetWidth(23)
    text:SetJustifyH("RIGHT")

    local suitIcon = button:CreateTexture(nil, "OVERLAY")
    suitIcon:SetSize(16, 16)
    suitIcon:SetPoint("CENTER", button, "CENTER", 10, 0)
    suitIcon:SetTexture(SUIT_ATLAS)

    button.text = text
    button.suitIcon = suitIcon
    button.card = card
    button:SetScript("OnClick", onClick)
    SetCardFace(button, card)
    return button
end

local function SetCardEnabled(button, enabled, selected)
    if selected then
        button:SetBackdropBorderColor(1, 0.72, 0.12, 1)
    else
        button:SetBackdropBorderColor(0.18, 0.16, 0.14, 1)
    end
    button:SetAlpha(enabled and 1 or 0.5)
    button:EnableMouse(enabled and true or false)
end

function auction:CreateDurakInvitePopup()
    if self.durakInvitePopup then return self.durakInvitePopup end
    local popup = CreateFrame("Frame", "EPBossAuctionDurakInvitePopup", UIParent)
    popup:SetSize(390, 148)
    popup:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    popup:SetFrameStrata("DIALOG")
    popup:EnableMouse(true)
    if self.SetupWindow then self:SetupWindow(popup) end
    if self.SkinPanel then self:SkinPanel(popup) end
    popup:Hide()

    local title = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", popup, "TOP", 0, -18)
    title:SetText("Приглашение в подкидного дурака")
    popup.title = title

    local detail = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    detail:SetPoint("TOP", title, "BOTTOM", 0, -12)
    detail:SetWidth(350)
    detail:SetJustifyH("CENTER")
    detail:SetText("")
    popup.detail = detail

    local accept = MakeButton(self, popup, "Принять", 112, function()
        local pending = popup.pending
        if not pending then return end
        auction:DurakAcceptInvite(pending.id, pending.owner)
    end)
    accept:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 48, 16)

    local decline = MakeButton(self, popup, "Отклонить", 112, function()
        local pending = popup.pending
        if not pending then return end
        auction:DurakDeclineInvite(pending.id, pending.owner, "declined")
    end)
    decline:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -48, 16)

    self.durakInvitePopup = popup
    return popup
end

function auction:DurakShowInvitePopup(id, owner)
    local popup = self.durakInvitePopup or self:CreateDurakInvitePopup()
    if not popup then return false end
    popup.pending = { id = id, owner = owner }
    popup.detail:SetText(owner.." приглашает вас за карточный стол.")
    popup:Show()
    if popup.Raise then popup:Raise() end
    return true
end

function auction:DurakCloseInvitePopup()
    local popup = self.durakInvitePopup
    if popup then
        popup.pending = nil
        if popup:IsShown() then popup:Hide() end
    end
end

function auction:CreateDurakPeerRow(index)
    local row = CreateFrame("Frame", nil, self.durakPeerContent)
    row:SetSize(260, 25)
    row:SetPoint("TOPLEFT", self.durakPeerContent, "TOPLEFT", 0, -((index - 1) * 28))

    local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name:SetPoint("LEFT", row, "LEFT", 2, 0)
    name:SetWidth(150)
    name:SetJustifyH("LEFT")
    row.nameText = name

    local invite = MakeButton(self, row, "Пригласить", 92, function()
        if row.playerName then auction:DurakInvitePlayer(row.playerName) end
    end)
    invite:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row.inviteButton = invite
    row:Hide()
    return row
end

function auction:CreateDurakTableRow(index)
    local row = CreateFrame("Frame", nil, self.durakTableContent)
    row:SetSize(145, 76)
    local column = (index - 1) % 3
    local rowIndex = math.floor((index - 1) / 3)
    row:SetPoint("TOPLEFT", self.durakTableContent, "TOPLEFT", column * 152, -rowIndex * 80)

    local attack = MakeCardButton(row, 0, function()
        if row.tableIndex then
            auction.durakSelectedTable = row.tableIndex
            auction:RefreshDurakPanel()
        end
    end)
    attack:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.attackCard = attack

    local defense = MakeCardButton(row, 0, function() end)
    defense:SetPoint("LEFT", attack, "RIGHT", 5, 0)
    row.defenseCard = defense

    return row
end

function auction:CreateDurakGamePanel(parent)
    if self.durakPanel then return self.durakPanel end

    local panel = CreateFrame("Frame", "EPBossAuctionDurakGamePanel", parent)
    panel:SetAllPoints(parent)
    panel:Hide()
    self.durakPanel = panel

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -8)
    title:SetText("Подкидной дурак")

    local lobby = CreateFrame("Frame", "EPBossAuctionDurakLobby", panel)
    lobby:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -38)
    lobby:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 8)
    self.durakLobbyFrame = lobby

    local playersTitle = lobby:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    playersTitle:SetPoint("TOPLEFT", lobby, "TOPLEFT", 4, -4)
    playersTitle:SetText("Игроки с EPBossAuction")

    local refresh = MakeButton(self, lobby, "Обновить список", 132, function()
        auction:DurakRefreshPeers()
    end)
    refresh:SetPoint("LEFT", playersTitle, "RIGHT", 12, 0)
    self.durakRefreshButton = refresh

    local hint = lobby:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", playersTitle, "BOTTOMLEFT", 0, -7)
    hint:SetWidth(290)
    hint:SetJustifyH("LEFT")
    hint:SetText("Поиск в гильдии и текущей группе. Пригласите от одного до четырёх соперников.")
    self.durakPeerHint = hint

    local scroll = CreateFrame("ScrollFrame", "EPBossAuctionDurakPeersScroll", lobby, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -7)
    scroll:SetWidth(292)
    scroll:SetHeight(280)
    self.durakPeerScroll = scroll

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(270, 1)
    scroll:SetScrollChild(content)
    self.durakPeerContent = content
    self.durakPeerRows = {}

    local scrollBar = _G["EPBossAuctionDurakPeersScrollScrollBar"]
    if scrollBar then self:SkinScrollBar(scrollBar) end

    local lobbyTitle = lobby:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lobbyTitle:SetPoint("TOPLEFT", lobby, "TOPLEFT", 340, -4)
    lobbyTitle:SetText("Ваш стол")

    local lobbyStatus = lobby:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    lobbyStatus:SetPoint("TOPLEFT", lobbyTitle, "BOTTOMLEFT", 0, -10)
    lobbyStatus:SetWidth(360)
    lobbyStatus:SetJustifyH("LEFT")
    lobbyStatus:SetText("Выберите соперников из списка слева, чтобы создать стол.")
    self.durakLobbyStatus = lobbyStatus

    local participants = lobby:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    participants:SetPoint("TOPLEFT", lobbyStatus, "BOTTOMLEFT", 0, -12)
    participants:SetWidth(360)
    participants:SetJustifyH("LEFT")
    participants:SetText("")
    self.durakLobbyParticipants = participants

    local start = MakeButton(self, lobby, "Начать партию", 136, function()
        auction:DurakStartGame()
    end)
    start:SetPoint("TOPLEFT", participants, "BOTTOMLEFT", 0, -14)
    self.durakStartButton = start

    local leave = MakeButton(self, lobby, "Отменить лобби", 126, function()
        auction:DurakLeave()
    end)
    leave:SetPoint("LEFT", start, "RIGHT", 8, 0)
    self.durakLobbyLeaveButton = leave

    local game = CreateFrame("Frame", "EPBossAuctionDurakTable", panel)
    game:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -38)
    game:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 8)
    game:Hide()
    self.durakGameFrame = game

    local players = game:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    players:SetPoint("TOPLEFT", game, "TOPLEFT", 4, -4)
    players:SetWidth(650)
    players:SetJustifyH("LEFT")
    self.durakPlayersText = players

    local status = game:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    status:SetPoint("TOPLEFT", players, "BOTTOMLEFT", 0, -7)
    status:SetWidth(650)
    status:SetJustifyH("LEFT")
    self.durakStatusText = status

    local trump = game:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    trump:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -8)
    trump:SetWidth(650)
    trump:SetJustifyH("LEFT")
    self.durakTrumpText = trump
    local trumpIcon = game:CreateTexture(nil, "OVERLAY")
    trumpIcon:SetSize(16, 16)
    trumpIcon:SetPoint("LEFT", trump, "LEFT", 68, 0)
    trumpIcon:SetTexture(SUIT_ATLAS)
    self.durakTrumpIcon = trumpIcon

    local tableTitle = game:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    tableTitle:SetPoint("TOPLEFT", trump, "BOTTOMLEFT", 0, -12)
    tableTitle:SetText("Карты на столе")
    self.durakTableTitle = tableTitle

    local tableContent = CreateFrame("Frame", nil, game)
    tableContent:SetPoint("TOPLEFT", tableTitle, "BOTTOMLEFT", 0, -8)
    tableContent:SetWidth(650)
    tableContent:SetHeight(160)
    self.durakTableContent = tableContent
    self.durakTableRows = {}

    local tableHint = game:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tableHint:SetPoint("TOPLEFT", tableContent, "BOTTOMLEFT", 0, -2)
    tableHint:SetWidth(650)
    tableHint:SetJustifyH("LEFT")
    self.durakTableHint = tableHint

    local handTitle = game:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    handTitle:SetPoint("TOPLEFT", tableHint, "BOTTOMLEFT", 0, -12)
    handTitle:SetText("Ваши карты")
    self.durakHandTitle = handTitle

    local handContent = CreateFrame("Frame", nil, game)
    handContent:SetPoint("TOPLEFT", handTitle, "BOTTOMLEFT", 0, -8)
    handContent:SetWidth(650)
    handContent:SetHeight(CARD_HEIGHT + 4)
    self.durakHandContent = handContent
    self.durakHandButtons = {}

    local take = MakeButton(self, game, "Взять карты", 112, function()
        auction:DurakApplyAction("TAKE")
    end)
    take:SetPoint("TOPLEFT", handContent, "BOTTOMLEFT", 0, -10)
    self.durakTakeButton = take

    local close = MakeButton(self, game, "Закончить подкидывание", 178, function()
        auction:DurakApplyAction("CLOSE")
    end)
    close:SetPoint("LEFT", take, "RIGHT", 8, 0)
    self.durakCloseButton = close

    local quit = MakeButton(self, game, "Покинуть партию", 130, function()
        auction:DurakLeave()
    end)
    quit:SetPoint("LEFT", close, "RIGHT", 8, 0)
    self.durakQuitButton = quit

    local sync = MakeButton(self, game, "Синхр.", 76, function()
        auction:DurakRequestSync()
    end)
    sync:SetPoint("LEFT", quit, "RIGHT", 8, 0)
    self.durakSyncButton = sync

    local footer = game:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    footer:SetPoint("BOTTOMLEFT", game, "BOTTOMLEFT", 4, 2)
    footer:SetWidth(650)
    footer:SetJustifyH("LEFT")
    footer:SetText("Подкиньте карты того же достоинства. Защитник бьёт старшей картой той же масти или козырем.")
    self.durakFooter = footer

    panel:SetScript("OnShow", function()
        auction:RefreshDurakPanel()
    end)

    self:CreateDurakInvitePopup()
    self:RefreshDurakPanel()
    return panel
end

local function RankOnTable(view, rank)
    for _, entry in ipairs(view.table or {}) do
        local _, attackRank = Engine.cardInfo(entry.attack)
        local defenseRank = nil
        if entry.defense then
            local unusedSuit
            unusedSuit, defenseRank = Engine.cardInfo(entry.defense)
        end
        if rank == attackRank or rank == defenseRank then return true end
    end
    return false
end

local function CanCover(view, attackCard, defenseCard)
    return Engine.canBeat({ trumpSuit = view.trumpSuit }, attackCard, defenseCard)
end

function auction:RefreshDurakPanel()
    local panel = self.durakPanel
    local localName = UnitName("player")
    if not panel then return end

    local state = self.durak or {}
    local lobby = state.lobby
    local game = state.game
    if not game then
        self.durakGameFrame:Hide()
        self.durakLobbyFrame:Show()

        local names = {}
        if lobby then
            for _, name in ipairs(lobby.players or {}) do names[#names + 1] = name end
        end
        if lobby then
            if lobby.isHost then
                self.durakLobbyStatus:SetText("Вы организатор стола. Приглашайте игроков и начинайте, когда соберётся компания.")
            else
                self.durakLobbyStatus:SetText("Вы присоединились к столу "..tostring(lobby.host)..". Ожидаем начала партии.")
            end
            self.durakLobbyParticipants:SetText("За столом ("..#names.."/"..Engine.MAX_PLAYERS.."):\n"..table.concat(names, "\n"))
        else
            self.durakLobbyStatus:SetText("Выберите соперников из списка слева, чтобы создать стол.")
            self.durakLobbyParticipants:SetText("Игроков за столом пока нет.")
        end

        local isHost = lobby and lobby.isHost
        if isHost then self.durakStartButton:Show() else self.durakStartButton:Hide() end
        if isHost and #names >= Engine.MIN_PLAYERS then
            self.durakStartButton:Enable()
        else
            self.durakStartButton:Disable()
        end
        if lobby then
            self.durakLobbyLeaveButton:SetText(lobby.isHost and "Отменить лобби" or "Покинуть лобби")
            self.durakLobbyLeaveButton:Show()
        else
            self.durakLobbyLeaveButton:Hide()
        end

        local peers = {}
        for name, peer in pairs(state.peers or {}) do
            if name ~= localName then peers[#peers + 1] = { name = name, peer = peer } end
        end
        table.sort(peers, function(a, b) return a.name < b.name end)
        for i, item in ipairs(peers) do
            local row = self.durakPeerRows[i] or self:CreateDurakPeerRow(i)
            self.durakPeerRows[i] = row
            row.playerName = item.name
            row.nameText:SetText(item.name)
            local canInvite = not lobby or (lobby.isHost
                and not Contains(lobby.players, item.name)
                and not (lobby.pending and lobby.pending[item.name]))
            if canInvite then row.inviteButton:Enable() else row.inviteButton:Disable() end
            row.inviteButton:SetText(lobby and (lobby.pending and lobby.pending[item.name] and "Отправлено" or "Пригласить") or "Пригласить")
            row:Show()
        end
        for i = #peers + 1, #self.durakPeerRows do self.durakPeerRows[i]:Hide() end
        self.durakPeerContent:SetHeight(math.max(1, #peers * 28))
        return
    end

    self.durakLobbyFrame:Hide()
    self.durakGameFrame:Show()
    local view = self:DurakGetView()
    if not view then return end
    local myIndex = self:DurakGetMyIndex()
    local hand = view.hand or {}

    local playerLines = {}
    for i, player in ipairs(view.players or {}) do
        local tags = {}
        if i == view.attacker then tags[#tags + 1] = "атакует" end
        if i == view.defender then tags[#tags + 1] = "защищается" end
        if player.name == localName then tags[#tags + 1] = "вы" end
        local suffix = #tags > 0 and (" ["..table.concat(tags, ", ").."]") or ""
        playerLines[#playerLines + 1] = player.name.." ("..tostring(player.count)..")"..suffix
    end
    self.durakPlayersText:SetText("Игроки: "..table.concat(playerLines, "   •   "))
    self.durakTrumpText:SetText("Козырь: "..Engine.cardRankLabel(view.trumpCard)
        .."   |   В колоде: "..tostring(view.stockCount)
        .."   |   В сбросе: "..tostring(view.discardCount))
    local trumpSuit = select(1, Engine.cardInfo(view.trumpCard))
    if trumpSuit then
        local left = (trumpSuit - 1) / 4
        self.durakTrumpIcon:SetTexCoord(left, left + 0.25, 0, 1)
        self.durakTrumpIcon:Show()
    else
        self.durakTrumpIcon:Hide()
    end

    if view.finished then
        if view.durak then
            self.durakStatusText:SetText("|cffff5555Дурак:|r "..tostring(view.players[view.durak] and view.players[view.durak].name or "неизвестно")
                ..". "..tostring(view.endReason or "Партия завершена"))
        else
            self.durakStatusText:SetText("|cff66ccffПартия завершена.|r "..tostring(view.endReason or ""))
        end
    elseif myIndex == view.defender then
        self.durakStatusText:SetText("|cffffd45cВы защищаетесь.|r Козырь бьёт любую некозырную карту.")
    elseif myIndex == view.attacker then
        if #view.table == 0 then
            self.durakStatusText:SetText("Ваш ход: положите первую карту атаки.")
        elseif view.attackClosed then
            self.durakStatusText:SetText("Атака закрыта. Защитник должен побить карты или взять их.")
        else
            self.durakStatusText:SetText("Вы атакующий. Можно подкидывать карты совпадающего достоинства.")
        end
    elseif view.attackClosed then
        self.durakStatusText:SetText("Атака закрыта. Ожидаем решения защитника.")
    else
        self.durakStatusText:SetText("Вы можете подкинуть карту того же достоинства, что уже лежит на столе.")
    end

    -- When only one attack card is still uncovered, select it automatically.
    -- With multiple uncovered attacks, keep a valid manual selection or ask
    -- the defender to choose which one to cover.
    if myIndex == view.defender and not view.finished then
        local selected = self.durakSelectedTable
        local selectedEntry = selected and view.table[selected] or nil
        if not selectedEntry or selectedEntry.defense then
            self.durakSelectedTable = Engine.singleUncoveredIndex(view.table)
        end
    else
        self.durakSelectedTable = nil
    end

    for i, entry in ipairs(view.table or {}) do
        local row = self.durakTableRows[i] or self:CreateDurakTableRow(i)
        self.durakTableRows[i] = row
        row.tableIndex = i
        SetCardFace(row.attackCard, entry.attack)
        SetCardEnabled(row.attackCard, myIndex == view.defender and not entry.defense, self.durakSelectedTable == i)

        if entry.defense then
            SetCardFace(row.defenseCard, entry.defense)
            row.defenseCard:Show()
        else
            row.defenseCard.text:SetText("—")
            row.defenseCard.text:SetTextColor(0.42, 0.40, 0.36, 1)
            row.defenseCard.card = nil
            row.defenseCard.suitIcon:Hide()
            row.defenseCard:Show()
        end
        row:Show()
    end
    for i = #(view.table or {}) + 1, #self.durakTableRows do self.durakTableRows[i]:Hide() end
    self.durakTableContent:SetWidth(math.max(1, #(view.table or {}) * 152))
    if #view.table == 0 then
        self.durakTableHint:SetText("Стол пуст. Атакующий кладёт первую карту.")
    elseif self.durakSelectedTable then
        self.durakTableHint:SetText("Карта атаки выбрана. Нажмите подходящую карту на руке, чтобы отбиться.")
    else
        self.durakTableHint:SetText("Выберите непобитую карту на столе, затем карту с руки. Козырь бьёт любую некозырную карту.")
    end

    for i, card in ipairs(hand) do
        local button = self.durakHandButtons[i]
        if not button then
            button = MakeCardButton(self.durakHandContent, card, function(b)
                local current = auction:DurakGetView()
                local index = auction:DurakGetMyIndex()
                if not current or not index or current.finished then return end
                if index == current.defender then
                    local target = auction.durakSelectedTable
                    if not target or not current.table[target] or current.table[target].defense then
                        Notice("Сначала выберите непобитую карту атаки на столе.", true)
                        return
                    end
                    auction:DurakApplyAction("DEFEND", target, b.card)
                else
                    auction:DurakApplyAction("ATTACK", b.card)
                end
                auction.durakSelectedTable = nil
            end)
            self.durakHandButtons[i] = button
        end
        SetCardFace(button, card)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", self.durakHandContent, "TOPLEFT", (i - 1) * (CARD_WIDTH + CARD_GAP), 0)

        local canPlay = false
        if not view.finished and myIndex then
            if myIndex == view.defender then
                local target = self.durakSelectedTable and view.table[self.durakSelectedTable]
                canPlay = target and not target.defense and CanCover(view, target.attack, card) or false
            elseif not view.attackClosed then
                if #view.table == 0 then
                    canPlay = myIndex == view.attacker
                else
                    local rank = select(2, Engine.cardInfo(card))
                    canPlay = RankOnTable(view, rank) and #view.table < math.min(Engine.MAX_ATTACK, view.defenderInitialHand)
                end
            end
        end
        SetCardEnabled(button, canPlay, false)
        button:Show()
    end
    for i = #hand + 1, #self.durakHandButtons do self.durakHandButtons[i]:Hide() end
    self.durakHandContent:SetWidth(math.max(1, #hand * (CARD_WIDTH + CARD_GAP)))

    local isDefender = myIndex == view.defender
    local isAttacker = myIndex == view.attacker
    local canTake = isDefender and #view.table > 0 and not view.finished
    if canTake then self.durakTakeButton:Show(); self.durakTakeButton:Enable()
    else self.durakTakeButton:Hide(); self.durakTakeButton:Disable() end
    local canClose = isAttacker and #view.table > 0 and not view.attackClosed and not view.finished
    if canClose then self.durakCloseButton:Show(); self.durakCloseButton:Enable()
    else self.durakCloseButton:Hide(); self.durakCloseButton:Disable() end
    self.durakQuitButton:Show()
    if self:DurakGetMyIndex() == 1 and game.isHost then
        self.durakSyncButton:SetText("Синхр.")
        self.durakSyncButton:Disable()
    else
        self.durakSyncButton:Enable()
    end
    if view.finished then
        self.durakTakeButton:Hide()
        self.durakCloseButton:Hide()
        self.durakQuitButton:SetText("Закрыть партию")
        self.durakSyncButton:Disable()
    else
        self.durakQuitButton:SetText("Покинуть партию")
    end
end
