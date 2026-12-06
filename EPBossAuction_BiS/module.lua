local auction = EPBossAuction
if not auction or not auction.RegisterModule then return end   -- ядро не загружено (Dependencies это исключает)

-- Модуль «BiS-листы» (EPBossAuction_BiS). Данные — EPBossAuctionDB.bis (см. bis.lua).
auction:RegisterModule("bis", {
    api = auction.MODULE_API,
    title = "BiS-листы",
    version = GetAddOnMetadata("EPBossAuction_BiS", "Version"),
    tabs = {
        { key = "bis", label = "BiS-листы", order = 60, public = true, toggle = true,
          icon = "Interface\\Icons\\INV_Helmet_01",
          desc = "Конструктор BiS-листов: лучшие предметы по слотам для класса и специализации, заметки, экспорт и импорт",
          create = function(frame) auction:CreateBisPanel(frame) end,
          getPanel = function() return auction.bisPanel end,
          onShow = function() auction:RefreshBis() end },
    },
})
