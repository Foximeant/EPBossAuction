-- EPBossAuction chess rules engine (Lua 5.1 compatible).
-- The engine is intentionally isolated from UI/network code.
local auction = EPBossAuction
local START_FEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
local FILES = "abcdefgh"
local PROMOTIONS = { "q", "r", "b", "n" }

local function inside(r,c) return r>=1 and r<=8 and c>=1 and c<=8 end
local function sideOf(p) if not p then return nil end return p:match("%u") and "w" or "b" end
local function kindOf(p) return p and p:lower() or nil end
local function square(r,c) return FILES:sub(c,c)..tostring(9-r) end
local function coords(s)
    if type(s)~="string" or #s~=2 then return nil end
    local c=FILES:find(s:sub(1,1),1,true)
    local rank=tonumber(s:sub(2,2))
    if not c or not rank or rank<1 or rank>8 then return nil end
    return 9-rank,c
end
local function copyBoard(board)
    local out={}
    for r=1,8 do out[r]={}; for c=1,8 do out[r][c]=board[r][c] end end
    return out
end
local function copyState(s)
    return {board=copyBoard(s.board),turn=s.turn,castling=s.castling,ep=s.ep,
        halfmove=s.halfmove,fullmove=s.fullmove}
end

local function parseFEN(fen)
    if type(fen)~="string" then return nil,"FEN must be text" end
    local f={}
    for word in fen:gmatch("%S+") do f[#f+1]=word end
    if #f<4 then return nil,"FEN is incomplete" end
    local ranks={}
    for word in (f[1].."/"):gmatch("(.-)/") do ranks[#ranks+1]=word end
    if #ranks~=8 then return nil,"FEN must contain eight ranks" end
    local board={}
    local kings={w=0,b=0}
    for r=1,8 do
        board[r]={}
        local c=1
        for ch in ranks[r]:gmatch(".") do
            local n=tonumber(ch)
            if n then
                if n<1 or n>8 or c+n>9 then return nil,"Invalid empty-square count" end
                for _=1,n do board[r][c]=nil; c=c+1 end
            elseif ch:match("^[prnbqkPRNBQK]$") then
                if c>8 then return nil,"Rank is too wide" end
                board[r][c]=ch
                if ch=="K" then kings.w=kings.w+1 elseif ch=="k" then kings.b=kings.b+1 end
                c=c+1
            else return nil,"Invalid FEN piece" end
        end
        if c~=9 then return nil,"Each rank must contain eight squares" end
    end
    if kings.w~=1 or kings.b~=1 then return nil,"FEN must contain both kings" end
    if f[2]~="w" and f[2]~="b" then return nil,"Invalid active color" end
    if f[3]~="-" and not f[3]:match("^[KQkq]+$") then return nil,"Invalid castling rights" end
    if f[4]~="-" and not coords(f[4]) then return nil,"Invalid en-passant square" end
    return {board=board,turn=f[2],castling=f[3],ep=f[4],
        halfmove=tonumber(f[5]) or 0,fullmove=tonumber(f[6]) or 1}
end

local function isAttacked(s,tr,tc,by)
    local b=s.board
    local pawn=by=="w" and "P" or "p"
    local pr=tr+(by=="w" and 1 or -1)
    for _,dc in ipairs({-1,1}) do
        local c=tc+dc
        if inside(pr,c) and b[pr][c]==pawn then return true end
    end
    local knight=by=="w" and "N" or "n"
    local jumps={{-2,-1},{-2,1},{-1,-2},{-1,2},{1,-2},{1,2},{2,-1},{2,1}}
    for _,d in ipairs(jumps) do
        local r,c=tr+d[1],tc+d[2]
        if inside(r,c) and b[r][c]==knight then return true end
    end
    local king=by=="w" and "K" or "k"
    for dr=-1,1 do
        for dc=-1,1 do
            if dr~=0 or dc~=0 then
                local r,c=tr+dr,tc+dc
                if inside(r,c) and b[r][c]==king then return true end
            end
        end
    end
    local rays={{-1,-1,"bq"},{-1,1,"bq"},{1,-1,"bq"},{1,1,"bq"},
        {-1,0,"rq"},{1,0,"rq"},{0,-1,"rq"},{0,1,"rq"}}
    for _,d in ipairs(rays) do
        local r,c=tr+d[1],tc+d[2]
        while inside(r,c) do
            local p=b[r][c]
            if p then
                if sideOf(p)==by and d[3]:find(kindOf(p),1,true) then return true end
                break
            end
            r,c=r+d[1],c+d[2]
        end
    end
    return false
end

local function inCheck(s,side)
    local king=side=="w" and "K" or "k"
    for r=1,8 do
        for c=1,8 do
            if s.board[r][c]==king then
                return isAttacked(s,r,c,side=="w" and "b" or "w")
            end
        end
    end
    return true
end

local function removeRights(rights,chars)
    for i=1,#chars do rights=rights:gsub(chars:sub(i,i),"") end
    return rights=="" and "-" or rights
end

local function applyRaw(s,m)
    local b=s.board
    local piece=b[m.fr][m.fc]
    local side,kind=sideOf(piece),kindOf(piece)
    local captured=b[m.tr][m.tc]
    if m.ep then
        local cr=m.tr+(side=="w" and 1 or -1)
        captured=b[cr][m.tc]
        b[cr][m.tc]=nil
    end
    b[m.fr][m.fc]=nil
    b[m.tr][m.tc]=m.promotion and
        (side=="w" and m.promotion:upper() or m.promotion:lower()) or piece
    if m.castle then
        if m.tc==7 then b[m.tr][6]=b[m.tr][8]; b[m.tr][8]=nil
        elseif m.tc==3 then b[m.tr][4]=b[m.tr][1]; b[m.tr][1]=nil end
    end
    if kind=="k" then s.castling=removeRights(s.castling,side=="w" and "KQ" or "kq") end
    if kind=="r" then
        if m.fr==8 and m.fc==1 then s.castling=removeRights(s.castling,"Q") end
        if m.fr==8 and m.fc==8 then s.castling=removeRights(s.castling,"K") end
        if m.fr==1 and m.fc==1 then s.castling=removeRights(s.castling,"q") end
        if m.fr==1 and m.fc==8 then s.castling=removeRights(s.castling,"k") end
    end
    if captured and kindOf(captured)=="r" then
        if m.tr==8 and m.tc==1 then s.castling=removeRights(s.castling,"Q") end
        if m.tr==8 and m.tc==8 then s.castling=removeRights(s.castling,"K") end
        if m.tr==1 and m.tc==1 then s.castling=removeRights(s.castling,"q") end
        if m.tr==1 and m.tc==8 then s.castling=removeRights(s.castling,"k") end
    end
    s.ep="-"
    if kind=="p" and math.abs(m.tr-m.fr)==2 then s.ep=square((m.fr+m.tr)/2,m.fc) end
    s.halfmove=(kind=="p" or captured) and 0 or s.halfmove+1
    if side=="b" then s.fullmove=s.fullmove+1 end
    s.turn=side=="w" and "b" or "w"
end

local function pseudoMoves(s,side)
    local b=s.board
    local out={}
    local enemy=side=="w" and "b" or "w"
    local function add(fr,fc,tr,tc,extra)
        if not inside(tr,tc) then return end
        local target=b[tr][tc]
        if target and (sideOf(target)==side or kindOf(target)=="k") then return end
        local m={fr=fr,fc=fc,tr=tr,tc=tc}
        if extra then for k,v in pairs(extra) do m[k]=v end end
        out[#out+1]=m
    end
    for r=1,8 do
        for c=1,8 do
            local p=b[r][c]
            if p and sideOf(p)==side then
                local k=kindOf(p)
                if k=="p" then
                    local step=side=="w" and -1 or 1
                    local startR=side=="w" and 7 or 2
                    local lastR=side=="w" and 1 or 8
                    local one=r+step
                    if inside(one,c) and not b[one][c] then
                        if one==lastR then
                            for _,pr in ipairs(PROMOTIONS) do add(r,c,one,c,{promotion=pr}) end
                        else
                            add(r,c,one,c)
                            local two=r+step*2
                            if r==startR and not b[two][c] then add(r,c,two,c) end
                        end
                    end
                    for _,dc in ipairs({-1,1}) do
                        local tr,tc=r+step,c+dc
                        if inside(tr,tc) then
                            local target=b[tr][tc]
                            local ep=s.ep==square(tr,tc)
                            if ep then
                                local capturedRow=tr+(side=="w" and 1 or -1)
                                ep=b[capturedRow][tc]==(enemy=="w" and "P" or "p")
                            end
                            if (target and sideOf(target)==enemy) or ep then
                                if tr==lastR then
                                    for _,pr in ipairs(PROMOTIONS) do add(r,c,tr,tc,{promotion=pr,ep=ep}) end
                                else add(r,c,tr,tc,{ep=ep}) end
                            end
                        end
                    end
                elseif k=="n" or k=="k" then
                    local dirs
                    if k=="n" then
                        dirs={{-2,-1},{-2,1},{-1,-2},{-1,2},{1,-2},{1,2},{2,-1},{2,1}}
                    else
                        dirs={{-1,-1},{-1,0},{-1,1},{0,-1},{0,1},{1,-1},{1,0},{1,1}}
                    end
                    for _,d in ipairs(dirs) do add(r,c,r+d[1],c+d[2]) end
                    if k=="k" then
                        local home=side=="w" and 8 or 1
                        local kr=side=="w" and "K" or "k"
                        local qr=side=="w" and "Q" or "q"
                        if r==home and c==5 and not isAttacked(s,r,c,enemy) then
                            if s.castling:find(kr,1,true) and not b[home][6] and not b[home][7]
                                and b[home][8]==(side=="w" and "R" or "r")
                                and not isAttacked(s,home,6,enemy) and not isAttacked(s,home,7,enemy) then
                                add(r,c,home,7,{castle=true})
                            end
                            if s.castling:find(qr,1,true) and not b[home][4] and not b[home][3] and not b[home][2]
                                and b[home][1]==(side=="w" and "R" or "r")
                                and not isAttacked(s,home,4,enemy) and not isAttacked(s,home,3,enemy) then
                                add(r,c,home,3,{castle=true})
                            end
                        end
                    end
                else
                    local dirs={}
                    if k=="b" or k=="q" then
                        dirs[#dirs+1]={-1,-1};dirs[#dirs+1]={-1,1}
                        dirs[#dirs+1]={1,-1};dirs[#dirs+1]={1,1}
                    end
                    if k=="r" or k=="q" then
                        dirs[#dirs+1]={-1,0};dirs[#dirs+1]={1,0}
                        dirs[#dirs+1]={0,-1};dirs[#dirs+1]={0,1}
                    end
                    for _,d in ipairs(dirs) do
                        local tr,tc=r+d[1],c+d[2]
                        while inside(tr,tc) do
                            local target=b[tr][tc]
                            if target and sideOf(target)==side then break end
                            add(r,c,tr,tc)
                            if target then break end
                            tr,tc=tr+d[1],tc+d[2]
                        end
                    end
                end
            end
        end
    end
    return out
end

local function legalMoves(s,side)
    local out={}
    for _,m in ipairs(pseudoMoves(s,side)) do
        local test=copyState(s)
        applyRaw(test,m)
        if not inCheck(test,side) then
            out[#out+1]={fr=m.fr,fc=m.fc,tr=m.tr,tc=m.tc,
                from=square(m.fr,m.fc),to=square(m.tr,m.tc),
                promotion=m.promotion,ep=m.ep,castle=m.castle}
        end
    end
    return out
end

local function toFEN(s)
    local rows={}
    for r=1,8 do
        local line={}
        local empty=0
        for c=1,8 do
            local p=s.board[r][c]
            if p then
                if empty>0 then line[#line+1]=tostring(empty); empty=0 end
                line[#line+1]=p
            else empty=empty+1 end
        end
        if empty>0 then line[#line+1]=tostring(empty) end
        rows[#rows+1]=table.concat(line)
    end
    return table.concat(rows,"/").." "..s.turn.." "..s.castling.." "..s.ep.." "..s.halfmove.." "..s.fullmove
end

-- Repetition identity excludes move counters and only keeps an en-passant
-- target when a legal en-passant capture is actually available.
local function positionKey(s)
    local fen=toFEN(s)
    local placement,turn,castling,ep=fen:match("^(%S+)%s+(%S+)%s+(%S+)%s+(%S+)")
    if ep~="-" then
        local hasLegalEnPassant=false
        for _,move in ipairs(legalMoves(s,s.turn)) do
            if move.ep then hasLegalEnPassant=true; break end
        end
        if not hasLegalEnPassant then ep="-" end
    end
    local rights=""
    for _,right in ipairs({"K","Q","k","q"}) do
        if castling:find(right,1,true) then rights=rights..right end
    end
    if rights=="" then rights="-" end
    return table.concat({placement,turn,rights,ep}," ")
end

-- These are unambiguously dead positions: bare kings, one minor piece
-- only, or bishops confined to one square colour with no other material.
local function isDeadPosition(s)
    local minorCount=0
    local bishopSquareColor=nil
    local allBishopsSameColor=true
    for r=1,8 do
        for c=1,8 do
            local piece=s.board[r][c]
            if piece and kindOf(piece)~="k" then
                local kind=kindOf(piece)
                if kind~="b" and kind~="n" then return false end
                minorCount=minorCount+1
                if kind=="b" then
                    local squareColor=(r+c)%2
                    if bishopSquareColor==nil then bishopSquareColor=squareColor
                    elseif bishopSquareColor~=squareColor then allBishopsSameColor=false end
                else
                    allBishopsSameColor=false
                end
            end
        end
    end
    if minorCount<=1 then return true end
    -- With bishops restricted to one square colour and no other material,
    -- checkmate cannot be produced by any legal sequence.
    return minorCount>1 and allBishopsSameColor and bishopSquareColor~=nil
end

local function newGame(startFen,repetitionHistory)
    local state=parseFEN(startFen or START_FEN)
    if not state then state=parseFEN(START_FEN) end
    local obj={}
    local repetitions={}
    local function recordPosition()
        local key=positionKey(state)
        repetitions[key]=(repetitions[key] or 0)+1
    end
    if type(repetitionHistory)=="table" then
        for key,count in pairs(repetitionHistory) do
            if type(key)=="string" and type(count)=="number" then repetitions[key]=count end
        end
    else
        recordPosition()
    end
    function obj:clone()
        return newGame(toFEN(state),repetitions)
    end
    function obj:load(value,preserveHistory,recordLoadedPosition)
        local parsed,err=parseFEN(value)
        if not parsed then return false,err end
        state=parsed
        if not preserveHistory then
            repetitions={}
            recordPosition()
        elseif recordLoadedPosition then
            recordPosition()
        end
        return true
    end
    function obj:fen() return toFEN(state) end
    function obj:turn() return state.turn end
    function obj:repetition_count()
        return repetitions[positionKey(state)] or 0
    end
    function obj:can_claim_threefold()
        return self:repetition_count()>=3
    end
    function obj:can_claim_fifty_moves()
        return state.halfmove>=100
    end
    function obj:dead_position()
        return isDeadPosition(state)
    end
    function obj:board()
        local out={}
        for r=1,8 do
            out[r]={}
            for c=1,8 do
                local p=state.board[r][c]
                if p then out[r][c]={type=p:lower(),color=p:match("%u") and "w" or "b"}
                else out[r][c]=false end
            end
        end
        return out
    end
    function obj:in_check(side)
        return inCheck(state,side or state.turn)
    end
    function obj:in_checkmate(side)
        side=side or state.turn
        return inCheck(state,side) and #legalMoves(state,side)==0
    end
    function obj:in_stalemate(side)
        side=side or state.turn
        return not inCheck(state,side) and #legalMoves(state,side)==0
    end
    function obj:is_square_attacked(name,by)
        local r,c=coords(name)
        if not r or (by~="w" and by~="b") then return false end
        return isAttacked(state,r,c,by)
    end
    function obj:king_square(side)
        side=side or state.turn
        local king=side=="w" and "K" or "k"
        for r=1,8 do
            for c=1,8 do
                if state.board[r][c]==king then return square(r,c) end
            end
        end
        return nil
    end
    function obj:status(side)
        side=side or state.turn
        local checked=inCheck(state,side)
        local count=#legalMoves(state,side)
        if count==0 then
            if checked then return "checkmate" end
            return "stalemate"
        end
        if checked then return "check" end
        return "active"
    end
    function obj:moves(options)
        local list=legalMoves(state,state.turn)
        if options and options.verbose then return list end
        local out={}
        for _,m in ipairs(list) do out[#out+1]=m.from..m.to..(m.promotion or "") end
        return out
    end
    function obj:move(input)
        if type(input)=="string" then
            local from,to,prom=input:match("^([a-h][1-8])([a-h][1-8])([qrbn]?)$")
            if not from then return nil end
            input={from=from,to=to,promotion=prom~="" and prom or nil}
        end
        if type(input)~="table" then return nil end
        local fr,fc=coords(input.from)
        local tr,tc=coords(input.to)
        if not fr or not tr then return nil end
        local wanted=input.promotion and tostring(input.promotion):lower() or nil
        local chosen
        for _,m in ipairs(legalMoves(state,state.turn)) do
            if m.fr==fr and m.fc==fc and m.tr==tr and m.tc==tc then
                if m.promotion then
                    if wanted==m.promotion or (not wanted and m.promotion=="q") then chosen=m; break end
                elseif not wanted then chosen=m; break end
            end
        end
        if not chosen then return nil end
        local color=state.turn
        applyRaw(state,chosen)
        recordPosition()
        return {from=chosen.from,to=chosen.to,promotion=chosen.promotion,color=color}
    end
    function obj:game_over()
        local list=legalMoves(state,state.turn)
        if #list==0 then
            if inCheck(state,state.turn) then return true,state.turn=="w" and "0-1" or "1-0","Мат"
            else return true,"1/2-1/2","Пат" end
        end
        if isDeadPosition(state) then return true,"1/2-1/2","Мёртвая позиция (недостаточно материала)"
        end
        if self:repetition_count()>=5 then
            return true,"1/2-1/2","Пятикратное повторение позиции"
        end
        if state.halfmove>=150 then
            return true,"1/2-1/2","Правило 75 ходов"
        end
        return false
    end
    function obj:draw_claim_reason()
        if self:can_claim_threefold() then return "Троекратное повторение позиции","threefold" end
        if self:can_claim_fifty_moves() then return "Правило 50 ходов","fifty" end
        return nil
    end
    function obj:reset()
        state=parseFEN(START_FEN)
        repetitions={}
        recordPosition()
    end
    return obj
end

local Chess={}
Chess.VERSION="epba-test-1"
setmetatable(Chess,{__call=function(_,fen) return newGame(fen) end})
function Chess.new(fen) return newGame(fen) end
function Chess.validate_fen(fen) return parseFEN(fen)~=nil end
auction.Chess=Chess
