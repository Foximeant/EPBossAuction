local auction = EPBossAuction
if not auction or not auction.RegisterModule then return end

auction:RegisterModule("minigames", {
    api = auction.MODULE_API,
    title = "Мини-Игры",
    version = GetAddOnMetadata("EPBossAuction_MiniGames", "Version"),
    tabs = {
        {
            key = "minigames", label = "Мини-Игры", order = 70, public = true, toggle = true,
            icon = "Interface\\Icons\\INV_Misc_Dice_01",
            desc = "Шахматы, карточные игры и другие развлечения",
            create = function(frame) auction:CreateMiniGamesPanel(frame) end,
            getPanel = function() return auction.miniGamesPanel end,
            onShow = function() auction:RefreshMiniGamesList() end,
        },
    },
})
