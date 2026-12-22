local auction = EPBossAuction
if not auction or not auction.RegisterModule then return end   -- ядро не загружено (Dependencies это исключает)

-- Модуль «Посещаемость» (EPBossAuction_Attendance). Последний файл в .toc: регистрируется,
-- когда все функции модуля уже определены. Что получает ядро и что отдаёт — см. module.lua ядра.
auction:RegisterModule("attendance", {
    api = auction.MODULE_API,
    title = "Посещаемость",
    version = GetAddOnMetadata("EPBossAuction_Attendance", "Version"),
    defaults = {
        attendance = {
            byMain = true,   -- считать посещаемость по мейнам (твинки вместе с мейном)
        },
    },
    -- История посещаемости и метки удалений/очистки для синхронизации между офицерами
    onLoad = function(db)
        auction.attendance = (type(db.attendance) == "table") and db.attendance or {}
        auction.attendanceMeta = { clearedBefore = 0, deleted = {} }
        if type(db.attendanceMeta) == "table" then
            auction.attendanceMeta.clearedBefore = tonumber(db.attendanceMeta.clearedBefore) or 0
            if type(db.attendanceMeta.deleted) == "table" then auction.attendanceMeta.deleted = db.attendanceMeta.deleted end
        end
    end,
    onSave = function(db)
        -- В «Режиме разработчика» в памяти лежит псевдоистория для проверки
        -- вкладки. В сохранённый профиль пишем настоящие таблицы, снятые до
        -- подмены, чтобы тестовые данные не пережили выключение режима.
        local orig = auction.IsDeveloperMode and auction:IsDeveloperMode() and auction.devOriginalData or nil
        db.attendance = orig and orig.attendance or auction.attendance
        db.attendanceMeta = orig and orig.attendanceMeta or auction.attendanceMeta
    end,
    callbacks = {
        -- один раз за сессию, через 25 сек после входа в мир (attendance_sync.lua)
        WORLD_ENTER_SYNC = function() auction:ScheduleAttendanceAutoSync() end,
        WINDOW_RESIZED = function() if auction.RefreshAttendance then auction:RefreshAttendance() end end,
    },
    tabs = {
        { key = "attendance", label = "Attendance", order = 20, public = false,
          icon = "Interface\\Icons\\INV_Misc_Note_01",
          desc = "История посещаемости рейдов: кто был на каких боссах, процент посещений, ручная запись",
          create = function(frame) auction:CreateAttendancePanel(frame) end,
          getPanel = function() return auction.attendancePanel end,
          onShow = function() auction:RefreshAttendance() end },
    },
})
