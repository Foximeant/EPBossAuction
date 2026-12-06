local auction = EPBossAuction
if not auction or not auction.RegisterModule then return end   -- ядро не загружено (Dependencies это исключает)

-- Модуль «Шахматы» (EPBossAuction_Chess). Партии живут только в сессии, своих данных в базе нет.
auction:RegisterModule("chess", {
    api = auction.MODULE_API,
    title = "Шахматы",
    version = GetAddOnMetadata("EPBossAuction_Chess", "Version"),
    callbacks = {
        PLAYER_LOGOUT = function() if auction.ChessLogout then auction:ChessLogout() end end,
        COMBAT_START = function() if auction.ChessOnCombatEvent then auction:ChessOnCombatEvent(true) end end,
        COMBAT_END = function() if auction.ChessOnCombatEvent then auction:ChessOnCombatEvent(false) end end,
    },
    tabs = {
        { key = "chess", label = "Шахматы", order = 70, public = true, toggle = true,
          icon = "Interface\\Icons\\INV_Misc_Dice_01",
          desc = "Шахматные партии один на один с игроками EPBossAuction",
          create = function(frame) auction:CreateChessPanel(frame) end,
          getPanel = function() return auction.chessPanel end,
          onShow = function() auction:RefreshChessPanel() end },
    },
})
