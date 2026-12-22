local auction = EPBossAuction
if not auction or not auction.RegisterModule then return end   -- ядро не загружено (Dependencies это исключает)

-- Модуль «Резерв» (EPBossAuction_Reserve): только вкладка-редактор. Данные резерва, запрет ставок
-- на зарезервированное, рассылка и синхронизация офицеров — в ядре (reserve.lua).
auction:RegisterModule("reserve", {
    api = auction.MODULE_API,
    title = "Резерв (редактор)",
    version = GetAddOnMetadata("EPBossAuction_Reserve", "Version"),
    tabs = {
        { key = "reserve", label = "Резерв", order = 30, public = false,
          icon = "Interface\\Icons\\INV_Misc_Key_03",
          desc = "Предметы, заранее проданные вне гильдии: на них нельзя ставить",
          create = function(frame) auction:CreateReservePanel(frame) end,
          getPanel = function() return auction.reservePanel end,
          onShow = function()
              if not auction.reserveBoss then auction.reserveBoss = auction.selectedBoss end
              auction:RefreshReserve()
          end },
    },
})
