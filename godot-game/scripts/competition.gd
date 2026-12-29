extends RefCounted
## Daily three-round cat competition. One cat enters and each round is shown.
const DAILY_ATTEMPTS := 3
const ROUNDS := ["八强", "四强", "决赛"]

static func today() -> String:
	return Time.get_date_string_from_system()

static func ensure_day(store) -> void:
	if String(store.competition_date) != today():
		store.competition_date = today()
		store.competition_uses = 0
		store.competition = {}

static func remaining(store) -> int:
	ensure_day(store)
	return maxi(0, DAILY_ATTEMPTS - int(store.competition_uses))

static func start(store, cat_id: int) -> bool:
	ensure_day(store)
	if remaining(store) <= 0 or not store.competition.is_empty():
		return false
	var cat: Dictionary = store.get_cat(cat_id)
	if cat.is_empty() or bool(cat.get("sick", false)) or bool(cat.get("treatment", false)):
		return false
	store.competition_uses += 1
	var rounds: Array[Dictionary] = []
	for i in 3:
		rounds.append({"name": ROUNDS[i], "opponent": "挑战者 %d" % (i + 1), "opponent_score": 92 + store.house_level * 5 + i * 10})
	store.competition = {"cat_id": cat_id, "cat_name": String(cat.get("name", "我的猫")), "player_score": store.competition_score(cat), "round": 0, "wins": 0, "beaten": 0, "eliminated": "", "finished": false, "bracket": rounds, "matches": []}
	store.save_game()
	return true

static func play_round(store) -> Dictionary:
	if store.competition.is_empty() or bool(store.competition.get("finished", false)):
		return {}
	var c: Dictionary = store.competition
	var index := int(c.get("round", 0))
	var raw_bracket: Variant = c.get("bracket", [])
	if not raw_bracket is Array or index < 0 or index >= raw_bracket.size():
		# A partially written old save must leave the panel usable. The caller
		# can start a fresh run instead of indexing an invalid round.
		return {}
	var raw_opponent: Variant = raw_bracket[index]
	if not raw_opponent is Dictionary:
		return {}
	var opponent: Dictionary = raw_opponent
	var player_score := int(c.get("player_score", 0)) + index * 3
	var opponent_score := int(opponent.get("opponent_score", 92))
	var won := player_score >= opponent_score
	var result := {"round": index, "round_name": String(opponent.get("name", ROUNDS[index])), "opponent": String(opponent.get("opponent", "挑战者")), "player_score": player_score, "opponent_score": opponent_score, "won": won}
	c.matches.append(result)
	if won:
		c.wins = int(c.get("wins", 0)) + 1
		c.beaten = c.wins
		if index >= 2:
			c.finished = true
			c.eliminated = "冠军"
		else:
			c.round = index + 1
	else:
		c.finished = true
		c.eliminated = ROUNDS[index]
	var reward := 0
	if bool(c.get("finished", false)):
		var placement := 1 if c.eliminated == "冠军" else (2 if c.wins == 2 else (4 if c.wins == 1 else 8))
		reward = 150 + store.house_level * 50 + int(c.beaten) * 100
		store.coins += reward
		c.reward = reward
		store.competition_history.push_front({"date": store.competition_date, "cat_name": c.cat_name, "wins": c.wins, "beaten": c.beaten, "placement": placement, "eliminated": c.eliminated, "reward": reward, "matches": c.matches.duplicate(true)})
	store.competition = c
	store.save_game()
	result.reward = reward
	result.wins = c.wins
	result.beaten = c.beaten
	result.finished = c.finished
	return result

static func round_name(index: int) -> String:
	return ROUNDS[clampi(index, 0, ROUNDS.size() - 1)]
