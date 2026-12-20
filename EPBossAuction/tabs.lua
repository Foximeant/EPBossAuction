local auction = EPBossAuction

-- ============================================================
-- tabs.lua — вкладки главного окна (реестр)
-- ============================================================
-- Три-восемь квадратных вкладок слева от главного окна (иконка на всю кнопку, название — в
-- тултипе). Вкладки — дочерние рамки главного окна, поэтому двигаются, масштабируются и
-- прячутся вместе с ним. Активная вкладка красится в цвет панели, получает золотую полоску
-- слева и "заплатку" поверх левой рамки окна — выглядит как продолжение окна. Неактивные
-- темнее, с обесцвеченной иконкой. Скин свой (не SkinButton): общий OnLeave-хук SkinButton
-- сбрасывал бы подсветку активной вкладки.
--
-- Вкладку регистрирует ядро (ставки, избранное, настройки) или модуль (в списке tabs
-- RegisterModule, см. module.lua):
--   auction:RegisterTab({
--       key = "attendance", label = "Посещаемость", icon = "Interface\\Icons\\...",
--       desc = "пояснение во второй строке тултипа",
--       order = 20,                  -- место в колонке (меньше — выше): ставки 10, ... настройки 100
--       public = false,              -- true — видна всем; false — только с офицерским доступом
--       toggle = false,              -- true — повторный клик возвращает на «Ставки»
--       gapBefore = false,           -- увеличенный промежуток перед вкладкой (у шестерёнки)
--       create = function(frame) end,     -- построить панель (один раз, при создании окна)
--       getPanel = function() return panel end,   -- панель вкладки (её прячут/показывают)
--       onShow = function() end,     -- после показа панели (обычно обновить содержимое)
--   })
-- Вкладку можно зарегистрировать и после создания окна (модуль подключился позже): кнопка и
-- панель создаются сразу.
-- ============================================================

local TAB_SIZE = 36        -- сторона квадрата
local TAB_GAP = 4          -- промежуток между вкладками
local TAB_TOP_OFFSET = 16  -- отступ первой вкладки от верха окна
local TAB_ICON_INSET = 3   -- отступ иконки от рамки кнопки
local TAB_FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

auction.tabDefs = {}   -- key -> def
local tabOrder = {}    -- defs по возрастанию order

function auction:RegisterTab(def)
    if type(def) ~= "table" or not def.key or self.tabDefs[def.key] then return end
    self.tabDefs[def.key] = def
    tabOrder[#tabOrder + 1] = def
    table.sort(tabOrder, function(a, b)
        local oa, ob = a.order or 50, b.order or 50
        if oa ~= ob then return oa < ob end
        return a.key < b.key
    end)
    if self.mainTabs and self.tabsParent then   -- окно уже построено
        self:AddMainTab(def)
        if def.create then def.create(self.tabsParent) end
        self:UpdateMainTabs()
    end
    -- «Главная» строит плитки разделов по tabDefs: модуль мог зарегистрировать
    -- вкладку уже после создания окна — обновляем сайдбар и его раскладку.
    if self.homePanel and self.RefreshHomeNav and self.LayoutHome then
        self:RefreshHomeNav()
        self:LayoutHome()
    end
end

-- Одна кнопка-вкладка.
function auction:AddMainTab(def)
    local frame = self.tabsParent
    local c = self.theme.colors
    local tab = CreateFrame("Button", nil, frame)
    tab:SetSize(TAB_SIZE, TAB_SIZE)
    tab:SetPoint("TOPRIGHT", frame, "TOPLEFT", 0, -TAB_TOP_OFFSET)   -- точное место ставит UpdateMainTabs
    -- В скруглённой теме вкладка получает тот же 9-slice-шов, что панели и
    -- кнопки (в квадратной Shape ничего не меняет — остаётся 1px-рамка).
    self:Shape(tab)
    tab:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 }
    })

    -- Иконка на всю кнопку (с небольшим отступом от рамки, края иконки обрезаны)
    tab.icon = tab:CreateTexture(nil, "ARTWORK")
    tab.icon:SetPoint("TOPLEFT", TAB_ICON_INSET, -TAB_ICON_INSET)
    tab.icon:SetPoint("BOTTOMRIGHT", -TAB_ICON_INSET, TAB_ICON_INSET)
    tab.icon:SetTexture(def.icon)
    if not tab.icon:GetTexture() then   -- на сервере нет такой иконки
        tab.icon:SetTexture(TAB_FALLBACK_ICON)
    end
    tab.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    -- Золотая полоска слева — только у активной вкладки. В скруглённой теме
    -- укорачиваем её сверху/снизу, чтобы не вылезала за скруглённые углы.
    local accentInset = self:IsRound() and 6 or 1
    tab.accent = tab:CreateTexture(nil, "OVERLAY")
    tab.accent:SetTexture(c.accent[1], c.accent[2], c.accent[3], 1)
    tab.accent:SetPoint("TOPLEFT", 1, -accentInset)
    tab.accent:SetPoint("BOTTOMLEFT", 1, accentInset)
    tab.accent:SetWidth(2)

    -- "Заплатка" цвета панели поверх правой рамки вкладки и левой рамки
    -- окна: у активной вкладки шва между ней и окном не видно
    tab.cover = tab:CreateTexture(nil, "OVERLAY")
    tab.cover:SetTexture(c.panel[1], c.panel[2], c.panel[3], 1)
    tab.cover:SetPoint("TOPRIGHT", tab, "TOPRIGHT", 1, -1)
    tab.cover:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 1, 1)
    tab.cover:SetWidth(3)
    if self:IsRound() then tab.cover:Hide() end

    tab.key = def.key
    tab.label = def.label
    tab.desc = def.desc
    tab:SetScript("OnClick", function()
        -- Повторный клик по переключателю (шестерёнка, избранное…) возвращает на «Ставки»
        -- (у игроков без доступа других вкладок нет, вернуться больше нечем).
        if def.toggle and auction.activeTab == def.key then
            auction:ShowMainTab("bids")
        else
            auction:ShowMainTab(def.key)
        end
    end)
    tab:SetScript("OnEnter", function(self)
        self.hover = true
        auction:UpdateMainTabs()
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        -- Как у кнопок шапки: название (золотое) и краткое пояснение
        GameTooltip:AddLine(self.label)
        if self.desc then GameTooltip:AddLine(self.desc, 0.5, 1, 0.5, true) end
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function(self)
        self.hover = false
        GameTooltip:Hide()
        auction:UpdateMainTabs()
    end)
    self.mainTabs[def.key] = tab
end

-- Вкладка, открываемая после входа в игру/перезагрузки интерфейса. Если
-- модуль «Главная» почему-то не загружен — «Ставки».
function auction:GetDefaultTab()
    return self.tabDefs and self.tabDefs.home and "home" or "bids"
end

-- Открыть главное окно сразу на «Ставках». Вызывается по клику на логотип:
-- из шапки главного окна на любой вкладке и из логотипов вторичных окон
-- (справка, настройки, «Что нового», контакты). sourceFrame прячется, чтобы
-- не перекрывать главное окно.
function auction:OpenBidsWindow(sourceFrame)
    if sourceFrame and sourceFrame ~= self.frame then sourceFrame:Hide() end
    if not self.frame then return end
    if not self.frame:IsShown() then self.frame:Show() end
    self:ShowMainTab("bids")
end

-- Строит вкладки и панели всех зарегистрированных вкладок. Вызывается один раз из CreateUI
-- (UI.lua), когда левая панель и таблица ставок уже созданы.
function auction:CreateTabs(frame)
    self.tabsParent = frame
    self.mainTabs = {}
    for _, def in ipairs(tabOrder) do self:AddMainTab(def) end
    for _, def in ipairs(tabOrder) do
        if def.create then def.create(frame) end
    end
    -- При входе открываем «Главную». Дальше Hide/Show окна не пересоздаёт
    -- вкладки и не трогает activeTab — последняя открытая вкладка запоминается
    -- до конца игровой сессии.
    self.activeTab = self:GetDefaultTab()
    self:ShowMainTab(self.activeTab)
end

-- Перекрашивает вкладки под активную и раскладывает видимые в колонку. Вкладки с
-- public = true видны всем, остальные — тем, у кого офицерский доступ (у остальных окно
-- выглядит как раньше, плюс шестерёнка и общие вкладки). Если доступ пропал, а открыта
-- закрытая вкладка — возвращает на «Главную».
function auction:UpdateMainTabs()
    if not self.mainTabs then return end
    local c = self.theme.colors
    local hasAccess = self:HasOfficerAccess()

    local active = self.tabDefs[self.activeTab]
    if active and not (hasAccess or active.public) then
        self:ShowMainTab(self:GetDefaultTab())
        return
    end

    local previous
    for _, def in ipairs(tabOrder) do
        local tab = self.mainTabs[def.key]
        if tab then
            if not (hasAccess or def.public) then
                tab:Hide()
            else
                tab:ClearAllPoints()
                if previous then
                    local gap = def.gapBefore and (TAB_GAP * 4) or TAB_GAP
                    tab:SetPoint("TOP", previous, "BOTTOM", 0, -gap)
                else
                    tab:SetPoint("TOPRIGHT", self.tabsParent, "TOPLEFT", 0, -TAB_TOP_OFFSET)
                end
                previous = tab
                tab:Show()
                if tab.key == self.activeTab then
                    tab:SetBackdropColor(c.panel[1], c.panel[2], c.panel[3], 1)
                    tab:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
                    tab.icon:SetDesaturated(false)
                    tab.icon:SetAlpha(1)
                    tab.accent:Show()
                    if self:IsRound() then
                        tab.cover:Hide()   -- у скруглённой вкладки нет прямого шва к окну
                    else
                        tab.cover:Show()
                    end
                else
                    tab:SetBackdropColor(c.inputBg[1], c.inputBg[2], c.inputBg[3], 1)
                    if tab.hover then
                        tab:SetBackdropBorderColor(c.accent[1], c.accent[2], c.accent[3], 1)
                        tab.icon:SetDesaturated(false)
                        tab.icon:SetAlpha(1)
                    else
                        tab:SetBackdropBorderColor(c.border[1], c.border[2], c.border[3], c.border[4])
                        tab.icon:SetDesaturated(true)
                        tab.icon:SetAlpha(0.6)
                    end
                    tab.accent:Hide()
                    tab.cover:Hide()
                end
            end
        end
    end
end

-- Переключает содержимое окна: "bids" (левая панель + таблица ставок) или панель вкладки
-- (одна панель на всю ширину). Без офицерского доступа закрытые вкладки не пускает;
-- неизвестную вкладку (модуль не установлен) заменяет на «Главную».
function auction:ShowMainTab(tab)
    local def = self.tabDefs[tab]
    if not def or not (def.public or self:HasOfficerAccess()) then
        tab = self:GetDefaultTab()
        def = self.tabDefs[tab]
    end
    self.activeTab = tab

    -- Кнопка «★ Мои» (белый список, watchlist.lua) нужна только над таблицей ставок
    if self.watchButton then
        if tab == "bids" then self.watchButton:Show() else self.watchButton:Hide() end
    end
    -- Строка статуса над таблицей («Босс: …», «Вы — лутмастер…», «Ставки
    -- закрыты») относится только к вкладке «Ставки».
    if self.bidHeader then
        if tab == "bids" then self.bidHeader:Show() else self.bidHeader:Hide() end
    end
    -- Логотип-бренд в шапке окна нужен там, где нет левой панели с большим
    -- логотипом EPBA (то есть на всех вкладках, кроме «Ставок»).
    if self.brandButton then
        if tab == "bids" then self.brandButton:Hide() else self.brandButton:Show() end
    end

    -- Прячем панели всех остальных вкладок
    for key, d in pairs(self.tabDefs) do
        local panel = d.getPanel and d.getPanel()
        if key ~= tab and panel then panel:Hide() end
    end

    if tab == "bids" then
        self.leftPanel:Show()
        self.scrollFrame:Show()
        if self.scrollBG then self.scrollBG:Show() end
        self:UpdateHeaderStatus()
        if self.selectedBoss then self:RequestRefresh() end
    else
        self.leftPanel:Hide()
        self.scrollFrame:Hide()
        if self.scrollBG then self.scrollBG:Hide() end
        local panel = def.getPanel and def.getPanel()
        if panel then panel:Show() end
        if def.onShow then def.onShow() end
    end
    self:UpdateMainTabs()
end

-- Вкладки ядра. Остальные регистрируют модули (и favorites.lua).
auction:RegisterTab({ key = "bids", label = "Ставки", order = 10, public = true,
    icon = "Interface\\Icons\\INV_Misc_Coin_01",
    desc = "Таблица ставок на предметы выбранного босса" })
auction:RegisterTab({ key = "settings", label = "Настройки", order = 100, public = true, toggle = true, gapBefore = true,
    icon = "Interface\\Icons\\INV_Misc_Gear_01",
    desc = "Окно, миникарта, вид таблицы, звук, правила рейда",
    getPanel = function() return auction.settingsPanel end })
