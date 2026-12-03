-- Standalone rules tests for EPBossAuction chess_engine.lua.
EPBossAuction={}
dofile("EPBossAuction/chess_engine.lua")

local function check(condition,message)
    if not condition then error("FAILED: "..message,2) end
end
local function move(game,from,to,promotion)
    local result=game:move({from=from,to=to,promotion=promotion})
    check(result~=nil,"expected legal move "..from..to)
    return result
end
local function containsMove(list,from,to,promotion)
    for _,m in ipairs(list) do
        if m.from==from and m.to==to and (not promotion or m.promotion==promotion) then return true end
    end
    return false
end

-- Start position and basic turn handling.
local game=EPBossAuction.Chess()
check(EPBossAuction.Chess.validate_fen(game:fen()),"start FEN validates")
check(#game:moves({verbose=true})==20,"start position has 20 legal moves")
move(game,"e2","e4")
check(game:turn()=="b","turn changes after white move")
check(game:move({from="e2",to="e5"})==nil,"illegal pawn move rejected")
move(game,"e7","e5")
move(game,"g1","f3")
check(game:turn()=="b","knight move changes turn")
check(game:move({from="b8",to="b6"})==nil,"illegal knight move rejected")

-- Castling rights, path clearance and rook relocation.
game=EPBossAuction.Chess()
move(game,"e2","e4"); move(game,"e7","e5")
move(game,"g1","f3"); move(game,"b8","c6")
move(game,"f1","b5"); move(game,"a7","a6")
move(game,"b5","a4"); move(game,"g8","f6")
check(containsMove(game:moves({verbose=true}),"e1","g1"),"king-side castle is generated")
move(game,"e1","g1")
local board=game:board()
check(board[8][7] and board[8][7].type=="k","white king moved to g1")
check(board[8][6] and board[8][6].type=="r","rook moved to f1")

-- En passant.
game=EPBossAuction.Chess()
move(game,"e2","e4"); move(game,"a7","a6")
move(game,"e4","e5"); move(game,"d7","d5")
check(containsMove(game:moves({verbose=true}),"e5","d6"),"en-passant capture is generated")
move(game,"e5","d6")
board=game:board()
check(board[3][4] and board[3][4].type=="p","white pawn arrived on d6")
check(board[4][4]==false,"captured pawn removed from d5")

-- Promotion options and automatic queen when no promotion is specified.
game=EPBossAuction.Chess("4k3/P7/8/8/8/8/8/4K3 w - - 0 1")
local promotions=game:moves({verbose=true})
check(containsMove(promotions,"a7","a8","q"),"queen promotion exists")
check(containsMove(promotions,"a7","a8","r"),"rook promotion exists")
check(containsMove(promotions,"a7","a8","b"),"bishop promotion exists")
check(containsMove(promotions,"a7","a8","n"),"knight promotion exists")
move(game,"a7","a8")
board=game:board()
check(board[1][1] and board[1][1].type=="q" and board[1][1].color=="w","default promotion is a queen")

-- Fool's mate, checkmate and stalemate.
game=EPBossAuction.Chess()
move(game,"f2","f3"); move(game,"e7","e5")
move(game,"g2","g4"); move(game,"d8","h4")
local over,result,reason=game:game_over()
check(over and result=="0-1" and reason=="Мат","fool's mate is detected")

game=EPBossAuction.Chess("k7/8/1QK5/8/8/8/8/8 b - - 0 1")
over,result,reason=game:game_over()
check(over and result=="1/2-1/2" and reason=="Пат","stalemate is detected")

-- Fifty-move rule.
game=EPBossAuction.Chess("4k3/8/8/8/8/8/8/4K3 w - - 100 51")
over,result,reason=game:game_over()
check(over and reason=="Правило 50 ходов","fifty-move rule is detected")

print("EPBossAuction chess engine tests passed.")
