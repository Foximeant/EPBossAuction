EPBossAuction = {}
dofile("EPBossAuction_Durak/durak_engine.lua")

local E = EPBossAuction.DurakEngine
local function check(condition, message)
    if not condition then error("FAILED: "..message, 2) end
end
local function hasCard(hand, card)
    for _, value in ipairs(hand) do if value == card then return true end end
    return false
end

local function fresh()
    local state = {
        players = { "Attacker", "Defender", "Third" },
        hands = {
            { E.cardId(1, 6), E.cardId(2, 7), E.cardId(3, 8) },
            { E.cardId(1, 7), E.cardId(2, 8), E.cardId(4, 6) },
            { E.cardId(3, 6), E.cardId(2, 10), E.cardId(4, 7) },
        },
        stock = {},
        trumpCard = E.cardId(4, 14),
        trumpSuit = 4,
        discard = {},
        table = {},
        attacker = 1,
        defender = 2,
        defenderInitialHand = 3,
        phase = "attack",
        attackClosed = false,
        finished = false,
        round = 1,
        winners = {},
    }
    return state
end

math.randomseed(12345)
local state, err = E.newGame({ "A", "B" })
check(state ~= nil, "two-player game starts")
check(#state.hands[1] == 6 and #state.hands[2] == 6, "six cards are dealt to each player")
check(#state.stock == 24, "two-player stock contains 24 cards")
check(state.trumpCard == state.stock[1], "trump is the bottom card of the stock")
check(state.trumpSuit == select(1, E.cardInfo(state.trumpCard)), "trump suit is exposed")
check(E.cardRankLabel(E.cardId(1, 6)) == "6", "rank label does not depend on font suit glyphs")
check(E.cardRankLabel(E.cardId(2, 10)) == "10", "two-digit rank label is preserved")
check(state.attacker >= 1 and state.attacker <= 2, "first attacker is selected")
local lowestTrump, lowestPlayer = nil, nil
for player = 1, #state.players do
    for _, card in ipairs(state.hands[player]) do
        local suit, rank = E.cardInfo(card)
        if suit == state.trumpSuit and (not lowestTrump or rank < lowestTrump) then
            lowestTrump, lowestPlayer = rank, player
        end
    end
end
if lowestPlayer then
    check(state.attacker == lowestPlayer, "player with the lowest trump opens")
end

state, err = E.newGame({ "A" })
check(state == nil and err ~= nil, "one-player game is rejected")
state, err = E.newGame({ "A", "B", "C", "D", "E", "F" })
check(state == nil and err ~= nil, "more than five players is rejected")

-- Same-suit defence and successful attack closure.
state = fresh()
check(E.applyAction(state, 1, "ATTACK", E.cardId(1, 6)), "attacker lays first card")
check(state.phase == "defense" and #state.table == 1, "first attack opens defence")
check(E.applyAction(state, 2, "DEFEND", 1, E.cardId(1, 7)), "higher card of same suit beats attack")
check(state.table[1].defense == E.cardId(1, 7), "cover is stored on the table")
check(E.applyAction(state, 1, "CLOSE"), "attacker closes the attack")
check(#state.table == 0 and #state.discard == 2, "successful defence moves both cards to discard")
check(state.attacker == 2 and state.defender == 3, "defender becomes next attacker after a successful defence")

-- Trump beats a non-trump card, but an ordinary card cannot beat trump.
state = fresh()
check(E.applyAction(state, 1, "ATTACK", E.cardId(3, 8)), "second round attack starts")
check(not E.canBeat(state, E.cardId(3, 8), E.cardId(2, 14)), "non-trump cannot beat a non-trump of another suit")
check(E.canBeat(state, E.cardId(3, 8), E.cardId(4, 6)), "trump beats a non-trump")
check(E.canBeat({ trumpSuit = 1 }, E.cardId(3, 8), E.cardId(1, 6)),
    "six of hearts beats eight of clubs when hearts are trump")
check(E.canBeat({ trumpSuit = 1 }, E.cardId(2, 14), E.cardId(1, 6)),
    "low trump beats a high card of another suit")
check(E.canBeat(state, E.cardId(4, 6), E.cardId(4, 14)), "higher trump beats lower trump")
check(not E.canBeat(state, E.cardId(4, 14), E.cardId(1, 14)), "non-trump cannot beat trump")

-- Full defender action: the low trump from the reported screenshot is legal.
state = fresh()
state.trumpSuit = 1
state.hands[2] = { E.cardId(1, 6) }
check(E.applyAction(state, 1, "ATTACK", E.cardId(3, 8)),
    "attacker lays eight of clubs against hearts as trump")
check(E.applyAction(state, 2, "DEFEND", 1, E.cardId(1, 6)),
    "six of hearts is accepted as a trump defence against eight of clubs")
check(state.table[1].defense == E.cardId(1, 6),
    "low heart is recorded as a successful defence")

for trumpSuit = 1, 4 do
    for attackSuit = 1, 4 do
        if attackSuit ~= trumpSuit then
            for attackRank = 6, 14 do
                for trumpRank = 6, 14 do
                    check(E.canBeat({ trumpSuit = trumpSuit },
                        E.cardId(attackSuit, attackRank), E.cardId(trumpSuit, trumpRank)),
                        "any trump beats every non-trump, independent of rank")
                end
            end
        end
    end
end
check(E.singleUncoveredIndex({ {attack=1,defense=nil} }) == 1,
    "single uncovered attack is selected automatically")
check(E.singleUncoveredIndex({ {attack=1,defense=nil}, {attack=2,defense=3} }) == 1,
    "one uncovered attack is selected even if other attacks are already covered")
check(E.singleUncoveredIndex({ {attack=1,defense=nil}, {attack=2,defense=nil} }) == nil,
    "multiple uncovered attacks require a manual selection")
check(E.singleUncoveredIndex({ {attack=1,defense=2} }) == nil,
    "no card is selected when all attacks are covered")

-- A card may be thrown in only when its rank is already on the table.
state = fresh()
check(E.applyAction(state, 1, "ATTACK", E.cardId(1, 6)), "first attack card")
check(not E.applyAction(state, 3, "ATTACK", E.cardId(2, 10)), "unmatched rank cannot be thrown in")
check(E.applyAction(state, 3, "ATTACK", E.cardId(3, 6)), "another player may throw in matching rank")
check(#state.table == 2, "matching throw-in is added")

-- The defender cannot take an attack card back from their own hand or defend with an invalid card.
state = fresh()
check(E.applyAction(state, 1, "ATTACK", E.cardId(1, 6)), "attack before invalid defence")
check(not E.applyAction(state, 2, "DEFEND", 1, E.cardId(2, 8)), "wrong-suit non-trump does not beat attack")
check(not E.applyAction(state, 3, "TAKE"), "a player other than the defender cannot pick up")

-- Taking collects attack and defence cards, then the next player after defender attacks.
state = fresh()
check(E.applyAction(state, 1, "ATTACK", E.cardId(1, 6)), "attack before take")
check(E.applyAction(state, 2, "DEFEND", 1, E.cardId(1, 7)), "cover before take")
check(E.applyAction(state, 2, "TAKE"), "defender takes the table")
check(#state.table == 0, "table is cleared after take")
check(#state.hands[2] == 4, "taken attack and played defence return to defender's hand")
check(state.attacker == 3 and state.defender == 1, "player after defender attacks after a take")

-- A capped attack closes automatically when the defender had only one card.
state = fresh()
state.defenderInitialHand = 1
check(E.applyAction(state, 1, "ATTACK", E.cardId(1, 6)), "first card against one-card defender")
check(state.attackClosed, "attack closes automatically at defender hand limit")
check(not E.applyAction(state, 3, "ATTACK", E.cardId(4, 7)), "no additional card may be thrown after the cap")

-- The exposed trump is drawn last, after all other stock cards.
state = fresh()
state.stock = { E.cardId(4, 6), E.cardId(2, 9) }
state.trumpCard = state.stock[1]
state.trumpSuit = 4
state.hands = {
    { E.cardId(1, 6), E.cardId(1, 7), E.cardId(1, 8), E.cardId(1, 9), E.cardId(1, 10) },
    { E.cardId(2, 6), E.cardId(2, 7), E.cardId(2, 8), E.cardId(2, 10), E.cardId(2, 11) },
    { E.cardId(3, 6), E.cardId(3, 7), E.cardId(3, 8), E.cardId(3, 10), E.cardId(3, 11) },
}
state.defenderInitialHand = 5
check(E.applyAction(state, 1, "ATTACK", E.cardId(1, 6)), "attack in refill scenario")
check(E.applyAction(state, 1, "CLOSE"), "close with uncovered card is accepted")
check(E.applyAction(state, 2, "TAKE"), "defender takes the un-beaten attack")
check(#state.stock == 0, "stock emptied after refill")
check(#state.hands[1] == 6 and hasCard(state.hands[1], E.cardId(4, 6)), "attacker draws the last trump only after the other stock card")

print("EPBossAuction Durak engine tests passed.")
