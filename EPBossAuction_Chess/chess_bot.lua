-- Local chess opponent for EPBossAuction (Lua 5.1).
-- All candidate moves come from the shared legal chess engine.
local auction=EPBossAuction
local Bot={}
auction.ChessBot=Bot

local PIECE_VALUE={p=100,n=315,b=330,r=500,q=900,k=0}
local MAX_NODES=4000

local function sign(color)
    return color=="w" and 1 or -1
end

local function evaluate(engine,perspective)
    local board=engine:board()
    local score=0
    for r=1,8 do
        for c=1,8 do
            local piece=board[r][c]
            if piece then
                local value=PIECE_VALUE[piece.type] or 0
                local advance=piece.type=="p" and ((piece.color=="w" and 7-r or r-2)*5) or 0
                local center=0
                if piece.type=="n" or piece.type=="b" or piece.type=="q" then
                    center=(7-math.abs(4.5-r)-math.abs(4.5-c))*3
                elseif piece.type=="p" then
                    center=(7-math.abs(4.5-c))*2
                end
                local positional=advance+center
                score=score+sign(piece.color)*(value+positional)
            end
        end
    end
    return score*sign(perspective)
end

local function moveOrderScore(engine,move)
    local board=engine:board()
    local fromRank=tonumber(move.from:sub(2,2))
    local fromFile=move.from:sub(1,1):byte()-96
    local toRank=tonumber(move.to:sub(2,2))
    local toFile=move.to:sub(1,1):byte()-96
    local attacker=board[9-fromRank] and board[9-fromRank][fromFile]
    local target=board[9-toRank] and board[9-toRank][toFile]
    local score=0
    if target then
        score=score+10*(PIECE_VALUE[target.type] or 0)-(PIECE_VALUE[attacker and attacker.type or "p"] or 0)
    end
    if move.promotion then score=score+((PIECE_VALUE[move.promotion] or 0)-100)*8 end
    if move.to=="e4" or move.to=="d4" or move.to=="e5" or move.to=="d5" then score=score+24 end
    if move.castle then score=score+30 end
    return score
end

local function orderedMoves(engine,moves)
    local decorated={}
    for _,move in ipairs(moves) do
        decorated[#decorated+1]={move=move,score=moveOrderScore(engine,move)+math.random()}
    end
    table.sort(decorated,function(a,b) return a.score>b.score end)
    local result={}
    for _,item in ipairs(decorated) do result[#result+1]=item.move end
    return result
end

local function terminalScore(engine,perspective,ply)
    local over,result=engine:game_over()
    if not over then return nil end
    if result=="1/2-1/2" then return 0 end
    local winner=result=="1-0" and "w" or "b"
    return winner==perspective and (100000-ply) or (-100000+ply)
end

local function search(engine,depth,alpha,beta,perspective,context,ply)
    context.nodes=context.nodes+1
    local terminal=terminalScore(engine,perspective,ply)
    if terminal~=nil then return terminal end
    if depth<=0 or context.nodes>=context.limit then
        return evaluate(engine,perspective)
    end

    local moves=orderedMoves(engine,engine:moves({verbose=true}))
    if #moves==0 then return evaluate(engine,perspective) end
    local maximizing=engine:turn()==perspective
    local best=maximizing and -math.huge or math.huge

    for _,move in ipairs(moves) do
        local child=engine:clone()
        if child:move({from=move.from,to=move.to,promotion=move.promotion}) then
            local score=search(child,depth-1,alpha,beta,perspective,context,ply+1)
            if maximizing then
                if score>best then best=score end
                if best>alpha then alpha=best end
            else
                if score<best then best=score end
                if best<beta then beta=best end
            end
            if beta<=alpha or context.nodes>=context.limit then break end
        end
    end
    return best
end

local LEVELS={
    easy={depth=0,label="Лёгкий"},
    medium={depth=2,label="Средний"},
    hard={depth=3,label="Сложный"}
}

function Bot.levelLabel(level)
    local def=LEVELS[level or "medium"]
    return def and def.label or LEVELS.medium.label
end

function Bot.choose(engine,level)
    if not engine or type(engine.moves)~="function" then return nil end
    local moves=engine:moves({verbose=true})
    if #moves==0 then return nil end

    level=LEVELS[level] and level or "medium"
    if level=="easy" then
        local move=moves[math.random(#moves)]
        return {from=move.from,to=move.to,promotion=move.promotion}
    end

    local perspective=engine:turn()
    local depth=LEVELS[level].depth
    local ordered=orderedMoves(engine,moves)
    local bestScore=-math.huge
    local best={}
    local alpha,beta=-math.huge,math.huge
    local context={nodes=0,limit=MAX_NODES}

    for _,move in ipairs(ordered) do
        local child=engine:clone()
        if child:move({from=move.from,to=move.to,promotion=move.promotion}) then
            local score=search(child,depth-1,alpha,beta,perspective,context,1)
            if score>bestScore then
                bestScore=score
                best={move}
            elseif score==bestScore then
                best[#best+1]=move
            end
            if bestScore>alpha then alpha=bestScore end
            if context.nodes>=context.limit then break end
        end
    end

    if #best==0 then
        local move=moves[math.random(#moves)]
        return {from=move.from,to=move.to,promotion=move.promotion}
    end
    local chosen=best[math.random(#best)]
    return {from=chosen.from,to=chosen.to,promotion=chosen.promotion}
end

return Bot
