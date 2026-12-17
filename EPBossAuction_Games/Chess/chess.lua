local auction = EPBossAuction
if not auction or not auction.RegisterGame then return end

-- Шахматы: регистрация в мини-играх. Партии живут только в сессии, своих данных в базе нет.
auction:RegisterGame({
    key = "chess",
    title = "Шахматы",
    desc = "Партия один на один с игроком из гильдии или группы",
    order = 10,
    icon = "Interface\\AddOns\\EPBossAuction_Games\\Chess\\media\\chess\\pieces.tga",
    iconCoords = { 0.25, 0.5, 0.25, 0.5 },   -- белый конь из атласа фигур
    create = function(parent)
        auction:CreateChessPanel(parent)
        return auction.chessPanel
    end,
    onShow = function() auction:RefreshChessPanel() end,
    getStatus = function()
        local game = auction.chess and auction.chess.game
        if game and not game.ended then return "Идёт партия: "..tostring(game.opponent) end
        return ""
    end,
    onCombat = function(inCombat) if auction.ChessOnCombatEvent then auction:ChessOnCombatEvent(inCombat) end end,
    onLogout = function() if auction.ChessLogout then auction:ChessLogout() end end,
})
