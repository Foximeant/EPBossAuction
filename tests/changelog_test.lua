-- Проверка changelog.lua: формат записей, разделы, GetChangelogLines.
-- Запуск из корня репозитория: lua5.1 tests/changelog_test.lua
EPBossAuction = {}
dofile("EPBossAuction/changelog.lua")
local auction = EPBossAuction
local function Fail(msg) error("changelog_test: " .. msg, 2) end

local allowed = {}
for _, s in ipairs(auction.CHANGELOG_SECTIONS) do allowed[s.key] = true end

local count = 0
for version, entry in pairs(auction.changelog) do
    count = count + 1
    if not version:match("^%d+%.%d+%.%d+$") then Fail("ключ не вида x.y.z: " .. tostring(version)) end
    if type(entry) ~= "table" then Fail(version .. ": запись не таблица") end
    local items = 0
    for key, list in pairs(entry) do
        if not allowed[key] then Fail(version .. ": неизвестный раздел «" .. tostring(key) .. "»") end
        if type(list) ~= "table" then Fail(version .. "." .. key .. ": не список") end
        for i, text in ipairs(list) do
            items = items + 1
            if type(text) ~= "string" or text:match("^%s*$") then Fail(version .. "." .. key .. "[" .. i .. "]: пустой пункт") end
            if text:find("^Исправлен") then Fail(version .. "." .. key .. "[" .. i .. "]: «Исправлено» дублирует заголовок раздела") end
        end
    end
    if items == 0 then Fail(version .. ": запись без пунктов") end
end
if count < 30 then Fail("подозрительно мало версий: " .. count) end
if not auction.changelog["4.2.0"] then Fail("нет записи 4.2.0") end

-- разделы идут в порядке «Добавлено, Изменено, Исправлено», пустые пропускаются
local lines = auction:GetChangelogLines("3.5.2")
local titles = {}
for _, l in ipairs(lines) do
    local t = l:match("^|c%x%x%x%x%x%x%x%x(.-)|r$")
    if t then titles[#titles + 1] = t end
end
if table.concat(titles, ",") ~= "Изменено:,Исправлено:" then Fail("заголовки 3.5.2: " .. table.concat(titles, ",")) end
if not lines[2]:find("^  •", 1) then Fail("пункты должны начинаться с маркера") end

-- старый плоский формат тоже читается (без заголовков)
auction.changelog["0.0.1"] = { "один", "два" }
local flat = auction:GetChangelogLines("0.0.1")
if #flat ~= 2 or not flat[1]:find("один", 1, true) then Fail("плоский формат") end
if #auction:GetChangelogLines("9.9.9") ~= 0 then Fail("неизвестная версия -> пустой список") end

-- Полный текст окна «Что нового?» режется на несколько FontString-блоков:
-- каждый блок должен укладываться в безопасный лимит, а старые версии не
-- должны теряться (раньше один длинный текст обрывался на 4.1.0).
local versions = {}
for v in pairs(auction.changelog) do versions[#versions + 1] = v end
local chunks = auction:BuildChangelogTextChunks(versions)
if #chunks < 2 then Fail("длинный список не разбит на блоки") end
for i, chunk in ipairs(chunks) do
    if #chunk > auction.CHANGELOG_CHUNK_BYTES then
        Fail("блок " .. i .. " длиннее лимита: " .. #chunk .. " байт")
    end
end
local joined = table.concat(chunks, "\n")
for _, needle in ipairs({ "4.2.0", "4.1.0", "3.1.0", "Неподвижные заголовки колонок" }) do
    if not joined:find(needle, 1, true) then Fail("в разбитом тексте нет: " .. needle) end
end
local forced = auction:BuildChangelogTextChunks({ "4.2.0" }, 2000)
if #forced < 2 then Fail("маленький лимит должен дать несколько блоков") end
for i, chunk in ipairs(forced) do
    if #chunk > 2000 then Fail("блок " .. i .. " больше заданного лимита: " .. #chunk) end
end
print("EPBossAuction changelog tests passed.")
