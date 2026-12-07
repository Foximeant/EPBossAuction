local auction = EPBossAuction
if not auction or not auction.RegisterModule then return end

auction:RegisterModule("attendance", {
    api = auction.MODULE_API,
    title = "Посещаемость",
    version = GetAddOnMetadata("EPBossAuction_Attendance", "Version"),
    defaults = {
        attendance = { byMain = true },
    },
    onLoad = function(db)
        auction.attendance = type(db.attendance) == "table" and db.attendance or {}
        auction.attendanceMeta = { clearedBefore = 0, deleted = {} }
        if type(db.attendanceMeta) == "table" then
            auction.attendanceMeta.clearedBefore = tonumber(db.attendanceMeta.clearedBefore) or 0
            if type(db.attendanceMeta.deleted) == "table" then
                auction.attendanceMeta.deleted = db.attendanceMeta.deleted
            end
        end
    end,
    onSave = function(db)
        db.attendance = auction.attendance or {}
        db.attendanceMeta = auction.attendanceMeta or { clearedBefore = 0, deleted = {} }
    end,
    callbacks = {
        WORLD_ENTER_SYNC = function()
            if auction.ScheduleAttendanceAutoSync then auction:ScheduleAttendanceAutoSync() end
        end,
        WINDOW_RESIZED = function()
            if auction.RefreshAttendance then auction:RefreshAttendance() end
        end,
    },
    tabs = {
        {
            key = "attendance", label = "Attendance", order = 20, public = false,
            icon = "Interface\\Icons\\INV_Misc_Note_01",
            desc = "История посещаемости рейдов: кто был на каких боссах, процент посещений, ручная запись",
            create = function(frame) auction:CreateAttendancePanel(frame) end,
            getPanel = function() return auction.attendancePanel end,
            onShow = function() if auction.RefreshAttendance then auction:RefreshAttendance() end end,
        },
    },
})
