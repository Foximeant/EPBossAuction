local auction = EPBossAuction
if not auction or not auction.RegisterModule then return end

auction:RegisterModule("chess", {
    api = auction.MODULE_API,
    title = "Шахматы",
    version = GetAddOnMetadata("EPBossAuction_Chess", "Version"),
    callbacks = {
        PLAYER_LOGOUT = function()
            if auction.ChessLogout then auction:ChessLogout() end
        end,
        COMBAT_START = function()
            if auction.ChessOnCombatEvent then auction:ChessOnCombatEvent(true) end
        end,
        COMBAT_END = function()
            if auction.ChessOnCombatEvent then auction:ChessOnCombatEvent(false) end
        end,
    },
    tabs = {
        {
            key = "minigames", label = "Мини-Игры", order = 70, public = true, toggle = true,
            icon = "Interface\\Icons\\INV_Misc_Dice_01",
            desc = "Мини-игры. Сейчас доступна игра в шахматы",
            create = function(frame) auction:CreateMiniGamesPanel(frame) end,
            getPanel = function() return auction.miniGamesPanel end,
            onShow = function() if auction.RefreshChessPanel then auction:RefreshChessPanel() end end,
        },
    },
})
