local auction = EPBossAuction
local Engine = {}
auction.DurakEngine = Engine

Engine.MIN_PLAYERS = 2
Engine.MAX_PLAYERS = 5
Engine.MAX_ATTACK = 6
Engine.HAND_SIZE = 6

local RANK_LABELS = {
    [6] = "6", [7] = "7", [8] = "8", [9] = "9",
    [10] = "10", [11] = "В", [12] = "Д", [13] = "К", [14] = "Т",
}
local SUIT_LABELS = { "♥", "♦", "♣", "♠" }

function Engine.cardId(suit, rank)
    if type(suit) ~= "number" or type(rank) ~= "number"
        or suit < 1 or suit > 4 or rank < 6 or rank > 14 then
        return nil
    end
    return (suit - 1) * 9 + (rank - 6)
end

function Engine.cardInfo(card)
    card = tonumber(card)
    if not card or card < 0 or card > 35 or card ~= math.floor(card) then return nil end
    local suit = math.floor(card / 9) + 1
    local rank = (card % 9) + 6
    return suit, rank
end

function Engine.cardRankLabel(card)
    local suit, rank = Engine.cardInfo(card)
    if not suit then return "?" end
    return tostring(RANK_LABELS[rank])
end

function Engine.cardLabel(card)
    local suit, rank = Engine.cardInfo(card)
    if not suit then return "?" end
    return tostring(RANK_LABELS[rank])..SUIT_LABELS[suit]
end

function Engine.sortHand(hand)
    table.sort(hand, function(a, b)
        local suitA, rankA = Engine.cardInfo(a)
        local suitB, rankB = Engine.cardInfo(b)
        if suitA ~= suitB then return suitA < suitB end
        return rankA < rankB
    end)
    return hand
end

local function HasCard(hand, card)
    for i = 1, #hand do
        if hand[i] == card then return i end
    end
    return nil
end

local function RemoveCard(hand, card)
    local index = HasCard(hand, card)
    if not index then return false end
    table.remove(hand, index)
    return true
end

local function NextEligible(state, startIndex)
    local count = #state.players
    for offset = 0, count - 1 do
        local index = ((startIndex - 1 + offset) % count) + 1
        if #state.stock > 0 or #(state.hands[index] or {}) > 0 then
            return index
        end
    end
    return nil
end

local function DrawOne(state)
    local count = #state.stock
    if count == 0 then return nil end
    -- The exposed trump card is at the bottom and is drawn only after
    -- every other card in the stock has been taken.
    if count == 1 then
        return table.remove(state.stock, 1)
    end
    return table.remove(state.stock)
end

local function AllCovered(state)
    if #state.table == 0 then return false end
    for _, entry in ipairs(state.table) do
        if not entry.defense then return false end
    end
    return true
end

local function FinishIfOnlyOneRemains(state)
    if #state.stock > 0 then return false end
    local remaining = {}
    for i = 1, #state.players do
        if #(state.hands[i] or {}) > 0 then
            remaining[#remaining + 1] = i
        end
    end
    if #remaining > 1 then return false end

    state.finished = true
    state.phase = "finished"
    state.attackClosed = true
    state.durak = remaining[1]
    state.winners = {}
    for i = 1, #state.players do
        if i ~= state.durak then
            state.winners[#state.winners + 1] = i
        end
    end
    if not state.durak then
        state.endReason = "Все игроки одновременно избавились от карт"
    else
        state.endReason = state.players[state.durak].." остался с картами"
    end
    return true
end

local function RefillHands(state, firstPlayer)
    local count = #state.players
    for offset = 0, count - 1 do
        local index = ((firstPlayer - 1 + offset) % count) + 1
        local hand = state.hands[index]
        while #hand < Engine.HAND_SIZE and #state.stock > 0 do
            local card = DrawOne(state)
            if card == nil then break end
            hand[#hand + 1] = card
        end
        Engine.sortHand(hand)
    end
end

local function CompleteRound(state, wasTaken)
    local previousAttacker = state.attacker
    local previousDefender = state.defender

    if wasTaken then
        local hand = state.hands[previousDefender]
        for _, entry in ipairs(state.table) do
            hand[#hand + 1] = entry.attack
            if entry.defense then hand[#hand + 1] = entry.defense end
        end
        Engine.sortHand(hand)
    else
        for _, entry in ipairs(state.table) do
            state.discard[#state.discard + 1] = entry.attack
            if entry.defense then state.discard[#state.discard + 1] = entry.defense end
        end
    end

    state.lastRoundTaken = wasTaken and true or false
    state.lastRoundAttacker = previousAttacker
    state.lastRoundDefender = previousDefender
    state.table = {}
    state.attackClosed = false

    RefillHands(state, previousAttacker)
    if FinishIfOnlyOneRemains(state) then return end

    local candidate
    if wasTaken then
        candidate = (previousDefender % #state.players) + 1
    else
        candidate = previousDefender
    end
    local nextAttacker = NextEligible(state, candidate)
    if not nextAttacker then
        state.finished = true
        state.phase = "finished"
        state.endReason = "Нет игроков, способных продолжить"
        state.durak = nil
        state.winners = {}
        return
    end

    local nextDefender = NextEligible(state, (nextAttacker % #state.players) + 1)
    if not nextDefender then
        state.finished = true
        state.phase = "finished"
        state.endReason = "Партия завершена"
        state.durak = nil
        state.winners = {}
        return
    end

    state.attacker = nextAttacker
    state.defender = nextDefender
    state.defenderInitialHand = #state.hands[nextDefender]
    state.phase = "attack"
    state.attackClosed = false
    state.round = (state.round or 1) + 1
end

function Engine.newGame(playerNames)
    if type(playerNames) ~= "table" then return nil, "Нужен список игроков" end
    local count = #playerNames
    if count < Engine.MIN_PLAYERS or count > Engine.MAX_PLAYERS then
        return nil, "В подкидного дурака играют от 2 до 5 человек"
    end

    local seen = {}
    for i = 1, count do
        local name = playerNames[i]
        if type(name) ~= "string" or name == "" or seen[name] then
            return nil, "В списке игроков есть пустое или повторяющееся имя"
        end
        seen[name] = true
    end

    local deck = {}
    for card = 0, 35 do deck[#deck + 1] = card end
    for i = #deck, 2, -1 do
        local j = math.random(i)
        deck[i], deck[j] = deck[j], deck[i]
    end

    local hands = {}
    for i = 1, count do hands[i] = {} end
    for round = 1, Engine.HAND_SIZE do
        for player = 1, count do
            hands[player][#hands[player] + 1] = table.remove(deck)
        end
    end
    for i = 1, count do Engine.sortHand(hands[i]) end

    local trumpCard = deck[1]
    local trumpSuit = Engine.cardInfo(trumpCard)
    local attacker = 1
    local lowestTrump = nil
    for player = 1, count do
        for _, card in ipairs(hands[player]) do
            local suit, rank = Engine.cardInfo(card)
            if suit == trumpSuit and (not lowestTrump or rank < lowestTrump) then
                lowestTrump = rank
                attacker = player
            end
        end
    end

    local defender = (attacker % count) + 1
    return {
        players = playerNames,
        hands = hands,
        stock = deck,
        trumpCard = trumpCard,
        trumpSuit = trumpSuit,
        discard = {},
        table = {},
        attacker = attacker,
        defender = defender,
        defenderInitialHand = #hands[defender],
        phase = "attack",
        attackClosed = false,
        finished = false,
        round = 1,
        winners = {},
        durak = nil,
    }
end

function Engine.maxAttackCards(state)
    return math.min(Engine.MAX_ATTACK, tonumber(state.defenderInitialHand) or 0)
end

-- Return an index only when there is exactly one uncovered attack card.
-- This lets the UI select it automatically without guessing when several
-- attacks need to be defended.
function Engine.singleUncoveredIndex(tableCards)
    local found = nil
    local count = 0
    for index, entry in ipairs(tableCards or {}) do
        if not entry.defense then
            found = index
            count = count + 1
            if count > 1 then return nil end
        end
    end
    return count == 1 and found or nil
end

function Engine.canBeat(state, attackCard, defenseCard)
    local attackSuit, attackRank = Engine.cardInfo(attackCard)
    local defenseSuit, defenseRank = Engine.cardInfo(defenseCard)
    if not attackSuit or not defenseSuit then return false end

    if defenseSuit == attackSuit then
        return defenseRank > attackRank
    end
    return defenseSuit == state.trumpSuit and attackSuit ~= state.trumpSuit
end

function Engine.applyAction(state, actor, action, first, second)
    if type(state) ~= "table" or state.finished then return false, "Партия уже завершена" end
    actor = tonumber(actor)
    if not actor or actor < 1 or actor > #state.players then return false, "Неизвестный игрок" end
    action = tostring(action or ""):upper()

    if action == "ATTACK" then
        if state.attackClosed then return false, "Атака уже завершена" end
        if actor == state.defender then return false, "Защитник не может подкидывать" end
        local card = tonumber(first)
        if not HasCard(state.hands[actor], card) then return false, "Этой карты нет на руке" end
        local maxCards = Engine.maxAttackCards(state)
        if #state.table >= maxCards then return false, "Достигнут предел карт на столе" end

        if #state.table == 0 then
            if actor ~= state.attacker or state.phase ~= "attack" then
                return false, "Первую карту должен положить атакующий"
            end
        else
            if state.phase ~= "defense" then return false, "Сейчас нельзя подкидывать" end
            local rank = select(2, Engine.cardInfo(card))
            local rankOnTable = false
            for _, entry in ipairs(state.table) do
                local attackRank = select(2, Engine.cardInfo(entry.attack))
                local defenseRank = entry.defense and select(2, Engine.cardInfo(entry.defense)) or nil
                if rank == attackRank or rank == defenseRank then
                    rankOnTable = true
                    break
                end
            end
            if not rankOnTable then
                return false, "Подкинуть можно только карту достоинства, уже лежащего на столе"
            end
        end

        RemoveCard(state.hands[actor], card)
        state.table[#state.table + 1] = { attack = card, defense = nil, player = actor }
        state.phase = "defense"
        if #state.table >= maxCards then state.attackClosed = true end
        return true
    elseif action == "DEFEND" then
        if actor ~= state.defender then return false, "Защищаться может только выбранный игрок" end
        if state.phase ~= "defense" then return false, "Сейчас нельзя отбиваться" end
        local tableIndex, card = tonumber(first), tonumber(second)
        if not tableIndex or tableIndex < 1 or tableIndex > #state.table
            or tableIndex ~= math.floor(tableIndex) then
            return false, "Не выбрана карта атаки"
        end
        local entry = state.table[tableIndex]
        if entry.defense then return false, "Эта карта уже побита" end
        if not HasCard(state.hands[actor], card) then return false, "Этой карты нет на руке" end
        if not Engine.canBeat(state, entry.attack, card) then
            return false, "Эта карта не может побить атаку"
        end
        RemoveCard(state.hands[actor], card)
        entry.defense = card
        if state.attackClosed and AllCovered(state) then
            CompleteRound(state, false)
        end
        return true
    elseif action == "TAKE" then
        if actor ~= state.defender or state.phase ~= "defense" or #state.table == 0 then
            return false, "Сейчас нельзя брать карты"
        end
        CompleteRound(state, true)
        return true
    elseif action == "CLOSE" then
        if actor ~= state.attacker or state.phase ~= "defense" or #state.table == 0 then
            return false, "Завершить атаку может только атакующий"
        end
        if state.attackClosed then return false, "Атака уже завершена" end
        state.attackClosed = true
        if AllCovered(state) then CompleteRound(state, false) end
        return true
    end

    return false, "Неизвестное действие"
end

return Engine
