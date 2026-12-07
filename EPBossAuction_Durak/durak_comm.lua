local auction = EPBossAuction
auction.durak = auction.durak or {
    peers = {},
    outgoing = {},
    incoming = {},
    joining = {},
    lobby = nil,
    game = nil,
}

local function PlayerName()
    return UnitName("player") or ""
end

local function NewToken()
    return tostring(time())..string.format("%04x", math.random(0, 65535))
end

local function Split(value, separator)
    local result = {}
    if type(value) ~= "string" or value == "" then return result end
    local pattern = "(.-)"..separator
    for item in (value..separator):gmatch(pattern) do
        result[#result + 1] = item
    end
    return result
end

local function IsSelf(name)
    if type(name) ~= "string" then return false end
    return name == PlayerName() or name:match("^([^%-]+)") == PlayerName()
end

local function Notice(message, isError)
    local color = isError and "|cffff6666" or "|cff66ccff"
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(color.."[EPBA Дурак]|r "..tostring(message or ""))
    end
end

local function Contains(list, value)
    for _, item in ipairs(list or {}) do
        if item == value then return true end
    end
    return false
end

local function FindPlayer(players, name)
    for i, player in ipairs(players or {}) do
        if player == name then return i end
    end
    return nil
end

local function SplitCardList(value)
    local result = {}
    for _, item in ipairs(Split(value, ",")) do
        local card = tonumber(item)
        if card and card >= 0 and card <= 35 then result[#result + 1] = card end
    end
    return result
end

local function BuildView(state, playerIndex, id, host, seq)
    local players = {}
    for i, name in ipairs(state.players) do
        players[#players + 1] = { name = name, count = #(state.hands[i] or {}) }
    end
    local cards = {}
    for _, entry in ipairs(state.table) do
        cards[#cards + 1] = { attack = entry.attack, defense = entry.defense }
    end
    return {
        id = id,
        seq = seq,
        host = host,
        phase = state.phase,
        attacker = state.attacker,
        defender = state.defender,
        attackClosed = state.attackClosed,
        defenderInitialHand = state.defenderInitialHand,
        trumpCard = state.trumpCard,
        trumpSuit = state.trumpSuit,
        stockCount = #state.stock,
        players = players,
        table = cards,
        hand = state.hands[playerIndex] or {},
        discardCount = #state.discard,
        finished = state.finished,
        durak = state.durak,
        winners = state.winners or {},
        endReason = state.endReason,
        lastRoundTaken = state.lastRoundTaken,
    }
end

local function EncodeView(view)
    local players = {}
    for _, player in ipairs(view.players or {}) do
        players[#players + 1] = player.name..":"..tostring(player.count or 0)
    end
    local tableCards = {}
    for _, entry in ipairs(view.table or {}) do
        tableCards[#tableCards + 1] = tostring(entry.attack)..":"..tostring(entry.defense or "-")
    end
    local hand = {}
    for _, card in ipairs(view.hand or {}) do hand[#hand + 1] = tostring(card) end
    local winners = {}
    for _, index in ipairs(view.winners or {}) do winners[#winners + 1] = tostring(index) end

    return table.concat({
        tostring(view.id or ""),
        tostring(view.seq or 0),
        tostring(view.host or ""),
        tostring(view.phase or "attack"),
        tostring(view.attacker or 1),
        tostring(view.defender or 2),
        view.attackClosed and "1" or "0",
        tostring(view.defenderInitialHand or 0),
        tostring(view.trumpCard or "-"),
        tostring(view.trumpSuit or 0),
        tostring(view.stockCount or 0),
        table.concat(players, "|"),
        table.concat(tableCards, ","),
        table.concat(hand, ","),
        tostring(view.discardCount or 0),
        view.finished and "1" or "0",
        tostring(view.durak or 0),
        table.concat(winners, ","),
        view.lastRoundTaken and "1" or "0",
        tostring(view.endReason or ""),
    }, ";")
end

local function DecodeView(payload)
    local f = Split(payload, ";")
    if #f < 20 then return nil end
    local durakIndex = tonumber(f[17])
    if durakIndex and durakIndex <= 0 then durakIndex = nil end
    local view = {
        id = f[1],
        seq = tonumber(f[2]),
        host = f[3],
        phase = f[4],
        attacker = tonumber(f[5]),
        defender = tonumber(f[6]),
        attackClosed = f[7] == "1",
        defenderInitialHand = tonumber(f[8]) or 0,
        trumpCard = tonumber(f[9]),
        trumpSuit = tonumber(f[10]) or 0,
        stockCount = tonumber(f[11]) or 0,
        players = {},
        table = {},
        hand = SplitCardList(f[14]),
        discardCount = tonumber(f[15]) or 0,
        finished = f[16] == "1",
        durak = durakIndex,
        winners = {},
        lastRoundTaken = f[19] == "1",
        endReason = f[20] ~= "" and f[20] or nil,
    }
    for _, item in ipairs(Split(f[12], "|")) do
        local name, count = item:match("^([^:]+):(%d+)$")
        if name and count then
            view.players[#view.players + 1] = { name = name, count = tonumber(count) }
        end
    end
    for _, item in ipairs(Split(f[13], ",")) do
        local attack, defense = item:match("^(%d+):([^:]+)$")
        if attack then
            view.table[#view.table + 1] = {
                attack = tonumber(attack),
                defense = defense ~= "-" and tonumber(defense) or nil,
            }
        end
    end
    for _, item in ipairs(Split(f[18], ",")) do
        local index = tonumber(item)
        if index then view.winners[#view.winners + 1] = index end
    end
    if not view.id or not view.seq or not view.host or not view.attacker or not view.defender then
        return nil
    end
    return view
end

function auction:DurakGetView()
    local game = self.durak and self.durak.game
    if not game then return nil end
    if game.isHost then
        return BuildView(game.engine, game.localIndex, game.id, game.host, game.seq)
    end
    return game.view
end

function auction:DurakGetMyIndex()
    local game = self.durak and self.durak.game
    if not game then return nil end
    if game.isHost then return game.localIndex end
    local view = game.view
    for i, player in ipairs(view and view.players or {}) do
        if player.name == PlayerName() then return i end
    end
    return nil
end

function auction:DurakOpenTab()
    if self.frame and not self.frame:IsShown() then self.frame:Show() end
    if self.ShowMainTab then self:ShowMainTab("minigames") end
    if self.OpenMiniGame then self:OpenMiniGame("durak") end
end

function auction:DurakRefreshPeers()
    local state = self.durak
    if not state then return end
    local id = NewToken()
    state.scanId = id
    state.peers = {}
    if type(IsInGuild) == "function" and IsInGuild() then
        self:Send("DURAK_PING;"..id, "GUILD", nil, 3, "DURAK_PING_GUILD", 15)
    end
    if type(IsInRaid) == "function" and IsInRaid() then
        self:Send("DURAK_PING;"..id, "RAID", nil, 3, "DURAK_PING_RAID", 15)
    elseif type(IsInGroup) == "function" and IsInGroup() then
        self:Send("DURAK_PING;"..id, "PARTY", nil, 3, "DURAK_PING_PARTY", 15)
    end
    if self.durakPeerHint then
        self.durakPeerHint:SetText("Ищем игроков с EPBossAuction в гильдии и текущей группе...")
    end
    if self.RefreshDurakPanel then self:RefreshDurakPanel() end
    self:ScheduleTimer(function()
        if auction.durak and auction.durak.scanId == id then
            auction.durak.scanId = nil
            if auction.durakPeerHint then
                auction.durakPeerHint:SetText("Игроки с EPBossAuction показаны ниже.")
            end
            auction:RefreshDurakPanel()
        end
    end, 5)
end

function auction:Handle_DURAK_PING(rest, sender)
    local id = rest:match("^([%w]+)$")
    if not id or IsSelf(sender) then return end
    self:Send("DURAK_HERE;"..id..";"..tostring(self.version or "unknown"),
        "WHISPER", sender, 3, nil, 20)
end

function auction:Handle_DURAK_HERE(rest, sender)
    local id, version = rest:match("^([^;]+);([^;]+)$")
    if not id or id ~= self.durak.scanId or IsSelf(sender) then return end
    self.durak.peers[sender] = { version = version, seen = GetTime() }
    if self.RefreshDurakPanel then self:RefreshDurakPanel() end
end

function auction:DurakInvitePlayer(target)
    if type(target) ~= "string" or target == "" or IsSelf(target) then return false end
    if self.durak.game or (self.chess and self.chess.game) then
        Notice("Сначала завершите текущую партию.", true)
        return false
    end

    local state = self.durak
    local lobby = state.lobby
    if lobby and lobby.host ~= PlayerName() then
        Notice("Вы уже присоединились к другому лобби.", true)
        return false
    end
    if not lobby then
        lobby = {
            id = NewToken(),
            host = PlayerName(),
            players = { PlayerName() },
            invites = {},
            pending = {},
            isHost = true,
        }
        state.lobby = lobby
    end
    if #lobby.players >= auction.DurakEngine.MAX_PLAYERS then
        Notice("В лобби уже максимальное число игроков.", true)
        return false
    end
    if Contains(lobby.players, target) or lobby.pending[target] then
        Notice("Этому игроку уже отправлено приглашение.")
        return false
    end
    local peer = state.peers and state.peers[target]
    if not peer or GetTime() - (peer.seen or 0) > 90 then
        Notice("Игрок отсутствует в актуальном списке. Обновите список.")
        self:DurakRefreshPeers()
        return false
    end

    local lobbyId = lobby.id
    lobby.invites[target] = true
    lobby.pending[target] = GetTime()
    self:Send("DURAK_INVITE;"..lobby.id, "WHISPER", target, 0,
        "DURAK_INVITE:"..target, 20)
    self:ScheduleTimer(function()
        local current = auction.durak and auction.durak.lobby
        if current and current.id == lobbyId and current.pending[target] then
            current.pending[target] = nil
            current.invites[target] = nil
            Notice("Приглашение игроку "..target.." истекло.")
            if auction.RefreshDurakPanel then auction:RefreshDurakPanel() end
        end
    end, 91)
    Notice("Приглашение в подкидного дурака отправлено игроку "..target..".")
    if self.RefreshDurakPanel then self:RefreshDurakPanel() end
    return true
end

function auction:DurakAcceptInvite(id, owner)
    local pending = self.durak.incoming[id]
    if not pending or pending.owner ~= owner then return false end
    if GetTime() - pending.created > 90 then
        self.durak.incoming[id] = nil
        if self.DurakCloseInvitePopup then self:DurakCloseInvitePopup() end
        Notice("Срок действия приглашения истёк.", true)
        return false
    end
    if self.durak.game or self.durak.lobby or (self.chess and self.chess.game) then
        self:DurakDeclineInvite(id, owner, "busy")
        Notice("Вы уже участвуете в другой партии или лобби.", true)
        return false
    end

    self.durak.incoming[id] = nil
    self.durak.joining[id] = { host = owner, created = GetTime() }
    if self.DurakCloseInvitePopup then self:DurakCloseInvitePopup() end
    self:Send("DURAK_JOIN;"..id, "WHISPER", owner, 0, "DURAK_JOIN:"..id, 20)
    self:DurakOpenTab()
    self:ScheduleTimer(function()
        local joining = auction.durak and auction.durak.joining[id]
        if joining and joining.host == owner and GetTime() - joining.created >= 30 then
            auction.durak.joining[id] = nil
            Notice("Время ожидания ответа на вступление в лобби истекло.", true)
        end
    end, 31)
    Notice("Запрос на вступление отправлен игроку "..owner..".")
    return true
end

function auction:DurakDeclineInvite(id, owner, reason)
    local pending = self.durak.incoming[id]
    if not pending or (owner and pending.owner ~= owner) then return false end
    owner = pending.owner
    self.durak.incoming[id] = nil
    if self.DurakCloseInvitePopup then self:DurakCloseInvitePopup() end
    self:Send("DURAK_DECLINE;"..id..";"..tostring(reason or "declined"),
        "WHISPER", owner, 0, "DURAK_DECLINE:"..id, 20)
    return true
end

function auction:Handle_DURAK_INVITE(rest, sender)
    local id = rest:match("^([%w]+)$")
    if not id or not sender or sender == "" or IsSelf(sender) then return end
    if self.durak.game or self.durak.lobby or (self.chess and self.chess.game) then
        self:Send("DURAK_DECLINE;"..id..";busy", "WHISPER", sender, 0, nil, 20)
        return
    end
    if next(self.durak.incoming) then
        self:Send("DURAK_DECLINE;"..id..";already_invited", "WHISPER", sender, 0, nil, 20)
        return
    end

    self.durak.incoming[id] = { owner = sender, created = GetTime() }
    if not self.DurakShowInvitePopup or not self:DurakShowInvitePopup(id, sender) then
        self.durak.incoming[id] = nil
        self:Send("DURAK_DECLINE;"..id..";ui_unavailable", "WHISPER", sender, 0, nil, 20)
        Notice("Приглашение от "..sender.." получено, но окно не удалось открыть.", true)
        return
    end
    Notice("Игрок "..sender.." приглашает вас в подкидного дурака.")
    self:ScheduleTimer(function()
        local pending = auction.durak and auction.durak.incoming[id]
        if pending and GetTime() - pending.created >= 90 then
            auction.durak.incoming[id] = nil
            if auction.DurakCloseInvitePopup then auction:DurakCloseInvitePopup() end
            Notice("Приглашение от "..sender.." истекло.")
        end
    end, 91)
end

local function SendLobbyToPlayers(self, lobby)
    local payload = table.concat(lobby.players, ",")
    for _, name in ipairs(lobby.players) do
        if name ~= PlayerName() then
            self:Send("DURAK_LOBBY;"..lobby.id..";"..lobby.host..";"..payload,
                "WHISPER", name, 0, "DURAK_LOBBY:"..lobby.id..":"..name, 20)
        end
    end
    if self.RefreshDurakPanel then self:RefreshDurakPanel() end
end

function auction:Handle_DURAK_JOIN(rest, sender)
    local id = rest:match("^([%w]+)$")
    local lobby = self.durak.lobby
    if not id or not lobby or not lobby.isHost or lobby.id ~= id then return end
    if not lobby.pending[sender] or not lobby.invites[sender] then return end
    if #lobby.players >= auction.DurakEngine.MAX_PLAYERS then
        self:Send("DURAK_DECLINE;"..id..";full", "WHISPER", sender, 0, nil, 20)
        lobby.pending[sender] = nil
        return
    end
    lobby.pending[sender] = nil
    if not Contains(lobby.players, sender) then
        lobby.players[#lobby.players + 1] = sender
    end
    SendLobbyToPlayers(self, lobby)
    Notice(sender.." присоединился к лобби.")
end

function auction:Handle_DURAK_LOBBY(rest, sender)
    local id, host, names = rest:match("^([^;]+);([^;]+);(.+)$")
    if not id or not host or sender ~= host then return end
    local joining = self.durak.joining[id]
    local current = self.durak.lobby
    if not joining or joining.host ~= host then
        if not current or current.id ~= id or current.host ~= host then return end
    else
        self.durak.joining[id] = nil
    end
    local players = Split(names, ",")
    if #players < 2 or #players > auction.DurakEngine.MAX_PLAYERS
        or players[1] ~= host or not Contains(players, PlayerName()) then
        return
    end
    self.durak.lobby = {
        id = id,
        host = host,
        players = players,
        isHost = false,
    }
    if self.RefreshDurakPanel then self:RefreshDurakPanel() end
end

local function EncodeSnapshot(engine, playerIndex, id, host, seq)
    return EncodeView(BuildView(engine, playerIndex, id, host, seq))
end

local function SendSnapshotTo(self, game, index)
    local target = game.engine.players[index]
    if not target or target == PlayerName() then return end
    local payload = EncodeSnapshot(game.engine, index, game.id, game.host, game.seq)
    self:Send("DURAK_STATE;"..payload, "WHISPER", target, 0,
        "DURAK_STATE:"..game.id..":"..target, 30)
end

function auction:DurakBroadcastState()
    local game = self.durak.game
    if not game or not game.isHost then return end
    game.view = BuildView(game.engine, game.localIndex, game.id, game.host, game.seq)
    self.durakSelectedTable = nil
    if self.RefreshDurakPanel then self:RefreshDurakPanel() end
    for index = 1, #game.engine.players do
        if index ~= game.localIndex then SendSnapshotTo(self, game, index) end
    end
end

function auction:DurakStartGame()
    local lobby = self.durak.lobby
    if not lobby or not lobby.isHost or lobby.host ~= PlayerName() then return false end
    if #lobby.players < auction.DurakEngine.MIN_PLAYERS then
        Notice("Для начала нужны хотя бы два игрока.", true)
        return false
    end
    if self.durak.game or (self.chess and self.chess.game) then
        Notice("Сначала завершите другую партию.", true)
        return false
    end

    local engine, err = auction.DurakEngine.newGame(lobby.players)
    if not engine then Notice(err, true); return false end
    local game = {
        id = lobby.id,
        host = PlayerName(),
        isHost = true,
        localIndex = 1,
        seq = 1,
        engine = engine,
    }
    self.durak.game = game
    self.durak.lobby = nil
    game.view = BuildView(engine, 1, game.id, game.host, game.seq)
    if self.frame then
        self.frame:Show()
        self:ShowMainTab("minigames")
        if self.OpenMiniGame then self:OpenMiniGame("durak") end
    end
    if self.RefreshDurakPanel then self:RefreshDurakPanel() end

    for index = 2, #engine.players do
        local payload = EncodeSnapshot(engine, index, game.id, game.host, game.seq)
        self:Send("DURAK_START;"..payload, "WHISPER", engine.players[index], 0,
            "DURAK_START:"..game.id..":"..engine.players[index], 30)
    end
    Notice("Партия началась! Ваш ход: "..engine.players[engine.attacker]..".")
    return true
end

function auction:Handle_DURAK_START(rest, sender)
    local view = DecodeView(rest)
    if not view or view.host ~= sender then return end
    local lobby = self.durak.lobby
    local joining = self.durak.joining[view.id]
    local inLobby = lobby and lobby.id == view.id and lobby.host == sender
    local isJoining = joining and joining.host == sender
    if not inLobby and not isJoining then return end
    self.durak.joining[view.id] = nil
    local localIndex = nil
    for i, player in ipairs(view.players) do
        if player.name == PlayerName() then localIndex = i break end
    end
    if not localIndex then return end
    self.durak.game = {
        id = view.id,
        host = sender,
        isHost = false,
        localIndex = localIndex,
        seq = view.seq,
        view = view,
        lastSeen = GetTime(),
    }
    self.durak.lobby = nil
    self:DurakOpenTab()
    Notice("Партия началась. Ваш ход будет отображён в окне игры.")
    if self.RefreshDurakPanel then self:RefreshDurakPanel() end
end

function auction:Handle_DURAK_STATE(rest, sender)
    local game = self.durak and self.durak.game
    if not game or game.isHost or game.host ~= sender then return end
    local view = DecodeView(rest)
    if not view or view.id ~= game.id or view.host ~= sender or view.seq < (game.seq or 0) then return end
    local localIndex = nil
    for i, player in ipairs(view.players) do
        if player.name == PlayerName() then localIndex = i break end
    end
    if not localIndex then return end
    game.seq = view.seq
    game.view = view
    self.durakSelectedTable = nil
    game.localIndex = localIndex
    game.lastSeen = GetTime()
    if self.RefreshDurakPanel then self:RefreshDurakPanel() end
end

local function PlayerIndex(engine, name)
    return FindPlayer(engine.players, name)
end

function auction:DurakRequestSync()
    local game = self.durak and self.durak.game
    if not game then return false end
    if game.isHost then
        self:DurakBroadcastState()
    else
        self:Send("DURAK_SYNC_REQ;"..game.id..";"..tostring(game.seq or 0),
            "WHISPER", game.host, 1, nil, 15)
    end
    return true
end

function auction:Handle_DURAK_SYNC_REQ(rest, sender)
    local id = rest:match("^([^;]+);")
    local game = self.durak and self.durak.game
    if not game or not game.isHost or game.id ~= id then return end
    local index = PlayerIndex(game.engine, sender)
    if index then SendSnapshotTo(self, game, index) end
end

function auction:DurakApplyAction(action, first, second)
    local game = self.durak and self.durak.game
    if not game then return false end
    if not game.isHost then
        self:Send("DURAK_ACTION;"..game.id..";"..tostring(game.seq)..";"..tostring(action)
            ..";"..tostring(first or "")..";"..tostring(second or ""),
            "WHISPER", game.host, 0, nil, 20)
        return true
    end

    local ok, err = auction.DurakEngine.applyAction(game.engine, game.localIndex, action, first, second)
    if not ok then Notice(err, true); return false end
    game.seq = game.seq + 1
    self:DurakBroadcastState()
    return true
end

function auction:Handle_DURAK_ACTION(rest, sender)
    local game = self.durak and self.durak.game
    if not game or not game.isHost then return end
    local id, seq, action, first, second = rest:match("^([^;]+);(%d+);([^;]+);([^;]*);([^;]*)$")
    if id ~= game.id then return end
    local index = PlayerIndex(game.engine, sender)
    if not index or tonumber(seq) ~= game.seq then
        if index then SendSnapshotTo(self, game, index) end
        return
    end
    local ok, err = auction.DurakEngine.applyAction(game.engine, index, action,
        first ~= "" and tonumber(first) or nil,
        second ~= "" and tonumber(second) or nil)
    if not ok then
        self:Send("DURAK_DENY;"..game.id..";"..tostring(game.seq)..";"..tostring(err),
            "WHISPER", sender, 1, nil, 15)
        return
    end
    game.seq = game.seq + 1
    self:DurakBroadcastState()
end

function auction:Handle_DURAK_DENY(rest, sender)
    local id, seq, reason = rest:match("^([^;]+);(%d+);(.*)$")
    local game = self.durak and self.durak.game
    if not game or game.isHost or game.id ~= id or game.host ~= sender then return end
    Notice(reason or "Ход отклонён.", true)
    self:DurakRequestSync()
end

function auction:Handle_DURAK_DECLINE(rest, sender)
    local id, reason = rest:match("^([^;]+);([^;]+)$")
    if not id then return end
    local incoming = self.durak and self.durak.incoming[id]
    if incoming and incoming.owner == sender then
        self.durak.incoming[id] = nil
        if self.DurakCloseInvitePopup then self:DurakCloseInvitePopup() end
        Notice("Приглашение отменено организатором.")
    end

    local lobby = self.durak and self.durak.lobby
    if lobby and lobby.isHost and lobby.id == id then
        lobby.pending[sender] = nil
        lobby.invites[sender] = nil
        Notice(sender.." не присоединился к лобби ("..tostring(reason)..").")
        if self.RefreshDurakPanel then self:RefreshDurakPanel() end
    end
    local joining = self.durak and self.durak.joining[id]
    if joining and joining.host == sender then
        self.durak.joining[id] = nil
        Notice("Не удалось присоединиться к лобби: "..tostring(reason), true)
    end
end

function auction:DurakLeave()
    local state = self.durak
    local game = state.game
    local lobby = state.lobby
    if game then
        if game.isHost then
            for i, name in ipairs(game.engine.players) do
                if i ~= game.localIndex then
                    self:Send("DURAK_ABORT;"..game.id, "WHISPER", name, 0, nil, 10)
                end
            end
        else
            self:Send("DURAK_ABORT;"..game.id, "WHISPER", game.host, 0, nil, 10)
        end
        state.game = nil
        Notice("Вы покинули партию.")
    elseif lobby then
        if lobby.isHost then
            for _, name in ipairs(lobby.players) do
                if name ~= PlayerName() then
                    self:Send("DURAK_ABORT;"..lobby.id, "WHISPER", name, 0, nil, 10)
                end
            end
            for name in pairs(lobby.pending or {}) do
                if name ~= PlayerName() then
                    self:Send("DURAK_DECLINE;"..lobby.id..";host_closed", "WHISPER", name, 0, nil, 10)
                end
            end
        else
            self:Send("DURAK_ABORT;"..lobby.id, "WHISPER", lobby.host, 0, nil, 10)
        end
        state.lobby = nil
        Notice("Лобби закрыто.")
    end
    if self.RefreshDurakPanel then self:RefreshDurakPanel() end
end

function auction:Handle_DURAK_ABORT(rest, sender)
    local id = rest:match("^([^;]+)$")
    local state = self.durak
    local game = state and state.game
    if game and game.id == id then
        if game.isHost then
            if not Contains(game.engine.players, sender) then return end
            for _, name in ipairs(game.engine.players) do
                if name ~= PlayerName() and name ~= sender then
                    self:Send("DURAK_ABORT;"..id, "WHISPER", name, 0, nil, 10)
                end
            end
        elseif sender ~= game.host then
            return
        end
        state.game = nil
        Notice(sender.." покинул партию. Игра завершена.", true)
    end

    local lobby = state and state.lobby
    if lobby and lobby.id == id then
        if lobby.isHost then
            if sender == lobby.host then
                state.lobby = nil
                for _, name in ipairs(lobby.players) do
                    if name ~= PlayerName() then
                        self:Send("DURAK_ABORT;"..id, "WHISPER", name, 0, nil, 10)
                    end
                end
                Notice("Лобби закрыто.")
            elseif Contains(lobby.players, sender) then
                for i = #lobby.players, 1, -1 do
                    if lobby.players[i] == sender then table.remove(lobby.players, i) end
                end
                lobby.pending[sender] = nil
                lobby.invites[sender] = nil
                SendLobbyToPlayers(self, lobby)
                Notice(sender.." покинул лобби.")
            else
                return
            end
        elseif sender == lobby.host then
            state.lobby = nil
            Notice("Лобби закрыто.")
        else
            return
        end
    end

    if self.RefreshDurakPanel then self:RefreshDurakPanel() end
end

function auction:DurakLogout()
    local game = self.durak and self.durak.game
    local lobby = self.durak and self.durak.lobby
    if game then
        if game.isHost then
            for i, name in ipairs(game.engine.players) do
                if i ~= game.localIndex then
                    self:Send("DURAK_ABORT;"..game.id, "WHISPER", name, 0, nil, 5)
                end
            end
        else
            self:Send("DURAK_ABORT;"..game.id, "WHISPER", game.host, 0, nil, 5)
        end
    elseif lobby then
        if lobby.isHost then
            for _, name in ipairs(lobby.players) do
                if name ~= PlayerName() then
                    self:Send("DURAK_ABORT;"..lobby.id, "WHISPER", name, 0, nil, 5)
                end
            end
            for name in pairs(lobby.pending or {}) do
                if name ~= PlayerName() then
                    self:Send("DURAK_DECLINE;"..lobby.id..";host_closed", "WHISPER", name, 0, nil, 5)
                end
            end
        else
            self:Send("DURAK_ABORT;"..lobby.id, "WHISPER", lobby.host, 0, nil, 5)
        end
    end
end
