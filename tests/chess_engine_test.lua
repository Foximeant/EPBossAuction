-- Standalone rules tests for EPBossAuction chess_engine.lua.
EPBossAuction={}
dofile("EPBossAuction_Games/Chess/chess_engine.lua")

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

-- An explicit promotion choice must be respected for all four piece types.
local promotionCases={{"q","q"},{"r","r"},{"b","b"},{"n","n"}}
for _,case in ipairs(promotionCases) do
    game=EPBossAuction.Chess("4k3/P7/8/8/8/8/8/4K3 w - - 0 1")
    move(game,"a7","a8",case[1])
    board=game:board()
    check(board[1][1] and board[1][1].type==case[2] and board[1][1].color=="w",
        "explicit "..case[1].." promotion is applied")
end

-- Fool's mate, checkmate and stalemate.
game=EPBossAuction.Chess()
move(game,"f2","f3"); move(game,"e7","e5")
move(game,"g2","g4"); move(game,"d8","h4")
local over,result,reason=game:game_over()
check(over and result=="0-1" and reason=="Мат","fool's mate is detected")

game=EPBossAuction.Chess("k7/8/1QK5/8/8/8/8/8 b - - 0 1")
over,result,reason=game:game_over()
check(over and result=="1/2-1/2" and reason=="Пат","stalemate is detected")

-- Explicit check detection without checkmate.
game=EPBossAuction.Chess("4k3/8/8/8/8/8/4Q3/4K3 b - - 0 1")
check(game:in_check(),"black king is detected in check")
check(not game:in_checkmate(),"a legal escape means this is not mate")
check(game:status()=="check","status API reports check")
check(game:king_square("b")=="e8","king square is exposed for the UI")
check(game:is_square_attacked("e8","w"),"queen attack on the king square is detected")

-- A king cannot capture a protected queen or move onto an attacked square.
game=EPBossAuction.Chess("4r1k1/8/8/8/8/8/4q3/4K3 w - - 0 1")
check(game:in_check(),"white king is checked by the adjacent queen")
check(game:is_square_attacked("e2","b"),"black rook protects the queen square")
check(not containsMove(game:moves({verbose=true}),"e1","e2"),
    "king cannot capture the queen because the square is protected by a rook")
check(game:move({from="e1",to="e2"})==nil,"illegal king capture of defended queen is rejected")

-- Capturing an undefended queen with the king is legal in chess.
game=EPBossAuction.Chess("6k1/8/8/8/8/8/4q3/4K3 w - - 0 1")
check(not game:is_square_attacked("e2","b"),"the enemy queen square is undefended")
move(game,"e1","e2")
board=game:board()
check(board[7][5] and board[7][5].type=="k" and board[7][5].color=="w",
    "king may capture an undefended queen")

-- A pinned piece cannot move away and expose its own king to check.
game=EPBossAuction.Chess("k3r3/8/8/8/8/8/4R3/4K3 w - - 0 1")
check(not game:in_check(),"the white rook currently blocks the attack on its king")
check(game:move({from="e2",to="d2"})==nil,
    "pinned rook cannot move away and expose the king")
move(game,"e2","e3")

-- Fool's mate must be reported as checkmate, not only a generic game over.
game=EPBossAuction.Chess()
move(game,"f2","f3"); move(game,"e7","e5")
move(game,"g2","g4"); move(game,"d8","h4")
check(game:in_check(),"fool's mate position is check")
check(game:in_checkmate(),"fool's mate is a checkmate")
check(game:status()=="checkmate","status API reports checkmate")

-- Dead positions are drawn automatically when mate is impossible.
game=EPBossAuction.Chess("4k3/8/8/8/8/8/8/4K2B w - - 0 1")
over,result,reason=game:game_over()
check(over and result=="1/2-1/2" and reason:find("Мёртвая позиция",1,true),
    "king and bishop versus king is a dead position")

game=EPBossAuction.Chess("4k3/8/8/8/8/8/8/2B1K1b1 w - - 0 1")
check(game:dead_position(),"bishops confined to the same square colour are dead")

-- Threefold repetition is claimable, while fivefold repetition is automatic.
game=EPBossAuction.Chess()
local function repeatKnightCycle()
    move(game,"g1","f3"); move(game,"g8","f6")
    move(game,"f3","g1"); move(game,"f6","g8")
end
repeatKnightCycle()
check(game:repetition_count()==2,"the initial position has appeared twice")
check(not game:can_claim_threefold(),"two occurrences do not allow a repetition claim")
repeatKnightCycle()
check(game:repetition_count()==3,"the initial position has appeared three times")
check(game:can_claim_threefold(),"threefold repetition can be claimed")
over=game:game_over()
check(not over,"threefold repetition does not end the game automatically")
repeatKnightCycle()
repeatKnightCycle()
check(game:repetition_count()==5,"the initial position has appeared five times")
over,result,reason=game:game_over()
check(over and result=="1/2-1/2" and reason=="Пятикратное повторение позиции",
    "fivefold repetition ends the game automatically")

-- A full resync can preserve known repetition history without counting the
-- same snapshot twice; a fresh FEN load starts a new history.
game=EPBossAuction.Chess()
repeatKnightCycle()
repeatKnightCycle()
local snapshot=game:fen()
check(game:load(snapshot,true,false),"position snapshot loads while preserving history")
check(game:repetition_count()==3,"resync without a new ply does not count a duplicate")
check(game:load(snapshot,true,true),"advanced snapshot loads and records the new position")
check(game:repetition_count()==4,"advanced resync records the position once")
check(game:load(snapshot),"standalone FEN load starts fresh repetition history")
check(game:repetition_count()==1,"fresh FEN load has one initial occurrence")

-- Fifty moves per side without a pawn move or capture are claimable, not automatic.
game=EPBossAuction.Chess("4k2r/8/8/8/8/8/8/R3K3 w - - 100 51")
check(game:can_claim_fifty_moves(),"fifty-move rule can be claimed at 100 halfmoves")
over=game:game_over()
check(not over,"the fifty-move rule is not automatic")

-- Seventy-five moves per side without a pawn move or capture are automatic.
game=EPBossAuction.Chess("4k2r/8/8/8/8/8/8/R3K3 w - - 150 76")
over,result,reason=game:game_over()
check(over and result=="1/2-1/2" and reason=="Правило 75 ходов",
    "seventy-five-move rule ends the game automatically")

print("EPBossAuction chess engine tests passed.")
