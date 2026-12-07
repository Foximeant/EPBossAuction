-- EPBossAuction: chess discovery, invites and peer-to-peer protocol.
local auction=EPBossAuction
auction.chess = auction.chess or {}
auction.chess.incoming = auction.chess.incoming or {}

local function PlayerName()
    return UnitName("player") or ""
end

local function InCombat()
    return type(UnitAffectingCombat)=="function" and UnitAffectingCombat("player") and true or false
end

local function IsSelf(name)
    if type(name)~="string" then return false end
    return name==PlayerName() or name:match("^([^%-]+)") == PlayerName()
end

local function NewToken()
    return tostring(time())..string.format("%04x",math.random(0,65535))
end

local function ChatNotice(message)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff66ccff[EPBA Chess]|r "..message) end
end

function auction:ChessRefreshPeers()
    local state=self.chess
    if not state then return end
    local id=NewToken()
    state.scanId=id
    state.peers={}
    if type(IsInGuild)=="function" and IsInGuild() then
        self:Send("CHESS_PING;"..id,"GUILD",nil,3,"CHESS_PING_GUILD",15)
    end
    if IsInRaid and IsInRaid() then
        self:Send("CHESS_PING;"..id,"RAID",nil,3,"CHESS_PING_RAID",15)
    elseif IsInGroup and IsInGroup() then
        self:Send("CHESS_PING;"..id,"PARTY",nil,3,"CHESS_PING_PARTY",15)
    end
    if self.chessPeerHint then self.chessPeerHint:SetText("Ищем игроков с EPBossAuction в гильдии и текущей группе...") end
    if self.RefreshChessPanel then self:RefreshChessPanel() end
    self:ScheduleTimer(function()
        if auction.chess and auction.chess.scanId==id then
            auction.chess.scanId=nil
            if auction.chessPeerHint then auction.chessPeerHint:SetText("Обнаруженные игроки показаны ниже. Обновляйте список при необходимости.") end
            auction:RefreshChessPanel()
        end
    end,5)
end

function auction:Handle_CHESS_PING(rest,sender)
    local id=rest:match("^([%w]+)$")
    if not id or IsSelf(sender) then return end
    local version=tostring(self.version or "unknown")
    self:Send("CHESS_HERE;"..id..";"..version,"WHISPER",sender,3,nil,20)
end

function auction:Handle_CHESS_HERE(rest,sender)
    local id,version=rest:match("^([^;]+);([^;]+)$")
    if not id or id~=self.chess.scanId or IsSelf(sender) then return end
    self.chess.peers[sender]={version=version,seen=GetTime()}
    if self.RefreshChessPanel then self:RefreshChessPanel() end
end

function auction:ChessOpenTab()
    if self.frame and not self.frame:IsShown() then self.frame:Show() end
    if self.ShowMainTab then self:ShowMainTab("minigames") end
    if self.OpenMiniGame then self:OpenMiniGame("chess") end
end

function auction:ChessChallenge(target)
    if type(target)~="string" or target=="" or IsSelf(target) then return end
    if self.chess.game or self.chess.botGame then ChatNotice("Сначала завершите текущую партию."); return end
    if InCombat() then ChatNotice("Нельзя отправить вызов во время боя."); return end

    local peer=self.chess.peers and self.chess.peers[target]
    if not peer or GetTime()-(peer.seen or 0)>90 then
        ChatNotice("Игрок отсутствует в актуальном списке. Обновите список соперников.")
        self:ChessRefreshPeers()
        return
    end
    for _,invite in pairs(self.chess.outgoing or {}) do
        if invite.target==target and GetTime()-invite.created<90 then
            ChatNotice("Вызов этому игроку уже отправлен.")
            return
        end
    end

    local id=NewToken()
    self.chess.outgoing[id]={target=target,created=GetTime()}
    self:Send("CHESS_INVITE;"..id..";"..tostring(self.version or "unknown"),
        "WHISPER",target,0,"CHESS_INVITE:"..target,15)
    ChatNotice("Шахматный вызов отправлен игроку "..target.." через EPBossAuction.")

    self:ScheduleTimer(function()
        local invite=auction.chess and auction.chess.outgoing[id]
        if invite and GetTime()-invite.created>=90 then
            auction.chess.outgoing[id]=nil
            ChatNotice("Вызов игроку "..target.." истёк.")
        end
    end,91)
end

function auction:ChessAcceptInvite(id,owner)
    local pending=self.chess and self.chess.incoming and self.chess.incoming[id]
    if not pending or pending.owner~=owner then return false end
    if GetTime()-pending.created>90 then
        self.chess.incoming[id]=nil
        self:ChessCloseInvitePopup()
        ChatNotice("Срок действия приглашения истёк.")
        return false
    end
    if self.chess.game or self.chess.botGame or InCombat() then
        self:ChessDeclineInvite(id,owner,"busy")
        ChatNotice("Приглашение отклонено: вы уже заняты или находитесь в бою.")
        return false
    end

    self.chess.incoming[id]=nil
    self.chess.accepting[id]={owner=owner,created=GetTime()}
    self:ChessCloseInvitePopup()
    self:Send("CHESS_ACCEPT;"..id,"WHISPER",owner,0,"CHESS_ACCEPT:"..id,20)
    ChatNotice("Вы приняли шахматный вызов игрока "..owner..".")
    self:ScheduleTimer(function()
        local accepted=auction.chess and auction.chess.accepting[id]
        if accepted and GetTime()-accepted.created>=30 then
            auction.chess.accepting[id]=nil
            ChatNotice("Время ожидания начала партии истекло.")
        end
    end,31)
    return true
end

function auction:ChessDeclineInvite(id,owner,reason,fromPopup)
    local pending=self.chess and self.chess.incoming and self.chess.incoming[id]
    if not pending or (owner and pending.owner~=owner) then return false end
    owner=pending.owner
    self.chess.incoming[id]=nil
    self:Send("CHESS_DECLINE;"..id..";"..tostring(reason or "declined"),
        "WHISPER",owner,0,"CHESS_DECLINE:"..id,20)
    if not fromPopup then self:ChessCloseInvitePopup() end
    ChatNotice("Вы отклонили шахматный вызов игрока "..owner..".")
    return true
end

function auction:Handle_CHESS_INVITE(rest,sender)
    local id,version=rest:match("^([%w]+);([^;]*)$")
    if not id or not sender or sender=="" or IsSelf(sender) then return end
    if self.chess.game or self.chess.botGame or InCombat() then
        self:Send("CHESS_DECLINE;"..id..";busy","WHISPER",sender,0,nil,20)
        return
    end
    if next(self.chess.incoming) then
        self:Send("CHESS_DECLINE;"..id..";already_invited","WHISPER",sender,0,nil,20)
        return
    end

    self.chess.incoming[id]={owner=sender,version=version,created=GetTime()}
    if not self:ChessShowInvitePopup(id,sender) then
        self.chess.incoming[id]=nil
        self:Send("CHESS_DECLINE;"..id..";ui_unavailable","WHISPER",sender,0,nil,20)
        ChatNotice("Получен вызов от "..sender..", но окно приглашения не удалось открыть.")
        return
    end
    ChatNotice("Игрок "..sender.." приглашает вас на шахматную партию.")
    self:ScheduleTimer(function()
        local pending=auction.chess and auction.chess.incoming[id]
        if pending and GetTime()-pending.created>=90 then
            auction.chess.incoming[id]=nil
            auction:ChessCloseInvitePopup()
            ChatNotice("Приглашение от "..sender.." истекло.")
        end
    end,91)
end

function auction:ChessStartAndAnnounce(id,opponent,color)
    if InCombat() then return false end
    if not self:ChessStartGame(id,opponent,color) then return false end
    local game=self.chess.game
    game.localCombat=InCombat()
    game.combatSeq=0
    game.remoteCombat=nil
    game.remoteCombatSeq=nil
    self:Send("CHESS_COMBAT;"..id..";0;"..(game.localCombat and "1" or "0"),"WHISPER",opponent,0,nil,20)
    self:ChessSchedulePulse(id)
    self:RefreshChessPanel()
    return true
end

function auction:Handle_CHESS_ACCEPT(rest,sender)
    local id=rest:match("^([%w]+)$")
    local invite=id and self.chess.outgoing[id]
    if not invite or invite.target~=sender then return end
    if GetTime()-invite.created>90 then self.chess.outgoing[id]=nil; return end
    if self.chess.game or self.chess.botGame or InCombat() then
        self:Send("CHESS_DECLINE;"..id..";busy","WHISPER",sender,0,nil,20)
        self.chess.outgoing[id]=nil
        ChatNotice("Вызов не принят: вы уже заняты или находитесь в бою.")
        return
    end
    self.chess.outgoing[id]=nil
    local ownColor=math.random(2)==1 and "w" or "b"
    local opponentColor=ownColor=="w" and "b" or "w"
    if self:ChessStartAndAnnounce(id,sender,ownColor) then
        self:Send("CHESS_START;"..id..";"..opponentColor,"WHISPER",sender,0,nil,20)
        -- Repeat status after START: the initial status can arrive before the
        -- invitee has created its game state.
        self:Send("CHESS_COMBAT;"..id..";0;0","WHISPER",sender,0,nil,20)
        ChatNotice("Партия с "..sender.." началась. Вы играете "..(ownColor=="w" and "белыми" or "чёрными")..".")
    else
        self:Send("CHESS_DECLINE;"..id..";unavailable","WHISPER",sender,0,nil,20)
    end
end

function auction:Handle_CHESS_START(rest,sender)
    local id,color=rest:match("^([^;]+);([wb])$")
    local invite=id and self.chess.accepting[id]
    if not invite or invite.owner~=sender or not color then return end
    if GetTime()-invite.created>30 then self.chess.accepting[id]=nil; return end
    self.chess.accepting[id]=nil
    if self.chess.game or self.chess.botGame or InCombat() then
        self:Send("CHESS_DECLINE;"..id..";busy","WHISPER",sender,0,nil,20)
        ChatNotice("Вызов отменён: невозможно начать партию во время боя или другой игры.")
        return
    end
    if self:ChessStartAndAnnounce(id,sender,color) then
        ChatNotice("Партия с "..sender.." началась. Вы играете "..(color=="w" and "белыми" or "чёрными")..".")
    end
end

function auction:ChessOnCombatEvent(active)
    local game=self.chess and self.chess.game
    if not game or game.ended then return end
    local now=(active==true)
    local changed=(game.localCombat~=now)
    game.localCombat=now
    if changed then
        game.combatSeq=(game.combatSeq or 0)+1
        self:Send("CHESS_COMBAT;"..game.id..";"..game.combatSeq..";"..(now and "1" or "0"),
            "WHISPER",game.opponent,0,nil,20)
    end
    if self.RefreshChessPanel then self:RefreshChessPanel() end
end

function auction:ChessSchedulePulse(id)
    self:ScheduleTimer(function()
        local game=auction.chess and auction.chess.game
        if not game or game.id~=id or game.ended then return end
        local inCombat=InCombat()
        if game.localCombat~=inCombat then
            game.localCombat=inCombat
            game.combatSeq=(game.combatSeq or 0)+1
            auction:Send("CHESS_COMBAT;"..id..";"..game.combatSeq..";"..(inCombat and "1" or "0"),
                "WHISPER",game.opponent,0,nil,20)
        end
        local combat=inCombat and "1" or "0"
        local msg="CHESS_PULSE;"..id..";"..(game.combatSeq or 0)..";"..combat..";"..game.ply..";"..game.engine:fen()
        auction:Send(msg,"WHISPER",game.opponent,3,"CHESS_PULSE:"..id,18)
        if auction.RefreshChessPanel then auction:RefreshChessPanel() end
        auction:ChessSchedulePulse(id)
    end,8)
end

function auction:Handle_CHESS_COMBAT(rest,sender)
    local id,seq,flag=rest:match("^([^;]+);(%d+);([01])$")
    local game=self.chess and self.chess.game
    seq=tonumber(seq)
    if not game or id~=game.id or sender~=game.opponent or game.ended or not seq then return end
    if game.remoteCombatSeq==nil or seq>game.remoteCombatSeq then
        game.remoteCombat=(flag=="1")
        game.remoteCombatSeq=seq
    -- Equal sequence numbers must always describe the same state. Ignore a
    -- contradictory duplicate instead of letting a delayed packet unpause play.
    end
    game.lastSeen=GetTime()
    if self.RefreshChessPanel then self:RefreshChessPanel() end
end

function auction:ChessRequestSync()
    local game=self.chess and self.chess.game
    if not game or game.ended then return end
    if game.syncPending and game.syncRequestedAt and GetTime()-game.syncRequestedAt<4 then return end
    game.syncPending=true
    game.syncRequestedAt=GetTime()
    self:Send("CHESS_SYNC_REQ;"..game.id,"WHISPER",game.opponent,0,nil,20)
    if self.RefreshChessPanel then self:RefreshChessPanel() end
    self:ScheduleTimer(function()
        local current=auction.chess and auction.chess.game
        if current and current.id==game.id and current.syncPending
            and current.syncRequestedAt and GetTime()-current.syncRequestedAt>=4 then
            current.syncPending=false
            auction:ChessRequestSync()
        end
    end,5)
end

function auction:Handle_CHESS_PULSE(rest,sender)
    local id,seq,combat,ply,fen=rest:match("^([^;]+);(%d+);([01]);(%d+);(.+)$")
    local game=self.chess and self.chess.game
    seq=tonumber(seq)
    if not game or id~=game.id or sender~=game.opponent or game.ended or not seq then return end
    if game.remoteCombatSeq==nil or seq>game.remoteCombatSeq then
        game.remoteCombat=(combat=="1")
        game.remoteCombatSeq=seq
    -- Conflicting duplicate sequence numbers are ignored; the last trusted
    -- state remains in force until a newer sequence arrives.
    end
    game.lastSeen=GetTime()
    if tonumber(ply)~=game.ply or fen~=game.engine:fen() then
        self:ChessRequestSync()
    elseif self.RefreshChessPanel then
        self:RefreshChessPanel()
    end
end

function auction:Handle_CHESS_MOVE(rest,sender)
    local id,ply,from,to,prom=rest:match("^([^;]+);(%d+);([a-h][1-8]);([a-h][1-8]);([^;]+)$")
    if not id then return end
    local ok=self:ChessApplyRemoteMove(id,tonumber(ply),from,to,prom,sender)
    if not ok then return end
end

function auction:Handle_CHESS_SYNC_REQ(rest,sender)
    local id=rest:match("^([^;]+)$")
    local game=self.chess and self.chess.game
    if not game or id~=game.id or sender~=game.opponent or game.ended then return end
    local inCombat=InCombat()
    if game.localCombat~=inCombat then self:ChessOnCombatEvent(inCombat) end
    local combat=inCombat and "1" or "0"
    self:Send("CHESS_SYNC;"..id..";"..game.ply..";"..(game.combatSeq or 0)..";"..combat..";"..game.engine:fen(),
        "WHISPER",sender,0,nil,20)
end

function auction:Handle_CHESS_SYNC(rest,sender)
    local id,ply,seq,combat,fen=rest:match("^([^;]+);(%d+);(%d+);([01]);(.+)$")
    local game=self.chess and self.chess.game
    if not game or id~=game.id or sender~=game.opponent or game.ended then return end
    local previousPly=game.ply or 0
    local newPly=tonumber(ply)
    local ok=game.engine:load(fen,true,newPly>previousPly)
    if not ok then ChatNotice("Не удалось принять синхронизацию доски."); return end
    -- The snapshot contains the board position, not the move that produced it.
    -- Clear any previous highlight rather than displaying stale coordinates.
    game.lastMove=nil
    game.ply=newPly
    local over,result,reason=game.engine:game_over()
    game.ended=over
    game.result=over and result or nil
    game.endReason=over and reason or nil
    -- If a move packet was missed while the game was paused, the sync still
    -- produces the same opponent-turn notification exactly once.
    if game.ply>previousPly and game.engine:turn()==game.color
        and self.ChessShowOpponentMoveNotification then
        self:ChessShowOpponentMoveNotification(game)
    end
    seq=tonumber(seq)
    if game.remoteCombatSeq==nil or seq>game.remoteCombatSeq then
        game.remoteCombat=(combat=="1")
        game.remoteCombatSeq=seq
    end
    game.lastSeen=GetTime()
    game.syncPending=false
    game.syncRequestedAt=nil
    self.chessSelected=nil
    ChatNotice("Положение доски синхронизировано.")
    if self.RefreshChessPanel then self:RefreshChessPanel() end
end

function auction:Handle_CHESS_DRAW_OFFER(rest,sender)
    local id,ply=rest:match("^([^;]+);(%d+)$")
    local game=self.chess and self.chess.game
    ply=tonumber(ply)
    if not game or game.ended or id~=game.id or sender~=game.opponent or ply~=game.ply then return end
    if game.engine:turn()~=game.color then return end

    -- If both clients independently offered a draw for this position, both
    -- players have already agreed to the same result.
    if game.drawOffer and game.drawOffer.from=="local" and game.drawOffer.ply==ply then
        self:Send("CHESS_DRAW_ACCEPT;"..id..";"..ply,"WHISPER",sender,0,nil,20)
        self:ChessFinishDraw("Соглашение о ничьей")
        ChatNotice("Ничья согласована.")
        return
    end

    game.drawOffer={from="opponent",ply=ply}
    if self.ChessShowDrawOfferPopup then
        self:ChessShowDrawOfferPopup(sender,ply)
    end
    ChatNotice(sender.." предлагает ничью.")
    if self.RefreshChessPanel then self:RefreshChessPanel() end
end

function auction:Handle_CHESS_DRAW_ACCEPT(rest,sender)
    local id,ply=rest:match("^([^;]+);(%d+)$")
    local game=self.chess and self.chess.game
    ply=tonumber(ply)
    if not game or game.ended or id~=game.id or sender~=game.opponent then return end
    local offer=game.drawOffer
    if not offer or offer.from~="local" or offer.ply~=ply or game.ply~=ply then return end
    self:ChessFinishDraw("Соперник принял предложение ничьей")
    ChatNotice("Соперник согласился на ничью.")
end

function auction:Handle_CHESS_DRAW_DECLINE(rest,sender)
    local id,ply=rest:match("^([^;]+);(%d+)$")
    local game=self.chess and self.chess.game
    ply=tonumber(ply)
    if not game or id~=game.id or sender~=game.opponent then return end
    local offer=game.drawOffer
    if not offer or offer.from~="local" or offer.ply~=ply then return end
    game.drawOffer=nil
    if self.RefreshChessPanel then self:RefreshChessPanel() end
    ChatNotice(sender.." отклонил предложение ничьей.")
end

function auction:Handle_CHESS_DRAW_CLAIM(rest,sender)
    local id,ply,rule=rest:match("^([^;]+);(%d+);([^;]+)$")
    local game=self.chess and self.chess.game
    ply=tonumber(ply)
    if not game or game.ended or id~=game.id or sender~=game.opponent
        or ply~=game.ply or game.engine:turn()==game.color
        or (rule~="threefold" and rule~="fifty") then return end

    local valid=(rule=="threefold" and game.engine:can_claim_threefold())
        or (rule=="fifty" and game.engine:can_claim_fifty_moves())
    if not valid then
        self:Send("CHESS_DRAW_CLAIM_REJECT;"..id..";"..ply..";"..rule,
            "WHISPER",sender,0,nil,20)
        ChatNotice("Не удалось подтвердить техническую ничью соперника.")
        return
    end

    local reason=rule=="threefold" and "Троекратное повторение позиции" or "Правило 50 ходов"
    self:Send("CHESS_DRAW_CLAIM_ACK;"..id..";"..ply..";"..rule,
        "WHISPER",sender,0,nil,20)
    self:ChessFinishDraw(reason)
    ChatNotice(sender.." заявил ничью: "..reason..".")
end

function auction:Handle_CHESS_DRAW_CLAIM_ACK(rest,sender)
    local id,ply,rule=rest:match("^([^;]+);(%d+);([^;]+)$")
    local game=self.chess and self.chess.game
    ply=tonumber(ply)
    local pending=game and game.drawClaimPending
    if not game or game.ended or id~=game.id or sender~=game.opponent
        or not pending or pending.ply~=ply or pending.rule~=rule or game.ply~=ply then return end
    self:ChessFinishDraw(pending.reason)
    ChatNotice("Техническая ничья подтверждена соперником.")
end

function auction:Handle_CHESS_DRAW_CLAIM_REJECT(rest,sender)
    local id,ply,rule=rest:match("^([^;]+);(%d+);([^;]+)$")
    local game=self.chess and self.chess.game
    ply=tonumber(ply)
    local pending=game and game.drawClaimPending
    if not game or game.ended or id~=game.id or sender~=game.opponent
        or not pending or pending.ply~=ply or pending.rule~=rule then return end
    game.drawClaimPending=nil
    if self.RefreshChessPanel then self:RefreshChessPanel() end
    ChatNotice("Соперник не подтвердил техническую ничью. Партия продолжается.")
end

function auction:Handle_CHESS_FINISH(rest,sender)
    local id,ply,result,reason=rest:match("^([^;]+);(%d+);([^;]+);(.*)$")
    local game=self.chess and self.chess.game
    if not game or id~=game.id or sender~=game.opponent then return end
    if tonumber(ply)~=game.ply then self:ChessRequestSync(); return end
    game.ended=true
    game.result=result
    game.endReason=reason
    ChatNotice("Партия завершена: "..(reason~="" and reason or result))
    if self.RefreshChessPanel then self:RefreshChessPanel() end
end

function auction:ChessResign()
    local game=self.chess and self.chess.game
    if not game then return end
    if not game.ended then
        self:Send("CHESS_RESIGN;"..game.id,"WHISPER",game.opponent,0,nil,20)
        ChatNotice("Вы сдались. Партия завершена.")
    end
    self:ChessClearGame(nil)
end

function auction:Handle_CHESS_RESIGN(rest,sender)
    local id=rest:match("^([^;]+)$")
    local game=self.chess and self.chess.game
    if not game or id~=game.id or sender~=game.opponent then return end
    ChatNotice(sender.." сдался. Вы победили!")
    self:ChessClearGame(nil)
end

function auction:Handle_CHESS_ABORT(rest,sender)
    local id=rest:match("^([^;]+)$")
    local game=self.chess and self.chess.game
    if not game or id~=game.id or sender~=game.opponent then return end
    self:ChessClearGame("Соперник отключился или перезагрузил интерфейс. Партия прервана.")
end

function auction:Handle_CHESS_DECLINE(rest,sender)
    local id=rest:match("^([^;]+);")
    if not id then return end
    local game=self.chess and self.chess.game
    if game and game.id==id and game.opponent==sender then
        self:ChessClearGame("Соперник не смог начать партию.")
        return
    end
    local invite=self.chess.outgoing[id]
    if invite and invite.target==sender then
        self.chess.outgoing[id]=nil
        ChatNotice(sender.." отклонил вызов.")
    end
    local pending=self.chess.accepting[id]
    if pending and pending.owner==sender then
        self.chess.accepting[id]=nil
        ChatNotice(sender.." отменил шахматный вызов.")
    end
end

function auction:ChessLogout()
    local game=self.chess and self.chess.game
    if game and not game.ended then
        self:Send("CHESS_ABORT;"..game.id,"WHISPER",game.opponent,0,nil,5)
    end
end

-- Chess invitations use addon messages only; no chat filters or item-link hooks are registered.
