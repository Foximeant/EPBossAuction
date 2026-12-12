-- Проверка слоя тем (theme.lua) на заглушках: палитры, ApplyTheme, auction:Shape.
-- Запуск из корня репозитория: lua5.1 tests/theme_test.lua
EPBossAuction = { db = { general = {} } }
StaticPopupDialogs = {}
local function Fail(msg) error("theme_test: " .. msg, 2) end

local function NewTexture()
    local t = { shown = true, color = nil, points = 0 }
    function t:SetTexture(f) self.file = f end
    function t:SetTexCoord() end
    function t:SetVertexColor(...) self.color = { ... } end
    function t:SetSize(w, h) self.w, self.h = w, h end
    function t:ClearAllPoints() self.points = 0 end
    function t:SetPoint() self.points = self.points + 1 end
    function t:Show() self.shown = true end
    function t:Hide() self.shown = false end
    return t
end
local function NewFrame(w, h)
    local f = { textures = {}, hooks = {}, raw = {} }
    function f:SetBackdrop(bd) self.raw.backdrop = bd end
    function f:SetBackdropColor(...) self.raw.color = { ... } end
    function f:SetBackdropBorderColor(...) self.raw.border = { ... } end
    function f:CreateTexture() local t = NewTexture(); table.insert(self.textures, t); return t end
    function f:HookScript(name, fn) self.hooks[name] = fn end
    function f:GetWidth() return w end
    function f:GetHeight() return h end
    return f
end

dofile("EPBossAuction/theme.lua")
local auction = EPBossAuction
local FLAT = "Interface\\Buttons\\WHITE8x8"

-- палитры: все ключи есть у каждой темы
local keys
for _, name in ipairs(auction.PALETTE_ORDER) do
    auction.db.general.palette = name
    auction:ApplyTheme()
    local c = auction.theme.colors
    local n = 0
    for k, v in pairs(c) do n = n + 1; if #v ~= 4 then Fail(name .. "." .. k .. " не RGBA") end end
    keys = keys or n
    if n ~= keys then Fail("у палитры " .. name .. " другой набор цветов") end
end
-- неизвестные значения -> по умолчанию
auction.db.general.palette, auction.db.general.shape = "nope", "nope"
auction:ApplyTheme()
if auction.theme.palette ~= "dark" or auction.theme.shape ~= "round" then Fail("значения по умолчанию") end
-- ссылка на таблицу colors сохраняется при смене палитры
local ref = auction.theme.colors
auction.db.general.palette = "midnight"; auction:ApplyTheme()
if auction.theme.colors ~= ref then Fail("colors должна обновляться на месте") end

-- round: плоский backdrop заменяется текстурами, цвета идут в них
auction.db.general.shape = "round"; auction:ApplyTheme()
local f = NewFrame(200, 100)
auction:Shape(f)
f:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
if f.raw.backdrop ~= nil then Fail("в round настоящий backdrop должен сниматься") end
if #f.textures ~= 17 then Fail("ожидалось 9+8 текстур, получено " .. #f.textures) end
f:SetBackdropColor(0.1, 0.2, 0.3, 0.4)
f:SetBackdropBorderColor(1, 0, 0, 1)
if f.raw.color or f.raw.border then Fail("цвета не должны уходить в настоящий backdrop") end
if f.textures[1].color[3] ~= 0.3 then Fail("заливка не окрашена") end
if f.textures[10].color[1] ~= 1 then Fail("контур не окрашен") end
if not f.textures[1].file:find("round_fill", 1, true) or f.textures[1].file:find("_s", 1, true) then Fail("для 200x100 нужны крупные углы") end
local small = NewFrame(80, 20)
auction:Shape(small); small:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
if not small.textures[1].file:find("round_fill_s", 1, true) then Fail("для 80x20 нужны малые углы") end
if small.textures[1].w ~= 6 then Fail("угол малой формы 6 px") end
local tiny = NewFrame(8, 8)
auction:Shape(tiny); tiny:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
if tiny.textures[1].w > 4 then Fail("углы не должны перекрываться на 8x8") end
-- не плоский backdrop идёт настоящим методом, форма снимается
local dlg = { bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface/Tooltips/UI-Tooltip-Border" }
f:SetBackdrop(dlg)
if f.raw.backdrop ~= dlg then Fail("не плоский backdrop должен проходить как есть") end
if f.textures[1].shown then Fail("форма должна скрываться") end
f:SetBackdropColor(0, 0, 0, 1)
if not f.raw.color then Fail("после снятия формы цвета идут в настоящий backdrop") end
-- только заливка: контур скрыт
local fillOnly = NewFrame(100, 50)
auction:Shape(fillOnly); fillOnly:SetBackdrop({ bgFile = FLAT })
if fillOnly.textures[10].shown then Fail("без edgeFile контур скрыт") end
-- square: всё проходит как раньше
auction.db.general.shape = "square"; auction:ApplyTheme()
local sq = NewFrame(200, 100)
auction:Shape(sq)
local bd = { bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 }
sq:SetBackdrop(bd); sq:SetBackdropColor(1, 1, 1, 1)
if sq.raw.backdrop ~= bd or not sq.raw.color or #sq.textures ~= 0 then Fail("square не должен создавать текстуры") end
-- идемпотентность
auction:Shape(sq); auction:Shape(sq)
print("EPBossAuction theme tests passed.")
