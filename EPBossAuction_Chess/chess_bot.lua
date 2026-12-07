-- Local chess opponent for EPBossAuction (Lua 5.1).
-- Legal move generation is always delegated to the shared chess rules engine.
local auction=EPBossAuction
local Bot={}
auction.ChessBot=Bot

local PIECE_VALUE={p=100,n=320,b=335,r=500,q=900,k=0}
local MAX_NODES=9000
local DEFAULT_SLICE_NODES=16
local DEFAULT_SLICE_DELAY=0.005
local QUIESCENCE_DEPTH=4

local function sign(color)
    return color=="w" and 1 or -1
end

local function squareCenter(r,c)
    return 7-math.abs(4.5-r)-math.abs(4.5-c)
end

local function findKing(board,color)
    for r=1,8 do
        for c=1,8 do
            local piece=board[r][c]
            if piece and piece.type=="k" and piece.color==color then return r,c end
        end
    end
    return nil,nil
end

local function evaluate(engine,perspective)
    local board=engine:board()
    local score=0
    local pawnFiles={w={},b={}}
    local bishops={w=0,b=0}
    local nonPawnMaterial=0
    local rooks={w={},b={}}

    for r=1,8 do
        for c=1,8 do
            local piece=board[r][c]
            if piece then
                local color=piece.color
                local kind=piece.type
                local value=PIECE_VALUE[kind] or 0
                score=score+sign(color)*value
                if kind=="p" then
                    pawnFiles[color][c]=(pawnFiles[color][c] or 0)+1
                    local advance=color=="w" and (7-r) or (r-2)
                    score=score+sign(color)*(advance*7+squareCenter(r,c)*3)
                elseif kind=="n" then
                    score=score+sign(color)*(squareCenter(r,c)*10)
                    if (color=="w" and r~=8) or (color=="b" and r~=1) then
                        score=score+sign(color)*10
                    end
                    nonPawnMaterial=nonPawnMaterial+value
                elseif kind=="b" then
                    bishops[color]=bishops[color]+1
                    score=score+sign(color)*(squareCenter(r,c)*6)
                    if (color=="w" and r~=8) or (color=="b" and r~=1) then
                        score=score+sign(color)*8
                    end
                    nonPawnMaterial=nonPawnMaterial+value
                elseif kind=="r" then
                    rooks[color][#rooks[color]+1]=c
                    nonPawnMaterial=nonPawnMaterial+value
                elseif kind=="q" then
                    score=score+sign(color)*(squareCenter(r,c)*2)
                    nonPawnMaterial=nonPawnMaterial+value
                end
            end
        end
    end

    for _,color in ipairs({"w","b"}) do
        local enemy=color=="w" and "b" or "w"
        local files=pawnFiles[color]
        for file,count in pairs(files) do
            if count>1 then score=score-sign(color)*14*(count-1) end
            if not files[file-1] and not files[file+1] then
                score=score-sign(color)*10*count
            end
        end

        for r=1,8 do
            for c=1,8 do
                local piece=board[r][c]
                if piece and piece.type=="p" and piece.color==color then
                    local passed=true
                    for er=1,8 do
                        for ec=math.max(1,c-1),math.min(8,c+1) do
                            local other=board[er][ec]
                            if other and other.type=="p" and other.color==enemy then
                                local ahead=false
                                if color=="w" then ahead=er<r else ahead=er>r end
                                if ahead then passed=false end
                            end
                        end
                    end
                    if passed then
                        local advance=color=="w" and (7-r) or (r-2)
                        score=score+sign(color)*(18+advance*11)
                    end
                end
            end
        end

        if bishops[color]>=2 then score=score+sign(color)*28 end
        for _,file in ipairs(rooks[color]) do
            local ownPawn=files[file] or 0
            local enemyPawn=pawnFiles[enemy][file] or 0
            if ownPawn==0 and enemyPawn==0 then score=score+sign(color)*18
            elseif ownPawn==0 then score=score+sign(color)*10 end
        end
    end

    for _,color in ipairs({"w","b"}) do
        local row,col=findKing(board,color)
        if row and col then
            local kingSafety=0
            if nonPawnMaterial<1500 then
                kingSafety=kingSafety+squareCenter(row,col)*7
            else
                local home=color=="w" and 8 or 1
                if row==home and (col==7 or col==3) then
                    kingSafety=kingSafety+28
                elseif row==home and (col==5 or col==4) then
                    kingSafety=kingSafety-18
                end
                local enemy=color=="w" and "b" or "w"
                local attacked=0
                for dr=-1,1 do
                    for dc=-1,1 do
                        local r,c=row+dr,col+dc
                        if r>=1 and r<=8 and c>=1 and c<=8
                            and engine:is_square_attacked(string.char(96+c)..tostring(9-r),enemy) then
                            attacked=attacked+1
                        end
                    end
                end
                kingSafety=kingSafety-attacked*7
                if engine:in_check(color) then kingSafety=kingSafety-30 end
            end
            score=score+sign(color)*kingSafety
        end
    end

    score=score+sign(engine:turn())*8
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
    if move.ep then
        score=score+10*PIECE_VALUE.p-(PIECE_VALUE[attacker and attacker.type or "p"] or 0)
    elseif target then
        score=score+10*(PIECE_VALUE[target.type] or 0)-(PIECE_VALUE[attacker and attacker.type or "p"] or 0)
    end
    if move.promotion then score=score+((PIECE_VALUE[move.promotion] or 0)-100)*10 end
    if move.castle then score=score+45 end
    score=score+squareCenter(9-toRank,toFile)*2
    return score
end

local function orderedMoves(engine,moves)
    local decorated={}
    for _,move in ipairs(moves) do
        decorated[#decorated+1]={move=move,score=moveOrderScore(engine,move)}
    end
    table.sort(decorated,function(a,b)
        if a.score==b.score then
            if a.move.from==b.move.from then return a.move.to<b.move.to end
            return a.move.from<b.move.from
        end
        return a.score>b.score
    end)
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

local function isCapture(engine,move)
    if move.ep then return true end
    local rank=tonumber(move.to:sub(2,2))
    local file=move.to:sub(1,1):byte()-96
    local board=engine:board()
    return board[9-rank] and board[9-rank][file] and true or false
end

local function visitNode(context)
    context.nodes=context.nodes+1
    if context.sliceNodes and context.nodes%context.sliceNodes==0 then
        coroutine.yield(context.nodes)
    end
end

local function quiescence(engine,alpha,beta,perspective,context,ply,remaining)
    visitNode(context)
    if context.nodes>=context.limit then return evaluate(engine,perspective) end
    local terminal=terminalScore(engine,perspective,ply)
    if terminal~=nil then return terminal end

    local inCheck=engine:in_check(engine:turn())
    local maximizing=engine:turn()==perspective
    local standPat=evaluate(engine,perspective)

    if not inCheck then
        if maximizing then
            if standPat>=beta then return beta end
            if standPat>alpha then alpha=standPat end
        else
            if standPat<=alpha then return alpha end
            if standPat<beta then beta=standPat end
        end
        if remaining<=0 then return standPat end
    elseif remaining<=-2 then
        return standPat-250
    end

    local moves=engine:moves({verbose=true})
    if #moves==0 then return standPat end
    local tactical={}
    if inCheck then
        tactical=moves
    else
        for _,move in ipairs(moves) do
            if isCapture(engine,move) or move.promotion then tactical[#tactical+1]=move end
        end
    end
    if #tactical==0 then return standPat end

    tactical=orderedMoves(engine,tactical)
    local best=maximizing and -math.huge or math.huge
    for _,move in ipairs(tactical) do
        local child=engine:clone()
        if child:move({from=move.from,to=move.to,promotion=move.promotion}) then
            local score=quiescence(child,alpha,beta,perspective,context,ply+1,remaining-1)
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
    if best==-math.huge or best==math.huge then return standPat end
    return best
end

local function search(engine,depth,alpha,beta,perspective,context,ply)
    visitNode(context)
    if context.nodes>=context.limit then return evaluate(engine,perspective) end
    local terminal=terminalScore(engine,perspective,ply)
    if terminal~=nil then return terminal end
    if depth<=0 then return quiescence(engine,alpha,beta,perspective,context,ply,QUIESCENCE_DEPTH) end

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
    medium={depth=4,label="Средний"},
    hard={depth=5,label="Сложный"}
}

function Bot.levelLabel(level)
    local def=LEVELS[level or "medium"]
    return def and def.label or LEVELS.medium.label
end

function Bot.choose(engine,level,options)
    options=options or {}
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
    local bestMove=nil
    local alpha,beta=-math.huge,math.huge
    local context={nodes=0,limit=MAX_NODES,sliceNodes=options.sliceNodes}

    for _,move in ipairs(ordered) do
        local child=engine:clone()
        if child:move({from=move.from,to=move.to,promotion=move.promotion}) then
            local score=search(child,depth-1,alpha,beta,perspective,context,1)
            -- A score equal to alpha may be only a fail-low bound from a
            -- pruned branch, not a proven equal position. Keep the earlier
            -- (better ordered) move instead of randomizing among false ties.
            if score>bestScore then
                bestScore=score
                bestMove=move
                if bestScore>alpha then alpha=bestScore end
            end
            if context.nodes>=context.limit then break end
        end
    end
    if not bestMove then
        local move=moves[math.random(#moves)]
        return {from=move.from,to=move.to,promotion=move.promotion}
    end
    return {from=bestMove.from,to=bestMove.to,promotion=bestMove.promotion}
end

-- Run the CPU-heavy search in short coroutine slices so the WoW 3.3.5a
-- client can render frames and process input while the computer is thinking.
function Bot.start(engine,level,onComplete,options)
    options=options or {}
    local finished=false
    local task={cancelled=false}

    function task:Cancel()
        self.cancelled=true
    end

    local co=coroutine.create(function()
        return Bot.choose(engine,level,{
            sliceNodes=options.sliceNodes or DEFAULT_SLICE_NODES
        })
    end)

    local function resumeSlice()
        if task.cancelled or finished then return end
        local ok,result=coroutine.resume(co)
        if not ok then
            finished=true
            task.error=result
            if onComplete then onComplete(nil,result) end
            return
        end
        if coroutine.status(co)=="dead" then
            finished=true
            task.result=result
            if onComplete then onComplete(result) end
            return
        end
        if options.onProgress then options.onProgress(result) end
        auction:ScheduleTimer(resumeSlice,options.interval or DEFAULT_SLICE_DELAY)
    end

    task.coroutine=co
    auction:ScheduleTimer(resumeSlice,0)
    return task
end


return Bot
