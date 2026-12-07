-- EPBossAuction: mini-games panel (currently Chess) and board UI.
local auction=EPBossAuction

local BOARD_SIZE=34
local BOARD_GAP=2
-- 4x4 TGA atlas, aligned with the 12 generated Staunton piece textures.
local PIECE_ATLAS="Interface\\AddOns\\EPBossAuction_Chess\\media\\chess\\pieces.tga"
local PIECE_ATLAS_POS={
    w={k={0,0},q={1,0},r={2,0},b={0,1},n={1,1},p={2,1}},
    b={k={0,2},q={1,2},r={2,2},b={0,3},n={1,3},p={2,3}}
}
local PROMOTION_CHOICES={
    {type="q",label="Ферзь"},
    {type="r",label="Ладья"},
    {type="b",label="Слон"},
    {type="n",label="Конь"}
}

local function MakeChessButton(self,parent,label,width,handler)
    local button=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    button:SetSize(width,22)
    button:SetText(label)
    if self.SkinButton then self:SkinButton(button) end
    button:SetScript("OnClick",handler)
    return button
end

function auction:CreateChessGamePanel(frame)
    local panel=CreateFrame("Frame","EPBossAuctionChessGamePanel",frame)
    panel:SetAllPoints(frame)
    panel:Hide()
    self.chessPanel=panel

    local gameHeader=panel:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    gameHeader:SetPoint("TOPLEFT",panel,"TOPLEFT",12,-10)
    gameHeader:SetText("Шахматы")

    local status=panel:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    status:SetPoint("TOPLEFT",gameHeader,"BOTTOMLEFT",0,-5)
    status:SetWidth(440)
    status:SetJustifyH("LEFT")
    status:SetText("Найдите соперника или примите вызов из личного сообщения.")
    self.chessStatusText=status

    local board=CreateFrame("Frame","EPBossAuctionChessBoard",panel)
    board:SetSize(8*BOARD_SIZE+7*BOARD_GAP,8*BOARD_SIZE+7*BOARD_GAP)
    board:SetPoint("TOPLEFT",panel,"TOPLEFT",12,-65)
    self.chessBoardFrame=board
    self.chessBoardButtons={}

    for displayR=1,8 do
        for displayC=1,8 do
            local button=CreateFrame("Button",nil,board)
            button:SetSize(BOARD_SIZE,BOARD_SIZE)
            button:SetPoint("TOPLEFT",board,"TOPLEFT",
                (displayC-1)*(BOARD_SIZE+BOARD_GAP),
                -(displayR-1)*(BOARD_SIZE+BOARD_GAP))
            button:SetBackdrop({
                bgFile="Interface\\Buttons\\WHITE8x8",
                edgeFile="Interface\\Buttons\\WHITE8x8",
                edgeSize=1,
                insets={left=1,right=1,top=1,bottom=1}
            })
            button.displayR=displayR
            button.displayC=displayC
            -- The last-move tint sits above the square color but below piece art.
            button.lastMoveHighlight=button:CreateTexture(nil,"BORDER")
            button.lastMoveHighlight:SetAllPoints(button)
            button.lastMoveHighlight:SetTexture("Interface\\Buttons\\WHITE8x8")
            button.lastMoveHighlight:SetBlendMode("BLEND")
            button.lastMoveHighlight:Hide()
            button.pieceTexture=button:CreateTexture(nil,"ARTWORK")
            button.pieceTexture:SetPoint("CENTER",button,"CENTER",0,0)
            button.pieceTexture:SetSize(BOARD_SIZE-3,BOARD_SIZE-3)
            button.pieceTexture:SetTexture(PIECE_ATLAS)
            button.pieceTexture:Hide()
            button.label=button:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
            button.label:SetPoint("CENTER",button,"CENTER",0,0)
            button.label:SetFont("Fonts\\FRIZQT__.TTF",16,"OUTLINE")
            button:SetScript("OnClick",function(b)
                if b.square then auction:ChessBoardClick(b.square) end
            end)
            self.chessBoardButtons[#self.chessBoardButtons+1]=button
        end
    end

    local side=CreateFrame("Frame","EPBossAuctionChessSidePanel",panel)
    side:SetPoint("TOPLEFT",board,"TOPRIGHT",18,0)
    side:SetPoint("BOTTOMRIGHT",panel,"BOTTOMRIGHT",-10,10)
    side:SetWidth(235)
    self.chessSidePanel=side

    local playersTitle=side:CreateFontString(nil,"OVERLAY","GameFontNormal")
    playersTitle:SetPoint("TOPLEFT",side,"TOPLEFT",0,0)
    playersTitle:SetText("Игроки с EPBossAuction")

    local refresh=MakeChessButton(self,side,"Обновить список",145,function()
        auction:ChessRefreshPeers()
    end)
    refresh:SetPoint("TOPLEFT",playersTitle,"BOTTOMLEFT",0,-7)
    self.chessRefreshButton=refresh

    local botButton=MakeChessButton(self,side,"Играть с ботом",145,function()
        auction:ChessOpenBotSetup()
    end)
    botButton:SetPoint("TOPLEFT",refresh,"BOTTOMLEFT",0,-5)
    self.chessBotButton=botButton

    local hint=side:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    hint:SetPoint("TOPLEFT",botButton,"BOTTOMLEFT",0,-6)
    hint:SetWidth(225)
    hint:SetJustifyH("LEFT")
    hint:SetText("Поиск среди игроков вашей гильдии и текущей группы.")
    self.chessPeerHint=hint

    -- Scrollable peer list. The list grows with the number of online players;
    -- the game status and action buttons remain fixed below the viewport.
    local peerScroll=CreateFrame("ScrollFrame","EPBossAuctionChessPeersScroll",side,"UIPanelScrollFrameTemplate")
    peerScroll:SetPoint("TOPLEFT",hint,"BOTTOMLEFT",0,-7)
    peerScroll:SetPoint("TOPRIGHT",hint,"BOTTOMRIGHT",-16,-7)
    peerScroll:SetHeight(142)
    self.chessPeerScroll=peerScroll

    local peerContent=CreateFrame("Frame",nil,peerScroll)
    peerContent:SetSize(205,1)
    peerScroll:SetScrollChild(peerContent)
    self.chessPeerContent=peerContent
    self.chessPeerRows={}

    local peerScrollBar=_G["EPBossAuctionChessPeersScrollScrollBar"]
    if peerScrollBar then
        peerScrollBar:ClearAllPoints()
        peerScrollBar:SetPoint("TOPRIGHT",peerScroll,"TOPRIGHT",22,-17)
        peerScrollBar:SetPoint("BOTTOMRIGHT",peerScroll,"BOTTOMRIGHT",22,17)
        self:SkinScrollBar(peerScrollBar)
    end

    local gameTitle=side:CreateFontString(nil,"OVERLAY","GameFontNormal")
    gameTitle:SetPoint("TOPLEFT",peerScroll,"BOTTOMLEFT",0,-12)
    gameTitle:SetText("Текущая партия")
    self.chessGameTitle=gameTitle

    local gameInfo=side:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    gameInfo:SetPoint("TOPLEFT",gameTitle,"BOTTOMLEFT",0,-6)
    gameInfo:SetWidth(225)
    gameInfo:SetJustifyH("LEFT")
    gameInfo:SetText("Партия пока не начата.")
    self.chessGameInfo=gameInfo

    local sync=MakeChessButton(self,side,"Синхр.",72,function()
        auction:ChessRequestSync()
    end)
    self.chessSyncButton=sync

    local drawOffer=MakeChessButton(self,side,"Предложить ничью",136,function()
        auction:ChessSendDrawOffer()
    end)
    self.chessDrawOfferButton=drawOffer

    local drawClaim=MakeChessButton(self,side,"Тех. ничья",110,function()
        auction:ChessClaimDraw()
    end)
    self.chessDrawClaimButton=drawClaim

    local resign=MakeChessButton(self,side,"Сдаться",78,function()
        if auction.chess and auction.chess.botGame then
            auction:ChessBotResign()
        else
            auction:ChessResign()
        end
    end)
    self.chessResignButton=resign

    local footer=panel:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    footer:SetPoint("BOTTOMLEFT",panel,"BOTTOMLEFT",12,6)
    footer:SetWidth(8*BOARD_SIZE+7*BOARD_GAP)
    footer:SetJustifyH("LEFT")
    footer:SetText("PvP: ходы на паузе во время боя.")
    self.chessFooter=footer

    panel:SetScript("OnShow",function()
        auction:RefreshChessPanel()
    end)

    self.chessPreview=self.Chess and self.Chess() or nil
    self:CreateChessInvitePopup()
    self:CreateChessPromotionPopup()
    self:CreateChessDrawPopup()
    self:CreateChessBotSetupPopup()
    self:RefreshChessPanel()
    return panel
end

function auction:CreateChessPeerRow(index)
    local row=CreateFrame("Frame",nil,self.chessPeerContent)
    row:SetSize(205,23)
    row:SetPoint("TOPLEFT",self.chessPeerContent,"TOPLEFT",0,-(index-1)*26)

    local name=row:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    name:SetPoint("LEFT",row,"LEFT",2,0)
    name:SetWidth(112)
    name:SetJustifyH("LEFT")
    row.nameText=name

    local invite=MakeChessButton(self,row,"Вызвать",78,function()
        if row.playerName then auction:ChessChallenge(row.playerName) end
    end)
    invite:SetPoint("RIGHT",row,"RIGHT",0,0)
    row.inviteButton=invite
    row:Hide()
    return row
end

function auction:ChessBoardClick(square)
    local game=self.chess and (self.chess.game or self.chess.botGame)
    if not game or not self:ChessCanMove() or self.chessPromotionPending then return end
    local selected=self.chessSelected
    local board=game.engine:board()
    local rank=tonumber(square:sub(2,2))
    local file=square:sub(1,1):byte()-96
    local row=9-rank
    local piece=board[row] and board[row][file]

    if selected then
        if square==selected then
            self.chessSelected=nil
            self:RefreshChessPanel()
            return
        end
        local chosen
        local promotionMove=false
        for _,move in ipairs(game.engine:moves({verbose=true})) do
            if move.from==selected and move.to==square then
                if move.promotion then promotionMove=true
                else chosen=move; break end
            end
        end
        if promotionMove then
            self:ChessShowPromotionChoice(selected,square)
            return
        end
        if chosen then
            self:ChessApplyLocalMove(selected,square,nil)
            self.chessSelected=nil
            self:RefreshChessPanel()
            return
        end
    end

    if piece and piece.color==game.color then self.chessSelected=square
    else self.chessSelected=nil end
    self:RefreshChessPanel()
end

function auction:CreateChessPromotionPopup()
    if self.chessPromotionPopup then return self.chessPromotionPopup end

    local popup=CreateFrame("Frame","EPBossAuctionChessPromotionPopup",UIParent)
    popup:SetSize(390,132)
    popup:SetPoint("CENTER",UIParent,"CENTER",0,0)
    popup:SetFrameStrata("DIALOG")
    popup:EnableMouse(true)
    if self.SetupWindow then self:SetupWindow(popup) end
    if self.SkinPanel then self:SkinPanel(popup) end
    popup:Hide()

    local title=popup:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    title:SetPoint("TOP",popup,"TOP",0,-15)
    title:SetText("Выберите фигуру для превращения")

    local buttons={}
    for i,choice in ipairs(PROMOTION_CHOICES) do
        local promotionType=choice.type
        local button=MakeChessButton(self,popup,choice.label,82,function()
            local pending=popup.pending
            if not pending then return end
            popup.pending=nil
            auction:ChessClosePromotionPopup()

            local game=auction.chess and (auction.chess.game or auction.chess.botGame)
            if not game or game.id~=pending.gameId or game.ply~=pending.ply then
                auction.chessSelected=nil
                auction:RefreshChessPanel()
                return
            end

            local applied,err=auction:ChessApplyLocalMove(pending.from,pending.to,promotionType)
            auction.chessSelected=nil
            if not applied and DEFAULT_CHAT_FRAME then
                DEFAULT_CHAT_FRAME:AddMessage("|cffff5555[EPBA Chess]|r "..tostring(err or "Не удалось выполнить превращение."))
            end
            auction:RefreshChessPanel()
        end)
        button:SetPoint("TOPLEFT",popup,"TOPLEFT",16+(i-1)*88,-48)
        buttons[i]=button
    end
    popup.choiceButtons=buttons

    local cancel=MakeChessButton(self,popup,"Отмена",78,function()
        auction:ChessCancelPromotion()
    end)
    cancel:SetPoint("BOTTOM",popup,"BOTTOM",0,10)
    popup.cancelButton=cancel

    self.chessPromotionPopup=popup
    return popup
end

function auction:ChessShowPromotionChoice(from,to)
    local game=self.chess and (self.chess.game or self.chess.botGame)
    if not game or not self:ChessCanMove() then return false end

    local popup=self.chessPromotionPopup or self:CreateChessPromotionPopup()
    if not popup then return false end
    local pending={from=from,to=to,gameId=game.id,ply=game.ply}
    self.chessPromotionPending=pending
    popup.pending=pending
    popup:Show()
    popup:Raise()
    self:RefreshChessPanel()
    return true
end

function auction:ChessClosePromotionPopup()
    self.chessPromotionPending=nil
    local popup=self.chessPromotionPopup
    if popup then
        popup.pending=nil
        if popup:IsShown() then popup:Hide() end
    end
end

function auction:ChessCancelPromotion()
    self:ChessClosePromotionPopup()
    self.chessSelected=nil
    self:RefreshChessPanel()
end

function auction:CreateChessBotSetupPopup()
    if self.chessBotSetupPopup then return self.chessBotSetupPopup end

    local popup=CreateFrame("Frame","EPBossAuctionChessBotSetupPopup",UIParent)
    popup:SetSize(390,214)
    popup:SetPoint("CENTER",UIParent,"CENTER",0,35)
    popup:SetFrameStrata("DIALOG")
    popup:EnableMouse(true)
    if self.SetupWindow then self:SetupWindow(popup) end
    if self.SkinPanel then self:SkinPanel(popup) end
    popup:Hide()

    local title=popup:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    title:SetPoint("TOP",popup,"TOP",0,-15)
    title:SetText("Новая партия с компьютером")

    local colorLabel=popup:CreateFontString(nil,"OVERLAY","GameFontNormal")
    colorLabel:SetPoint("TOPLEFT",popup,"TOPLEFT",20,-48)
    colorLabel:SetText("Ваш цвет:")

    local white=MakeChessButton(self,popup,"Белыми",104,function()
        auction.chessBotSetupColor="w"
        auction:RefreshChessBotSetupPopup()
    end)
    white:SetPoint("LEFT",colorLabel,"RIGHT",12,0)
    popup.whiteButton=white

    local black=MakeChessButton(self,popup,"Чёрными",104,function()
        auction.chessBotSetupColor="b"
        auction:RefreshChessBotSetupPopup()
    end)
    black:SetPoint("LEFT",white,"RIGHT",8,0)
    popup.blackButton=black

    local levelLabel=popup:CreateFontString(nil,"OVERLAY","GameFontNormal")
    levelLabel:SetPoint("TOPLEFT",popup,"TOPLEFT",20,-91)
    levelLabel:SetText("Сложность:")

    local easy=MakeChessButton(self,popup,"Лёгкая",98,function()
        auction.chessBotSetupLevel="easy"
        auction:RefreshChessBotSetupPopup()
    end)
    easy:SetPoint("TOPLEFT",popup,"TOPLEFT",20,-116)
    popup.easyButton=easy

    local medium=MakeChessButton(self,popup,"Средняя",98,function()
        auction.chessBotSetupLevel="medium"
        auction:RefreshChessBotSetupPopup()
    end)
    medium:SetPoint("LEFT",easy,"RIGHT",8,0)
    popup.mediumButton=medium

    local hard=MakeChessButton(self,popup,"Сложная",98,function()
        auction.chessBotSetupLevel="hard"
        auction:RefreshChessBotSetupPopup()
    end)
    hard:SetPoint("LEFT",medium,"RIGHT",8,0)
    popup.hardButton=hard

    local start=MakeChessButton(self,popup,"Начать",112,function()
        local ok=auction:ChessStartBotGame(auction.chessBotSetupColor,auction.chessBotSetupLevel)
        if ok then popup:Hide() end
    end)
    start:SetPoint("BOTTOMLEFT",popup,"BOTTOMLEFT",65,15)
    popup.startButton=start

    local cancel=MakeChessButton(self,popup,"Отмена",112,function()
        popup:Hide()
    end)
    cancel:SetPoint("LEFT",start,"RIGHT",12,0)
    popup.cancelButton=cancel

    self.chessBotSetupPopup=popup
    return popup
end

function auction:RefreshChessBotSetupPopup()
    local popup=self.chessBotSetupPopup
    if not popup then return end
    local color=self.chessBotSetupColor or "w"
    local level=self.chessBotSetupLevel or "medium"
    popup.whiteButton:SetText(color=="w" and "[X] Белыми" or "Белыми")
    popup.blackButton:SetText(color=="b" and "[X] Чёрными" or "Чёрными")
    popup.easyButton:SetText(level=="easy" and "[X] Лёгкая" or "Лёгкая")
    popup.mediumButton:SetText(level=="medium" and "[X] Средняя" or "Средняя")
    popup.hardButton:SetText(level=="hard" and "[X] Сложная" or "Сложная")
end

function auction:ChessOpenBotSetup()
    local game=self.chess and self.chess.botGame
    self.chessBotSetupColor=game and game.color or "w"
    self.chessBotSetupLevel=game and game.level or "medium"
    local popup=self.chessBotSetupPopup or self:CreateChessBotSetupPopup()
    self:RefreshChessBotSetupPopup()
    popup:Show()
    popup:Raise()
end

function auction:CreateChessDrawPopup()
    if self.chessDrawPopup then return self.chessDrawPopup end

    local popup=CreateFrame("Frame","EPBossAuctionChessDrawPopup",UIParent)
    popup:SetSize(370,142)
    popup:SetPoint("CENTER",UIParent,"CENTER",0,40)
    popup:SetFrameStrata("DIALOG")
    popup:EnableMouse(true)
    if self.SetupWindow then self:SetupWindow(popup) end
    if self.SkinPanel then self:SkinPanel(popup) end
    popup:Hide()

    local title=popup:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    title:SetPoint("TOP",popup,"TOP",0,-16)
    title:SetText("Предложение ничьей")

    local message=popup:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    message:SetPoint("TOPLEFT",popup,"TOPLEFT",18,-48)
    message:SetWidth(334)
    message:SetJustifyH("CENTER")
    message:SetText("Соперник предлагает завершить партию вничью.")
    popup.message=message

    local accept=MakeChessButton(self,popup,"Принять",112,function()
        popup.choiceMade=true
        auction:ChessAcceptDrawOffer()
    end)
    accept:SetPoint("BOTTOM",popup,"BOTTOM",-62,16)

    local decline=MakeChessButton(self,popup,"Отклонить",112,function()
        popup.choiceMade=true
        auction:ChessRejectDrawOffer()
    end)
    decline:SetPoint("LEFT",accept,"RIGHT",12,0)

    popup:SetScript("OnHide",function(frame)
        local shouldReject=frame.offerId and not frame.choiceMade
        frame.offerId=nil
        frame.offerPly=nil
        frame.choiceMade=false
        if shouldReject then auction:ChessRejectDrawOffer() end
    end)

    self.chessDrawPopup=popup
    return popup
end

function auction:ChessShowDrawOfferPopup(opponent,ply)
    local popup=self.chessDrawPopup or self:CreateChessDrawPopup()
    if not popup then return false end
    popup.offerId=self.chess and self.chess.game and self.chess.game.id
    popup.offerPly=ply
    popup.choiceMade=false
    popup.message:SetText("|cffffd45c"..tostring(opponent or "Соперник").."|r предлагает завершить партию вничью.")
    popup:Show()
    popup:Raise()
    return true
end

function auction:ChessCloseDrawPopup()
    local popup=self.chessDrawPopup
    if popup then
        popup.choiceMade=true
        popup.offerId=nil
        popup.offerPly=nil
        if popup:IsShown() then popup:Hide() end
    end
end


function auction:RefreshChessPanel()
    local panel=self.chessPanel
    if not panel then return end

    local state=self.chess or {}
    local game=state.game or state.botGame
    local isBotGame=game and game.mode=="bot" or false
    local engine=game and game.engine or self.chessPreview
    if not engine and self.Chess then
        self.chessPreview=self.Chess()
        engine=self.chessPreview
    end
    if not engine then return end

    local board=engine:board()
    local selected=self.chessSelected
    local lastMove=game and game.lastMove or nil
    local claimReason=game and not game.ended and engine:draw_claim_reason() or nil
    local currentStatus=engine:status()
    local checkSquare=(currentStatus=="check" or currentStatus=="checkmate") and engine:king_square(engine:turn()) or nil
    local legalTargets={}
    if game and selected and self:ChessCanMove() and not self.chessPromotionPending then
        for _,move in ipairs(engine:moves({verbose=true})) do
            if move.from==selected then legalTargets[move.to]=true end
        end
    end

    for _,button in ipairs(self.chessBoardButtons or {}) do
        local dr,dc=button.displayR,button.displayC
        local r,c=dr,dc
        if game and game.color=="b" then r,c=9-dr,9-dc end
        local squareName=string.char(96+c)..tostring(9-r)
        button.square=squareName

        local light=(dr+dc)%2==0
        if light then button:SetBackdropColor(0.76,0.70,0.56,1)
        else button:SetBackdropColor(0.27,0.23,0.20,1) end

        if lastMove and squareName==lastMove.from then
            button.lastMoveHighlight:SetVertexColor(1.00,0.72,0.12,0.42)
            button.lastMoveHighlight:Show()
        elseif lastMove and squareName==lastMove.to then
            button.lastMoveHighlight:SetVertexColor(1.00,0.82,0.18,0.64)
            button.lastMoveHighlight:Show()
        else
            button.lastMoveHighlight:Hide()
        end

        if squareName==checkSquare then
            button:SetBackdropBorderColor(1.00,0.18,0.16,1)
        elseif selected==squareName then
            button:SetBackdropBorderColor(1,0.78,0.12,1)
        elseif legalTargets[squareName] then
            button:SetBackdropBorderColor(0.20,0.82,0.30,1)
        else
            button:SetBackdropBorderColor(0.06,0.06,0.06,1)
        end

        local piece=board[r] and board[r][c]
        if piece then
            local pos=PIECE_ATLAS_POS[piece.color] and PIECE_ATLAS_POS[piece.color][piece.type]
            if pos then
                local col,row=pos[1],pos[2]
                button.pieceTexture:SetTexture(PIECE_ATLAS)
                button.pieceTexture:SetTexCoord(col/4,(col+1)/4,row/4,(row+1)/4)
                button.pieceTexture:Show()
            else
                button.pieceTexture:Hide()
            end
            button.label:SetText("")
        else
            button.pieceTexture:Hide()
            if legalTargets[squareName] then
                button.label:SetText("o")
                button.label:SetTextColor(0.20,0.90,0.30)
            else
                button.label:SetText("")
            end
        end
        local enabled=game and self:ChessCanMove() and not self.chessPromotionPending
        button:EnableMouse(enabled and true or false)
        button:SetAlpha(enabled and 1 or 0.72)
    end

    if game then
        local myColor=game.color=="w" and "Белые" or "Чёрные"
        local turnColor=engine:turn()=="w" and "Белые" or "Чёрные"
        local pause=self:ChessPausedReason()
        if game.ended then
            if game.endReason=="Мат" then
                local winner=game.result=="1-0" and "белые" or (game.result=="0-1" and "чёрные" or "не определён")
                self.chessStatusText:SetText("|cffff4545МАТ!|r Победили "..winner..".")
            else
                self.chessStatusText:SetText("|cffffd45cПартия завершена:|r "..tostring(game.endReason or game.result or "конец игры"))
            end
        elseif pause then
            local suffix=currentStatus=="check" and " На доске шах." or ""
            self.chessStatusText:SetText("|cffffaa33Пауза:|r "..pause..suffix)
        elseif game.drawClaimPending then
            self.chessStatusText:SetText("Проверяем техническую ничью с соперником.")
        elseif currentStatus=="check" then
            self.chessStatusText:SetText("|cffff4545ШАХ!|r "..turnColor.." под шахом. Нужно защитить короля.")
        elseif engine:turn()==game.color then
            self.chessStatusText:SetText("Ваш ход. Вы играете за "..myColor..".")
        elseif isBotGame then
            if game.botThinking then
                self.chessStatusText:SetText("Компьютер анализирует позицию..."
                    .." ("..tostring(game.botNodes or 0).." позиций)")
            else
                self.chessStatusText:SetText("Компьютер готовит ход. Вы играете за "..myColor..".")
            end
        else
            self.chessStatusText:SetText("Ход соперника. Вы играете за "..myColor..".")
        end
        local boardState="Игра продолжается"
        if game.ended and game.endReason=="Мат" then boardState="Мат"
        elseif game.ended and game.endReason=="Пат" then boardState="Пат"
        elseif currentStatus=="check" then boardState="ШАХ" end
        local drawInfo=""
        if game.drawClaimPending then
            drawInfo="\nПроверяем право на техническую ничью..."
        elseif game.drawOffer and game.drawOffer.from=="local" then
            drawInfo="\nПредложение ничьей отправлено."
        elseif game.drawOffer and game.drawOffer.from=="opponent" then
            drawInfo="\nСоперник предлагает ничью."
        elseif claimReason and self:ChessCanMove() then
            drawInfo="\nМожно заявить ничью: "..claimReason.."."
        end
        if isBotGame then
            self.chessGameInfo:SetText("Компьютер: "..auction.ChessBot.levelLabel(game.level)..
                "\nВы: "..myColor.." | Ход: "..turnColor..
                "\nИгра: "..boardState.." ("..tostring(game.ply)..")")
            self.chessSyncButton:Hide()
            self.chessDrawOfferButton:Hide()
            self.chessDrawClaimButton:Hide()
            self.chessResignButton:ClearAllPoints()
            self.chessResignButton:SetPoint("TOPLEFT",self.chessGameInfo,"BOTTOMLEFT",0,-7)
            self.chessResignButton:Show()
            if game.ended then
                self.chessResignButton:SetText("Закрыть")
                self.chessResignButton:Enable()
            else
                self.chessResignButton:SetText("Сдаться")
                self.chessResignButton:Enable()
            end
        else
            self.chessGameInfo:SetText("Соперник: "..tostring(game.opponent)..
                "\nВы: "..myColor.." | Ход: "..turnColor..
                "\nИгра: "..boardState.." ("..tostring(game.ply)..")"..drawInfo)

            self.chessSyncButton:ClearAllPoints()
            self.chessSyncButton:SetPoint("TOPLEFT",self.chessGameInfo,"BOTTOMLEFT",0,-7)
            self.chessDrawOfferButton:ClearAllPoints()
            self.chessDrawOfferButton:SetPoint("LEFT",self.chessSyncButton,"RIGHT",6,0)
            self.chessDrawClaimButton:ClearAllPoints()
            self.chessDrawClaimButton:SetPoint("TOPLEFT",self.chessSyncButton,"BOTTOMLEFT",0,-6)
            self.chessResignButton:ClearAllPoints()
            self.chessResignButton:SetPoint("LEFT",self.chessDrawClaimButton,"RIGHT",6,0)

            if game.ended then
                self.chessSyncButton:Hide()
                self.chessDrawOfferButton:Hide()
                self.chessDrawClaimButton:Hide()
                self.chessResignButton:Show()
                self.chessResignButton:SetText("Закрыть")
                self.chessResignButton:Enable()
            else
                self.chessSyncButton:Show()
                self.chessSyncButton:Enable()
                self.chessDrawOfferButton:Show()
                self.chessDrawClaimButton:Show()
                self.chessResignButton:Show()
                self.chessResignButton:SetText("Сдаться")
                self.chessResignButton:Enable(not game.drawClaimPending)

                if game.drawClaimPending then
                    self.chessDrawOfferButton:SetText("Предложить ничью")
                    self.chessDrawOfferButton:Disable()
                    self.chessDrawClaimButton:SetText("Проверяем...")
                    self.chessDrawClaimButton:Disable()
                else
                    if game.drawOffer then
                        self.chessDrawOfferButton:SetText(game.drawOffer.from=="local" and "Ожидаем ответ" or "Входящая ничья")
                        self.chessDrawOfferButton:Disable()
                    else
                        self.chessDrawOfferButton:SetText("Предложить ничью")
                        local canOffer=game.ply>=2 and engine:turn()~=game.color
                            and game.lastMove and game.lastMove.color==game.color
                            and not self:ChessIsPaused()
                        if canOffer then self.chessDrawOfferButton:Enable() else self.chessDrawOfferButton:Disable() end
                    end
                    self.chessDrawClaimButton:SetText(claimReason and "Заявить ничью" or "Тех. ничья")
                    if claimReason and self:ChessCanMove() then self.chessDrawClaimButton:Enable()
                    else self.chessDrawClaimButton:Disable() end
                end
            end
        end
    else
        self.chessStatusText:SetText("Найдите соперника или примите вызов из личного сообщения.")
        self.chessGameInfo:SetText("Партия пока не начата.")
        self.chessSyncButton:Disable()
        self.chessResignButton:SetText("Сдаться")
        self.chessResignButton:Disable()
        self.chessDrawOfferButton:SetText("Предложить ничью")
        self.chessDrawOfferButton:Disable()
        self.chessDrawClaimButton:SetText("Тех. ничья")
        self.chessDrawClaimButton:Disable()
        self.chessSyncButton:Hide()
        self.chessDrawOfferButton:Hide()
        self.chessDrawClaimButton:Hide()
        self.chessResignButton:Hide()
    end

    local peers={}
    for name,peer in pairs(state.peers or {}) do
        if GetTime()-(peer.seen or 0)<=90 then peers[#peers+1]={name=name,peer=peer} end
    end
    table.sort(peers,function(a,b) return a.name<b.name end)
    for i=1,math.max(#peers,#(self.chessPeerRows or {})) do
        local item=peers[i]
        local row=self.chessPeerRows[i]
        if item then
            if not row then
                row=self:CreateChessPeerRow(i)
                self.chessPeerRows[i]=row
            end
            row.playerName=item.name
            row.nameText:SetText(item.name)
            row.inviteButton:Enable(not game)
            row:Show()
        elseif row then
            row.playerName=nil
            row:Hide()
        end
    end
    if self.chessPeerContent then
        self.chessPeerContent:SetHeight(math.max(1,#peers*26))
    end
    if self.chessPeerHint and not state.scanId then
        self.chessPeerHint:SetText("Совместимых игроков онлайн: "..#peers..".")
    end
    if self.chessBotButton then
        self.chessBotButton:SetText(isBotGame and "Новая партия с ботом" or "Играть с ботом")
        if state.game then self.chessBotButton:Disable() else self.chessBotButton:Enable() end
    end
end


-- Center-screen audiovisual notice shown when the opponent completes a move.
function auction:CreateChessMoveNotification()
    if self.chessMoveNotification then return self.chessMoveNotification end

    local frame=CreateFrame("Frame","EPBossAuctionChessMoveNotification",UIParent)
    frame:SetSize(460,112)
    frame:SetPoint("CENTER",UIParent,"CENTER",0,35)
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(false)
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",
            tile=true,tileSize=32,edgeSize=24,
            insets={left=6,right=6,top=6,bottom=6}
        })
        frame:SetBackdropColor(0.035,0.045,0.065,0.96)
    end
    frame:Hide()

    local title=frame:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    title:SetPoint("TOP",frame,"TOP",0,-25)
    title:SetWidth(420)
    title:SetJustifyH("CENTER")
    title:SetFont("Fonts\\FRIZQT__.TTF",22,"OUTLINE")
    title:SetTextColor(1,0.82,0.30)
    title:SetText("Соперник сделал ход")
    frame.title=title

    local message=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightLarge")
    message:SetPoint("TOP",title,"BOTTOM",0,-9)
    message:SetWidth(420)
    message:SetJustifyH("CENTER")
    message:SetText("Теперь ваш ход!")
    frame.message=message

    frame.elapsed=0
    frame:SetScript("OnUpdate",function(self,elapsed)
        if not self:IsShown() then return end
        self.elapsed=(self.elapsed or 0)+elapsed
        if self.elapsed>=3.8 then
            self:Hide()
            self:SetAlpha(1)
        elseif self.elapsed>=3.0 then
            self:SetAlpha(1-(self.elapsed-3.0)/0.8)
        else
            self:SetAlpha(1)
        end
    end)

    self.chessMoveNotification=frame
    return frame
end

function auction:ChessShowOpponentMoveNotification(game)
    if not game then return end
    local frame=self.chessMoveNotification or self:CreateChessMoveNotification()
    if not frame then return end

    frame.title:SetText(tostring(game.opponent or "Соперник").." сделал ход")
    local status=game.engine:status()
    if game.ended then
        if game.endReason=="Мат" then
            frame.message:SetText("Мат! Партия завершена.")
        else
            frame.message:SetText("Партия завершена: "..tostring(game.endReason or game.result or "конец игры"))
        end
    elseif status=="check" then
        frame.message:SetText("|cffff4545Шах!|r Ваш ход.")
    else
        frame.message:SetText("Теперь ваш ход!")
    end

    frame.elapsed=0
    frame:SetAlpha(1)
    frame:Show()
    frame:Raise()

    local general=self.db and self.db.general
    if general and general.soundEnabled==false then return end
    local soundFile=(general and general.soundFile) or "Interface\\AddOns\\EPBossAuction\\sounds\\bid.ogg"
    if type(PlaySoundFile)=="function" then
        PlaySoundFile(soundFile)
    end
end


-- Branded invitation modal, shown when CHESS_INVITE is received through the addon protocol.
function auction:CreateChessInvitePopup()
    if self.chessInvitePopup then return self.chessInvitePopup end

    local popup=CreateFrame("Frame","EPBossAuctionChessInvitePopup",UIParent)
    popup:SetSize(340,154)
    popup:SetPoint("CENTER",UIParent,"CENTER",0,75)
    if self.SetupWindow then self:SetupWindow(popup) end
    if self.SkinPanel then self:SkinPanel(popup) end
    popup:SetMovable(true)
    popup:EnableMouse(true)
    popup:RegisterForDrag("LeftButton")
    popup:SetScript("OnDragStart",popup.StartMoving)
    popup:SetScript("OnDragStop",popup.StopMovingOrSizing)
    popup:Hide()

    local title=popup:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    title:SetPoint("TOP",popup,"TOP",0,-14)
    title:SetTextColor(self.theme.colors.accent[1],self.theme.colors.accent[2],self.theme.colors.accent[3])
    title:SetText("Шахматный вызов")

    local message=popup:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    message:SetPoint("TOPLEFT",popup,"TOPLEFT",18,-48)
    message:SetWidth(304)
    message:SetJustifyH("CENTER")
    message:SetText("Игрок приглашает вас сыграть в шахматы.")
    popup.message=message

    local accept=MakeChessButton(self,popup,"Принять",112,function()
        local id,owner=popup.inviteId,popup.inviteOwner
        if not id then return end
        popup.choiceMade=true
        auction:ChessAcceptInvite(id,owner)
        popup:Hide()
    end)
    accept:SetPoint("BOTTOM",popup,"BOTTOM",-62,18)

    local decline=MakeChessButton(self,popup,"Отклонить",112,function()
        local id,owner=popup.inviteId,popup.inviteOwner
        if not id then return end
        popup.choiceMade=true
        auction:ChessDeclineInvite(id,owner,"declined")
        popup:Hide()
    end)
    decline:SetPoint("LEFT",accept,"RIGHT",12,0)

    local close=CreateFrame("Button",nil,popup)
    close:SetSize(20,20)
    close:SetPoint("TOPRIGHT",popup,"TOPRIGHT",-8,-8)
    close:SetNormalTexture("Interface\\\\Buttons\\\\UI-Panel-MinimizeButton-Up")
    close:SetHighlightTexture("Interface\\\\Buttons\\\\UI-Panel-MinimizeButton-Highlight")
    close:SetScript("OnClick",function()
        local id,owner=popup.inviteId,popup.inviteOwner
        popup.choiceMade=true
        if id then auction:ChessDeclineInvite(id,owner,"declined") end
        popup:Hide()
    end)

    popup:SetScript("OnHide",function(frame)
        local id,owner=frame.inviteId,frame.inviteOwner
        local shouldDecline=id and not frame.choiceMade
        frame.inviteId=nil
        frame.inviteOwner=nil
        frame.choiceMade=false
        if shouldDecline then auction:ChessDeclineInvite(id,owner,"declined",true) end
    end)

    self.chessInvitePopup=popup
    return popup
end

function auction:ChessShowInvitePopup(id,owner)
    local popup=self.chessInvitePopup or self:CreateChessInvitePopup()
    if not popup then return false end
    popup.inviteId=id
    popup.inviteOwner=owner
    popup.choiceMade=false
    popup.message:SetText("|cffffd45c"..tostring(owner).."|r приглашает вас сыграть в шахматы.")
    popup:Show()
    popup:Raise()
    return true
end

function auction:ChessCloseInvitePopup()
    local popup=self.chessInvitePopup
    if popup and popup:IsShown() then
        popup.choiceMade=true
        popup.inviteId=nil
        popup.inviteOwner=nil
        popup:Hide()
    end
end
