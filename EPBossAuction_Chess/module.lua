local auction = EPBossAuction
if not auction or not auction.RegisterModule then return end

auction:RegisterModule("chess", {
    api = auction.MODULE_API,
    title = "Шахматы",
    version = GetAddOnMetadata("EPBossAuction_Chess", "Version"),
    onLoad = function()
        auction:RegisterMiniGame({
            key = "chess",
            title = "Шахматы",
            description = "Партия один на один, шах, мат, рокировка, превращение и ничьи.",
            order = 10,
            create = function(frame) return auction:CreateChessGamePanel(frame) end,
            getPanel = function() return auction.chessPanel end,
            onShow = function()
                if auction.ChessRefreshPeers then auction:ChessRefreshPeers() end
                if auction.RefreshChessPanel then auction:RefreshChessPanel() end
            end,
        })
    end,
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
})
