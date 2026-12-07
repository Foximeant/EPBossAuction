-- EPBossAuction: chess game/session state.
local auction = EPBossAuction

auction.chess = auction.chess or {
    peers = {},
    outgoing = {},
    accepting = {},
    game = nil,
    scanId = nil
}

local function LocalCombat()
    return type(UnitAffectingCombat)=="function" and UnitAffectingCombat("player") and true or false
end

function auction:ChessIsPaused()
    local state=self.chess
    local game=state and (state.game or state.botGame)
    if not game then return true end
    if game.mode=="bot" then return LocalCombat() end
    if LocalCombat() or game.localCombat then return true end
    if game.remoteCombat==nil then return true end
    if game.remoteCombat then return true end
    if game.syncPending then return true end
    if not game.lastSeen or GetTime()-game.lastSeen>35 then return true end
    return false
end

function auction:ChessPausedReason()
    local game=self.chess and (self.chess.game or self.chess.botGame)
    if not game then return "Партия не начата" end
    if game.mode=="bot" then
        if LocalCombat() then return "вы находитесь в бою" end
        return nil
    end
    if LocalCombat() or game.localCombat then return "вы находитесь в бою" end
    if game.remoteCombat==nil then return "ожидаем состояние соперника" end
    if game.remoteCombat then return "соперник находится в бою" end
    if game.syncPending then return "синхронизация доски" end
    if not game.lastSeen or GetTime()-game.lastSeen>35 then return "нет связи с соперником" end
    return nil
end

function auction:ChessStartGame(id, opponent, color)
    if not self.Chess or self.chess.game or self.chess.botGame then return false end
    if LocalCombat() then return false end
    local game={
        id=id,
        opponent=opponent,
        color=color,
        engine=self.Chess(),
        ply=0,
        localCombat=false,
        combatSeq=0,
        remoteCombat=nil,
        remoteCombatSeq=nil,
        lastSeen=GetTime(),
        syncPending=false,
        ended=false
    }
    self.chess.game=game
    self.chessSelected=nil
    if self.ChessClosePromotionPopup then self:ChessClosePromotionPopup() end
    if self.frame then
        self.frame:Show()
        if self.ShowMainTab then self:ShowMainTab("minigames") end
        if self.OpenMiniGame then self:OpenMiniGame("chess") end
    end
    if self.RefreshChessPanel then self:RefreshChessPanel() end
    return true
end

function auction:ChessCanMove()
    local game=self.chess and (self.chess.game or self.chess.botGame)
    if not game or game.ended or game.drawClaimPending or self:ChessIsPaused() then return false end
    return game.engine:turn()==game.color
end

function auction:ChessStartBotGame(color,level)
    if not self.Chess or not self.ChessBot or self.chess.game then return false end
    if self.chess.botGame and self.chess.botGame.botTask then
        self.chess.botGame.botTask:Cancel()
    end
    if color~="w" and color~="b" then color="w" end
    if level~="easy" and level~="medium" and level~="hard" then level="medium" end
    if LocalCombat() then
        if DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff5555[EPBA Chess]|r Нельзя начать шахматы в бою.")
        end
        return false
    end

    local token=tostring(time())..string.format("%04x",math.random(0,65535))
    local game={
        id="bot-"..token,
        mode="bot",
        opponent="Компьютер",
        color=color,
        level=level,
        engine=self.Chess(),
        ply=0,
        ended=false,
        botThinking=false
    }
    self.chess.botGame=game
    self.chessSelected=nil
    if self.ChessClosePromotionPopup then self:ChessClosePromotionPopup() end
    if self.frame then
        self.frame:Show()
        if self.ShowMainTab then self:ShowMainTab("minigames") end
        if self.OpenMiniGame then self:OpenMiniGame("chess") end
    end
    if self.RefreshChessPanel then self:RefreshChessPanel() end

    if color=="b" then
        local gameId=game.id
        self:ScheduleTimer(function()
            local current=auction.chess and auction.chess.botGame
            if current and current.id==gameId then auction:ChessBotPlayMove() end
        end,0.35)
    end
    return true
end

function auction:ChessBotPlayMove()
    local game=self.chess and self.chess.botGame
    if not game or game.ended or game.botThinking
        or game.engine:turn()==game.color or LocalCombat() then return false end

    game.botThinking=true
    local gameId=game.id
    if self.RefreshChessPanel then self:RefreshChessPanel() end

    game.botTask=self.ChessBot.start(game.engine,game.level,function(move,err)
        local current=auction.chess and auction.chess.botGame
        if not current or current.id~=gameId then return end
        current.botTask=nil
        current.botThinking=false
        if current.ended then
            if auction.RefreshChessPanel then auction:RefreshChessPanel() end
            return
        end
        if err then
            current.ended=true
            current.endReason="Ошибка расчёта компьютера"
            if DEFAULT_CHAT_FRAME then
                DEFAULT_CHAT_FRAME:AddMessage("|cffff5555[EPBA Chess]|r Ошибка бота: "..tostring(err))
            end
            if auction.RefreshChessPanel then auction:RefreshChessPanel() end
            return
        end
        if not move then
            local over,result,reason=current.engine:game_over()
            if over then
                current.ended=true
                current.result=result
                current.endReason=reason
            end
            if auction.RefreshChessPanel then auction:RefreshChessPanel() end
            return
        end

        local applied=current.engine:move({from=move.from,to=move.to,promotion=move.promotion})
        if not applied then
            current.ended=true
            current.endReason="Не удалось применить ход компьютера"
            if auction.RefreshChessPanel then auction:RefreshChessPanel() end
            return
        end
        current.lastMove={
            from=applied.from,to=applied.to,promotion=applied.promotion,color=applied.color
        }
        current.ply=current.ply+1
        local over,result,reason=current.engine:game_over()
        if over then
            current.ended=true
            current.result=result
            current.endReason=reason
        end
        if auction.RefreshChessPanel then auction:RefreshChessPanel() end
    end,{
        sliceNodes=16,
        interval=0.005,
        onProgress=function(nodes)
            local current=auction.chess and auction.chess.botGame
            if current and current.id==gameId then
                current.botNodes=nodes
                if nodes%128==0 and auction.RefreshChessPanel then
                    auction:RefreshChessPanel()
                end
            end
        end
    })
    return true
end

function auction:ChessBotResign()
    local game=self.chess and self.chess.botGame
    if not game then return false end
    if game.botTask then
        game.botTask:Cancel()
        game.botTask=nil
    end
    game.botThinking=false
    if game.ended then
        self.chess.botGame=nil
        self.chessSelected=nil
        if self.ChessClosePromotionPopup then self:ChessClosePromotionPopup() end
    else
        game.ended=true
        game.result=game.color=="w" and "0-1" or "1-0"
        game.endReason="Вы сдались. Победил компьютер"
    end
    if self.RefreshChessPanel then self:RefreshChessPanel() end
    return true
end

function auction:ChessApplyLocalMove(from,to,promotion)
    local game=self.chess and (self.chess.game or self.chess.botGame)
    if not game or not self:ChessCanMove() then return false,"Сейчас ходить нельзя" end

    local move=game.engine:move({from=from,to=to,promotion=promotion})
    if not move then return false,"Недопустимый ход" end

    game.lastMove={
        from=move.from,
        to=move.to,
        promotion=move.promotion,
        color=move.color
    }

    if game.mode=="bot" then
        game.ply=game.ply+1
        local over,result,reason=game.engine:game_over()
        if over then
            game.ended=true
            game.result=result
            game.endReason=reason
        else
            local gameId=game.id
            self:ScheduleTimer(function()
                local current=auction.chess and auction.chess.botGame
                if current and current.id==gameId and not current.ended then
                    auction:ChessBotPlayMove()
                end
            end,0.35)
        end
        if self.RefreshChessPanel then self:RefreshChessPanel() end
        return true
    end
    -- Making a move rejects an incoming draw offer under the normal chess rule.
    if game.drawOffer and game.drawOffer.from=="opponent" then
        self:Send("CHESS_DRAW_DECLINE;"..game.id..";"..tostring(game.drawOffer.ply),
            "WHISPER",game.opponent,0,nil,20)
        game.drawOffer=nil
        if self.ChessCloseDrawPopup then self:ChessCloseDrawPopup() end
    end
    game.ply=game.ply+1
    local over,result,reason=game.engine:game_over()
    if over then
        game.ended=true
        game.result=result
        game.endReason=reason
        game.drawOffer=nil
        if self.ChessCloseDrawPopup then self:ChessCloseDrawPopup() end
    end

    -- The final move must reach the opponent before the terminal notification.
    self:Send("CHESS_MOVE;"..game.id..";"..game.ply..";"..move.from..";"..move.to..";"..(move.promotion or "-"),
        "WHISPER",game.opponent,0,nil,20)
    if over then
        self:Send("CHESS_FINISH;"..game.id..";"..game.ply..";"..tostring(result)..";"..tostring(reason or "game over"),
            "WHISPER",game.opponent,0,nil,20)
    end

    if self.RefreshChessPanel then self:RefreshChessPanel() end
    return true
end

function auction:ChessApplyRemoteMove(id,ply,from,to,promotion,sender)
    local game=self.chess and self.chess.game
    if not game or game.id~=id or game.opponent~=sender or game.ended then return false end
    if self:ChessIsPaused() then
        self:ChessRequestSync()
        return false
    end
    if tonumber(ply)~=game.ply+1 or game.engine:turn()==game.color then
        self:ChessRequestSync()
        return false
    end

    local move=game.engine:move({from=from,to=to,promotion=promotion~="-" and promotion or nil})
    if not move then
        self:ChessRequestSync()
        return false
    end

    game.lastMove={
        from=move.from,
        to=move.to,
        promotion=move.promotion,
        color=move.color
    }
    -- An opponent move declines our pending draw offer.
    if game.drawOffer and game.drawOffer.from=="local" then
        game.drawOffer=nil
    end
    game.ply=tonumber(ply)
    game.lastSeen=GetTime()
    local over,result,reason=game.engine:game_over()
    if over then
        game.ended=true
        game.result=result
        game.endReason=reason
        game.drawOffer=nil
        if self.ChessCloseDrawPopup then self:ChessCloseDrawPopup() end
    end
    if self.ChessShowOpponentMoveNotification then
        self:ChessShowOpponentMoveNotification(game)
    end
    if self.RefreshChessPanel then self:RefreshChessPanel() end
    return true
end

function auction:ChessFinishDraw(reason)
    local game=self.chess and self.chess.game
    if not game or game.ended then return false end
    game.ended=true
    game.result="1/2-1/2"
    game.endReason=reason or "Ничья"
    game.drawOffer=nil
    game.drawClaimPending=nil
    if self.ChessCloseDrawPopup then self:ChessCloseDrawPopup() end
    if self.RefreshChessPanel then self:RefreshChessPanel() end
    return true
end

function auction:ChessSendDrawOffer()
    local game=self.chess and self.chess.game
    if not game or game.ended or game.drawOffer then return false end
    if game.ply<2 or game.engine:turn()==game.color
        or not game.lastMove or game.lastMove.color~=game.color then
        return false
    end
    game.drawOffer={from="local",ply=game.ply}
    self:Send("CHESS_DRAW_OFFER;"..game.id..";"..game.ply,
        "WHISPER",game.opponent,0,nil,20)
    if self.RefreshChessPanel then self:RefreshChessPanel() end
    return true
end

function auction:ChessClaimDraw()
    local game=self.chess and self.chess.game
    if not game or game.ended or not self:ChessCanMove() then return false end
    local reason,rule=game.engine:draw_claim_reason()
    if not rule then return false end
    game.drawClaimPending={ply=game.ply,rule=rule,reason=reason}
    game.drawOffer=nil
    if self.ChessCloseDrawPopup then self:ChessCloseDrawPopup() end
    self:Send("CHESS_DRAW_CLAIM;"..game.id..";"..game.ply..";"..rule,
        "WHISPER",game.opponent,0,nil,20)
    local gameId,claimedPly,claimedRule=game.id,game.ply,rule
    self:ScheduleTimer(function()
        local current=auction.chess and auction.chess.game
        local pending=current and current.drawClaimPending
        if current and current.id==gameId and pending
            and pending.ply==claimedPly and pending.rule==claimedRule then
            current.drawClaimPending=nil
            if DEFAULT_CHAT_FRAME then
                DEFAULT_CHAT_FRAME:AddMessage("|cff66ccff[EPBA Chess]|r Не удалось получить подтверждение технической ничьей. Запрашиваем синхронизацию.")
            end
            if auction.RefreshChessPanel then auction:RefreshChessPanel() end
            auction:ChessRequestSync()
        end
    end,6)
    if self.RefreshChessPanel then self:RefreshChessPanel() end
    return true
end

function auction:ChessAcceptDrawOffer()
    local game=self.chess and self.chess.game
    local offer=game and game.drawOffer
    if not game or game.ended or not offer or offer.from~="opponent" then return false end
    self:Send("CHESS_DRAW_ACCEPT;"..game.id..";"..tostring(offer.ply),
        "WHISPER",game.opponent,0,nil,20)
    self:ChessFinishDraw("Соглашение о ничьей")
    return true
end

function auction:ChessRejectDrawOffer()
    local game=self.chess and self.chess.game
    local offer=game and game.drawOffer
    if not game or game.ended or not offer or offer.from~="opponent" then return false end
    self:Send("CHESS_DRAW_DECLINE;"..game.id..";"..tostring(offer.ply),
        "WHISPER",game.opponent,0,nil,20)
    game.drawOffer=nil
    if self.ChessCloseDrawPopup then self:ChessCloseDrawPopup() end
    if self.RefreshChessPanel then self:RefreshChessPanel() end
    return true
end

function auction:ChessClearGame(message)
    local game=self.chess and self.chess.game
    if not game then return end
    game.ended=true
    self.chess.game=nil
    self.chessSelected=nil
    if self.ChessClosePromotionPopup then self:ChessClosePromotionPopup() end
    if self.ChessCloseDrawPopup then self:ChessCloseDrawPopup() end
    if self.RefreshChessPanel then self:RefreshChessPanel() end
    if message and DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff66ccff[EPBA Chess]|r "..message)
    end
end
