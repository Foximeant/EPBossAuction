-- Standalone tests for the local chess opponent.
EPBossAuction={}
local auction=EPBossAuction
dofile("EPBossAuction_Chess/chess_engine.lua")
dofile("EPBossAuction_Chess/chess_bot.lua")

local function check(condition,message)
    if not condition then error("FAILED: "..message,2) end
end

local function assertLegal(engine,move,message)
    check(type(move)=="table" and move.from and move.to,message.." returns a move")
    local legal=engine:moves({verbose=true})
    for _,candidate in ipairs(legal) do
        if candidate.from==move.from and candidate.to==move.to
            and (candidate.promotion or nil)==(move.promotion or nil) then
            return
        end
    end
    error("FAILED: "..message.." returns a legal move",2)
end

math.randomseed(918273)
local game=EPBossAuction.Chess()
local clone=game:clone()
check(clone:fen()==game:fen(),"engine clone starts at the same position")
local cloneMove=clone:move("e2e4")
check(cloneMove~=nil and game:fen()~=clone:fen(),"engine clone does not mutate the original")
moveCount=#game:moves()
check(moveCount==20,"original start position remains unchanged")

for _,level in ipairs({"easy","medium","hard"}) do
    game=EPBossAuction.Chess()
    local move=EPBossAuction.ChessBot.choose(game,level)
    assertLegal(game,move,level.." bot")
    local applied=game:move({from=move.from,to=move.to,promotion=move.promotion})
    check(applied~=nil,level.." bot move is accepted by the rules engine")
end

-- Tactical test: take an undefended queen instead of playing a quiet move.
game=EPBossAuction.Chess("4k3/8/8/3q4/8/8/8/3RK3 w - - 0 1")
local captureFound=false
for _,candidate in ipairs(game:moves({verbose=true})) do
    if candidate.from=="d1" and candidate.to=="d5" then captureFound=true end
end
check(captureFound,"rules engine generates rook capture of the free queen")
local captureProbe=game:clone()
check(captureProbe:move("d1d5")~=nil,"rules engine accepts the free queen capture")
local blunderProbe=game:clone()
check(blunderProbe:move("d1d3")~=nil,"rules engine accepts the test blunder")
local blunderReplies=blunderProbe:moves({verbose=true})
local queenCanTakeRook=false
for _,candidate in ipairs(blunderReplies) do
    if candidate.from=="d5" and candidate.to=="d3" then queenCanTakeRook=true end
end
check(queenCanTakeRook,"rules engine allows the black queen to capture a rook left on d3")
local queenCapture=EPBossAuction.ChessBot.choose(game,"medium")
check(queenCapture.from=="d1" and queenCapture.to=="d5",
    "medium bot takes an undefended queen (chose "..tostring(queenCapture.from)..tostring(queenCapture.to)..")")

-- Tactical test: find a forced mate in one.
game=EPBossAuction.Chess("7k/8/5KQ1/8/8/8/8/8 w - - 0 1")
local mateMove=EPBossAuction.ChessBot.choose(game,"medium")
local mateProbe=game:clone()
check(mateProbe:move({from=mateMove.from,to=mateMove.to,promotion=mateMove.promotion})~=nil,
    "mate candidate is a legal move")
local mateOver,mateResult,mateReason=mateProbe:game_over()
check(mateOver and mateResult=="1-0" and mateReason=="Мат",
    "medium bot finds checkmate in one")

-- The bot can move as either color and sees the current side to move.
game=EPBossAuction.Chess()
check(game:move("e2e4")~=nil,"white opening move is applied")
local blackMove=EPBossAuction.ChessBot.choose(game,"medium")
assertLegal(game,blackMove,"black bot")

-- Special moves are returned with promotion choices by the shared rules engine.
game=EPBossAuction.Chess("4k3/P7/8/8/8/8/8/4K3 w - - 0 1")
local promotion=EPBossAuction.ChessBot.choose(game,"hard")
assertLegal(game,promotion,"bot handles a promotion position")
check(promotion.promotion~=nil,"promotion choice is explicit")

-- Exercise the local game controller without a WoW client.
dofile("EPBossAuction_Chess/chess_game.lua")
UnitAffectingCombat=function() return false end
time=function() return 123456 end
local timers={}
auction.ScheduleTimer=function(self,callback,delay)
    timers[#timers+1]={callback=callback,delay=delay}
end

check(auction:ChessStartBotGame("w","easy"),"start local game as White")
check(auction.chess.botGame~=nil and auction.chess.game==nil,"bot game is separate from PvP")
check(auction:ChessCanMove(),"player can move when playing White")
check(auction:ChessApplyLocalMove("e2","e4"),"player move is accepted in bot mode")
check(not auction:ChessCanMove(),"player waits while the bot has the move")
check(#timers==1 and timers[1].delay>0,"bot response is scheduled")
local firstTimer=table.remove(timers,1)
firstTimer.callback()
check(auction.chess.botGame.ply==2,"bot response increments the local ply")
check(auction:ChessCanMove(),"player can move again after the bot reply")

check(auction:ChessStartBotGame("b","medium"),"start a fresh local game as Black")
check(not auction:ChessCanMove(),"computer has the opening move when player chooses Black")
check(#timers==1,"computer opening move is scheduled")
table.remove(timers,1).callback()
check(auction.chess.botGame.ply==1,"computer makes the opening move")
check(auction:ChessCanMove(),"Black player can move after the computer opening")
check(auction:ChessBotResign(),"player can resign from the local game")
check(auction.chess.botGame.ended and auction.chess.botGame.result=="1-0",
    "resignation awards the win to the computer")
check(auction:ChessBotResign(),"finished local game can be closed")
check(auction.chess.botGame==nil,"closing a bot game clears only the local session")

print("EPBossAuction chess bot tests passed.")
