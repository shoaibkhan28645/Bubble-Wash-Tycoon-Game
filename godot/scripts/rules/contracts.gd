class_name Contracts
extends RefCounted
## Fleet contracts (the web game's src/systems/contracts.ts): three big jobs at a time on the board, each a number of
## one task before its timer runs out, for cash or gems. A finished one waits on the board to be claimed; once claimed
## or run out, its slot gets a new contract a few minutes later. Pure functions over the game state, on wall-clock
## times (contracts keep running while away). A slot: {"kind", "goal", "progress", "endsAt", "cash", "gems"}.


## A kind of contract (contracts.json), or {}.
static func contract_def(kind: String) -> Dictionary:
	for def in Data.contracts.kinds:
		if def.id == kind:
			return def
	return {}


static func _empty_slot(ends_at: float) -> Dictionary:
	return {"kind": "", "goal": 0, "progress": 0, "endsAt": ends_at, "cash": 0, "gems": 0}


## Two significant figures, so rewards read nicely ($1,300, not $1,314).
static func round_nice(n: float) -> float:
	if n < 10.0:
		return maxf(1.0, roundf(n))
	var step := pow(10.0, floorf(log(n) / log(10.0)) - 1.0)
	return roundf(n / step) * step


## A new contract from those this lot can do and that aren't on the board already; {} if there's none.
static func deal_contract(state: GameState, now: float, rand: Callable) -> Dictionary:
	var on_board: Array = state.contracts.slots.map(func(slot: Dictionary) -> String: return slot.kind)
	var pool: Array = Data.contracts.kinds.filter(func(def: Dictionary) -> bool:
		return not on_board.has(def.id) and (not def.has("requires") or state.unlocked.has(def.requires)))
	var pick: float = rand.call()
	if pool.is_empty():
		return {}
	var def: Dictionary = pool[floori(pick * pool.size())]
	var built := maxi(0, state.unlocked.size() - 1)
	return {
		"kind": def.id,
		"goal": def.goal,
		"progress": 0,
		"endsAt": now + def.minutes * 60000.0,
		"cash": round_nice(def.goal * def.cash * pow(Data.contracts.cashGrowth, built)) if def.get("cash", 0) else 0,
		"gems": def.get("gems", 0),
	}


## Finished: waiting on the board to be claimed (it no longer runs out).
static func contract_done(contract: Dictionary) -> bool:
	return contract.kind != "" and contract.progress >= contract.goal


## Brings the board up to date: fills its slots, deals new contracts where a slot's wait is over, and clears ones whose
## time ran out unfinished. True if anything changed. Nothing until the board is built.
static func refresh_board(state: GameState, now: float, rand: Callable = randf) -> bool:
	if not state.unlocked.has("board"):
		return false
	var slots: Array = state.contracts.slots
	var changed := false
	# The Shop Owner rank adds a slot.
	while slots.size() < Data.contracts.slots + Career.rank_perk(state, "contractSlots"):
		slots.append(_empty_slot(0))
		changed = true
	for i in slots.size():
		var slot: Dictionary = slots[i]
		if slot.kind != "" and not contract_done(slot) and slot.endsAt <= now:
			slots[i] = _empty_slot(now + Data.contracts.refillMinutes * 60000.0)
			changed = true
		elif slot.kind == "" and slot.endsAt <= now:
			var next := deal_contract(state, now, rand)
			if not next.is_empty():
				slots[i] = next
				changed = true
	return changed


## Counts a finished task (e.g. "wash:suv") towards running contracts. Returns the slots this just finished.
static func count_task(state: GameState, task: String, now: float, amount := 1) -> Array[int]:
	var finished: Array[int] = []
	var slots: Array = state.contracts.slots
	for i in slots.size():
		var slot: Dictionary = slots[i]
		if slot.kind == "" or contract_done(slot) or slot.endsAt <= now or contract_def(slot.kind).get("task", "") != task:
			continue
		slot.progress = mini(int(slot.goal), int(slot.progress) + amount)
		if contract_done(slot):
			finished.append(i)
	return finished


## The once-a-day ad that doubles a contract's reward is still unused today.
static func can_double(state: GameState, today: String) -> bool:
	return state.contracts.doubledDate != today


## Takes a finished contract's reward (doubled by the day's ad), counts it for the town goals and leaves the slot
## waiting for a new one. Returns {"cash", "gems"}.
static func claim_contract(state: GameState, i: int, now: float, doubled := false, today := "") -> Dictionary:
	var slots: Array = state.contracts.slots
	if i < 0 or i >= slots.size() or not contract_done(slots[i]):
		return {"cash": 0, "gems": 0}
	var slot: Dictionary = slots[i]
	var times := 2 if doubled else 1
	# The Captain's Hat: contracts pay more.
	var reward := {"cash": roundf(slot.cash * times * Perks.boost_here(state, "contracts")), "gems": slot.gems * times}
	state.cash += reward.cash
	state.gems += reward.gems
	if doubled:
		state.contracts.doubledDate = today
	state.counts["contract"] = int(state.counts.get("contract", 0)) + 1
	slots[i] = _empty_slot(now + Data.contracts.refillMinutes * 60000.0)
	return reward


## Finished contracts waiting to be claimed (the board's badge).
static func ready_count(state: GameState) -> int:
	return state.contracts.slots.filter(contract_done).size()


## What a paid car counts for: its washes by type, fuel, snacks, combos, wax and detailing.
static func tasks_for(car_id: String, served: Array, stages: Array) -> Array[String]:
	var tasks: Array[String] = []
	if served.has("wash"):
		tasks.append_array(["wash", "wash:" + car_id])
	if served.has("fuel"):
		tasks.append("fuel")
	if served.has("snack"):
		tasks.append("snack")
	if served.size() > 1:
		tasks.append("combo")
	if stages.any(func(s: Dictionary) -> bool: return s.id == "wax"):
		tasks.append("wax")
	if stages.any(func(s: Dictionary) -> bool: return s.id == "detail"):
		tasks.append("detail")
	return tasks
