local auction = EPBossAuction
if not auction or not auction.RegisterModule then return end

auction:RegisterModule("durak", {
    api = auction.MODULE_API,
    title = "Подкидной дурак",
    version = GetAddOnMetadata("EPBossAuction_Durak", "Version"),
    onLoad = function()
        auction:RegisterMiniGame({
            key = "durak",
            title = "Подкидной дурак",
            description = "Классическая колода 36 карт, козыри, подкидывание и игра до пяти участников.",
            order = 20,
            create = function(frame) return auction:CreateDurakGamePanel(frame) end,
            getPanel = function() return auction.durakPanel end,
            onShow = function()
                if not auction.durak.lobby and not auction.durak.game then
                    auction:DurakRefreshPeers()
                end
                if auction.RefreshDurakPanel then auction:RefreshDurakPanel() end
            end,
        })
    end,
    callbacks = {
        PLAYER_LOGOUT = function()
            if auction.DurakLogout then auction:DurakLogout() end
        end,
    },
})
