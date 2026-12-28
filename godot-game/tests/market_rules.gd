extends RefCounted
const State := preload("res://scripts/game_state.gd")

static func run(check: Callable) -> void:
	var store := State.new()
	store.house_level = 10
	store.coins = 5500
	var initial := store.upcoming_market()
	check.call(initial.size() == 6 and store.market_unseen() and store.market_free()
		and store.market_cats.is_empty(), "Preparing market portraits never claims or opens the daily market")
	store.ensure_market()
	check.call(initial == store.market_cats, "The predicted art matches every actual daily listing")
	var first := store.market_cats[0]
	var preview := store.market_preview(first)
	var spread := float(State.CafeEconomy.ATTRACT_VARIANCE[first.tier])
	check.call(first.highlight == "今日推荐" and first.attraction_roll >= 1 + spread * .8 - .0001
		and first.trait_ranks[first.trait] == 2 and store.market_free(), "Fresh daily offers include an affordable high-roll pick")
	check.call(store.toggle_market_lock(first) and store.refresh_market(true) and store.coins == 5500
		and store.market_refreshes == 0 and not store.refresh_market(true), "One voluntary refresh per day costs nothing")
	store.load_game()
	check.call(store.market_lock() == first and store.market_cats.size() == 6 and not store.market_free(),
		"Reload preserves the full locked offer in one of six slots")
	for i in range(1, 11):
		var balance := store.coins
		check.call(store.refresh_market() and store.coins == balance - 100*i and store.market_lock() == first,
			"Paid refresh %d respects lock and price" % i)
		var featured := store.market_cats.back() as Dictionary
		if i % 5 == 0:
			check.call(featured.highlight == "精选保底" and featured.trait_ranks.values().count(5) >= 2
				and featured.attraction_roll >= 1.0 + .8 * State.CafeEconomy.ATTRACT_VARIANCE[featured.tier] - .0001,
				"Guaranteed double max-rank listing at paid refresh %d" % i)
	check.call(store.coins == 0 and not store.refresh_market(), "Stop after ten paid refreshes")
	store.tasks.market_stock_day = "2000-01-01"
	store.tasks.market_day = "2000-01-01"
	store.coins = first.price
	check.call(not store.buy_market_cat(store.market_cats.find(first)), "Stale detail cannot buy after midnight")
	var tomorrow := store.upcoming_market()
	check.call(tomorrow.size() == 6 and store.market_unseen() and store.market_refreshes == 10
		and store.market_lock().highlight == "今日推荐", "Preparing tomorrow's portraits never modifies a locked offer")
	store.ensure_market()
	check.call(tomorrow == store.market_cats, "The actual overnight batch has the predicted portraits")
	first.highlight = ""
	check.call(store.market_lock() == first and store.market_free() and store.market_cats.size() == 6
		and store.market_refreshes == 0 and store.market_cats.filter(func(c): return c.highlight == "今日推荐").size() == 1
		and store.market_cats.filter(func(c): return c.name == first.name).size() == 1,
		"Carry a unique lock overnight, feature one new cat and reset the counter")
	var index := store.market_cats.find(first)
	check.call(store.buy_market_cat(index) and store.market_lock().is_empty() and store.market_cats.size() == 5
		and store.coins == 0 and store.cats.back().trait_ranks == preview.trait_ranks
		and is_equal_approx(store.cats.back().attraction_roll, preview.attraction_roll),
		"Purchase grants exactly the locked cat and releases its slot")
	store.ensure_market()
	check.call(store.market_cats.size() == 5 and store.toggle_market_lock(store.market_cats[0])
		and store.toggle_market_lock(store.market_cats[1]) and store.market_lock() == store.market_cats[1]
		and store.toggle_market_lock(store.market_cats[1]) and store.market_lock().is_empty(),
		"Reopening doesn't refill purchases, a lock can be switched or released")
	store.free()
