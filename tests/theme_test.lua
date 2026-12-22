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
    function f:GetWidth() return w end
    function f:GetHeight() return h end
    function f:SetSize(nw, nh) w, h = nw, nh end
    function f:GetRegions() return end
    function f:SetNormalTexture() end
    function f:SetPushedTexture() end
    function f:SetHighlightTexture() end
    function f:SetCheckedTexture() end
    function f:SetDisabledCheckedTexture() end
    function f:GetFrameLevel() return 1 end
    function f:SetFrameLevel() end
    function f:ClearAllPoints() self.pointCount = 0 end
    function f:SetPoint(...) self.lastPoint = { ... } end
    function f:SetScript(name, fn) self.scripts = self.scripts or {}; self.scripts[name] = fn end
    function f:HookScript(name, fn) self.hooks[name] = self.hooks[name] or {}; table.insert(self.hooks[name], fn) end
    function f:IsVisible() return self.visible ~= false end
    function f:IsEnabled() return self.enabled ~= false end
    function f:GetChecked() return self.checked end
    function f:Fire(name) for _, fn in ipairs(self.hooks[name] or {}) do fn(self) end end
    return f
end

CreateFrame = function() return NewFrame(0, 0) end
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
-- тугл-свитч (round): размер, ползунок, анимация, контракт _epbaRefresh
auction.db.general.shape = "round"; auction:ApplyTheme()
local box = NewFrame(32, 32)
box.checked = false
auction:SkinCheckbox(box)
if box:GetWidth() ~= 34 or box:GetHeight() ~= 18 then Fail("тугл должен быть 34x18") end
if not box._epbaKnob or not box._epbaRefresh or not box._epbaSkinned then Fail("тугл: нет ползунка/refresh") end
if box._epbaPos ~= 0 then Fail("выключенный тугл: ползунок слева") end
box.checked = true
box:Fire("OnClick")
if not box.scripts or not box.scripts.OnUpdate then Fail("после клика должна запуститься анимация") end
box.scripts.OnUpdate(box, 0.05)
if not (box._epbaPos > 0 and box._epbaPos < 1) then Fail("анимация должна идти постепенно") end
box.scripts.OnUpdate(box, 1)
if box._epbaPos ~= 1 or box.scripts.OnUpdate ~= nil then Fail("анимация должна завершиться и сняться") end
local x = box._epbaKnob.lastPoint[4]
if x ~= 3 + (34 - 12 - 6) then Fail("включённый тугл: ползунок справа, x=" .. tostring(x)) end
-- программный SetChecked на скрытом фрейме применяется сразу
local hidden = NewFrame(32, 32); hidden.visible = false; hidden.checked = false
auction:SkinCheckbox(hidden)
hidden.checked = true; hidden._epbaRefresh(hidden)
if hidden._epbaPos ~= 1 then Fail("скрытый тугл должен переключаться мгновенно") end
-- square: классический чекбокс, ползунка нет
auction.db.general.shape = "square"; auction:ApplyTheme()
local classic = NewFrame(20, 20)
classic.CreateFontString = function() local t = { SetPoint = function() end, SetText = function() end, Hide = function() end, Show = function() end, SetFontObject = function() end } return t end
GameFontNormal = {}
auction.TrySetSymbolFont = function() return true end
classic.checked = false
auction:SkinCheckbox(classic)
if classic._epbaKnob then Fail("в square тугла быть не должно") end
if classic:GetWidth() ~= 20 then Fail("в square размер чекбокса не меняется") end
print("EPBossAuction theme tests passed.")
