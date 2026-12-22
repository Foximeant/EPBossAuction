local auction = EPBossAuction
if not auction or not auction.RegisterModule then return end   -- ядро не загружено (Dependencies это исключает)

-- Модуль «Мини-игры» (EPBossAuction_Games). Сами игры — в подпапках, реестр — games.lua.
auction:RegisterModule("games", {
    api = auction.MODULE_API,
    title = "Мини-игры",
    version = GetAddOnMetadata("EPBossAuction_Games", "Version"),
    callbacks = {
        PLAYER_LOGOUT = function() auction:ForEachGame("onLogout") end,
        COMBAT_START = function() auction:ForEachGame("onCombat", true) end,
        COMBAT_END = function() auction:ForEachGame("onCombat", false) end,
    },
    tabs = {
        { key = "games", label = "Мини-игры", order = 70, public = true, toggle = true,
          icon = "Interface\\Icons\\INV_Misc_Dice_01",
          desc = "Игры с другими игроками EPBossAuction",
          create = function(frame) auction:CreateGamesPanel(frame) end,
          getPanel = function() return auction.gamesPanel end,
          onShow = function() auction:ShowGameLobby() end },
    },
})
