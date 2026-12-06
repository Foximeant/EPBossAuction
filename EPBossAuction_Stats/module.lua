local auction = EPBossAuction
if not auction or not auction.RegisterModule then return end   -- ядро не загружено (Dependencies это исключает)

-- Модуль «Статистика» (EPBossAuction_Stats). Журнал выдач ведёт ядро (lootlog.lua), модуль его показывает.
auction:RegisterModule("stats", {
    api = auction.MODULE_API,
    title = "Статистика",
    version = GetAddOnMetadata("EPBossAuction_Stats", "Version"),
    defaults = {
        stats = {
            byMain = true,   -- считать выдачи и ЕП по мейнам (твинки вместе с мейном)
        },
    },
    callbacks = {
        LOOTLOG_CHANGED = function() if auction.RefreshStats then auction:RefreshStats() end end,
    },
    tabs = {
        { key = "stats", label = "Статистика", order = 40, public = false,
          icon = "Interface\\Icons\\INV_Misc_Book_09",
          desc = "Кто и что получил из добычи, сколько ЕП списано",
          create = function(frame) auction:CreateStatsPanel(frame) end,
          getPanel = function() return auction.statsPanel end,
          onShow = function() auction:RefreshStats() end },
    },
})
