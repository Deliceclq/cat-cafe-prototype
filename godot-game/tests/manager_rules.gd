extends RefCounted
## Run via the acceptance runner, whose user:// points at a private folder.

const State = preload("res://scripts/game_state.gd")
const Manager = preload("res://scripts/manager_progress.gd")

class UnwritableStore extends State:
	func _save_now() -> bool:
		return false

static func _names(check: Callable) -> void:
	var store := State.new()
	store.reset_for_new_game()
	check.call(store.manager.name == "店长" and Manager.restore({"xp": 50}, 0).name == "店长"
		and Manager.restore(null, 25).name == "店长" and Manager.restore({"name": "　"}, 0).name == "店长",
		"New, legacy and missing manager names share the original title")
	var original := store.get_cat(2).duplicate(true)
	var slots := store.cafe_slots.duplicate()
	for value in ["", "  　", "\u200b", "一二三四五六七", "小\n猫"]:
		check.call(not store.rename_manager(value) and not store.rename_cat(2, value),
			"Reject blank, multiline and overlong names before saving")
	check.call(not store.rename_cat(99, "奶盖") and not store.rename_cat(2, "团子") and not store.rename_manager(" 店长 "),
		"Require a changed name and an existing target")
	store.manager.xp = 15
	store.competition = {"cat_id": 2, "cat_name": "团子", "finished": false}
	check.call(store.rename_manager("  小满  ") and store.rename_cat(2, "　奶油味小饼干　"),
		"Trim spaces and accept six Chinese characters")
	original.name = "奶油味小饼干"
	check.call(store.get_cat(2) == original and store.competition.cat_name == original.name
		and store.get_cat(1).name == "奶糖" and store.cafe_slots == slots and store.coins == 320,
		"Rename only the selected worker without changing its stats, shift or cost")
	var restored := State.new()
	check.call(restored.load_game() and restored.manager.name == "小满" and restored.manager_xp() == 15
		and restored.get_cat(2).name == original.name and restored.get_cat(2).attraction_roll == original.attraction_roll
		and restored.get_cat(2).traits == original.traits and restored.cafe_slots == slots,
		"Both names are saved immediately and keep progress and attraction after reload")
	store.reset_for_new_game()
	check.call(store.manager.name == "店长" and store.get_cat(2).name == "团子", "Reset restores starter names")
	restored.free()
	store.free()
	var unavailable := UnwritableStore.new()
	unavailable.reset_for_new_game()
	unavailable.competition = {"cat_id": 2, "cat_name": "团子", "finished": false}
	check.call(not unavailable.rename_manager("小满") and not unavailable.rename_cat(2, "奶盖")
		and unavailable.manager.name == "店长" and unavailable.get_cat(2).name == "团子"
		and unavailable.competition.cat_name == "团子", "An unsuccessful write keeps the original names")
	unavailable.free()

static func _house_steps(check: Callable) -> void:
	var store := State.new()
	store.reset_for_new_game()
	store.cafe_pending = 1
	check.call(store.feed(1) and store.feed(3) and store.collect_income() == 1
		and store.manager_xp() == 20 and store.manager.house_steps.is_empty(),
		"Two meals and the smallest first receipt start the cattery tour at level three")
	store.manager_record("decor")
	check.call(store.manager_xp() == 20 and store.manager.house_steps.is_empty(),
		"A locked room editor cannot award or consume its first-save bonus")
	store.set_guide(false)
	var awards := {"care": 15, "clean": 10, "clinic": 10, "decor": 20}
	for key in awards:
		var before := store.manager_xp()
		store.manager_record(key)
		store.manager_record(key)
		check.call(store.manager_xp() == before + awards[key] and store.manager.house_steps.count(key) == 1,
			"Cattery XP applies once even with the guide hidden: " + key)
	store.save_game()
	check.call(store.load_game() and not store.guide_active() and store.manager.house_steps.size() == 4
		and store.manager_xp() == 75 and store.manager_level() == 5 and not store.unlocked("dispatch"),
		"Saving the four cattery steps preserves level five and the skip preference")
	store.set_guide(true)
	for key in awards:
		store.manager_record(key)
	check.call(store.guide_active() and store.manager_xp() == 75,
		"Reopening the guide after reload cannot repay cattery XP")
	store.manager_record("birth")
	store.manager_record("shift")
	check.call(store.manager_xp() == 100 and store.manager_level() == 6 and store.unlocked("dispatch"),
		"First birth and assignment unlock dispatch without a second receipt or random task")
	var previous := {"guide": false, "xp": 65, "birth": 1, "shift": 1}
	var migrated := Manager.restore(previous, 0)
	check.call(migrated.house_steps.is_empty() and migrated.xp == 65 and not migrated.guide,
		"A level-five save from before the tour keeps its XP and guide preference")
	previous.house_steps = ["care", "unknown", "clean", "care"]
	migrated = Manager.restore(previous, 0)
	check.call(migrated.house_steps.size() == 2 and migrated.house_steps.has("care")
		and migrated.house_steps.has("clean") and migrated.xp == 65,
		"Restore filters unknown and duplicate cattery steps without granting any XP")
	store.reset_for_new_game()
	check.call(store.manager.house_steps.is_empty(), "Starting over clears cattery progress")
	store.free()

static func run(check: Callable) -> void:
	_names(check)
	_house_steps(check)
	var store := State.new()
	store.manager = Manager.fresh()
	store.cats.assign([
		store.make_cat(1, "奶糖", "英短", "普通", 1, "好喂养"),
		store.make_cat(2, "团子", "布偶", "良好", 2, "擅长猫咖"),
		store.make_cat(3, "橘宝", "橘猫", "普通", 1, "亲人")
	])
	check.call(store.put_at_cafe(2, 0, false) and store.manager_xp() == 0 and store.manager_level() == 1
		and store.guide_active() and store.manager.shift == 0, "The starter shift grants no experience")
	for key in ["cats", "shop", "shift", "income", "care", "clinic", "clean", "house", "cafe", "bag", "report"]:
		check.call(store.unlocked(key), "Starter feature available: " + key)
	for key in Manager.UNLOCKS:
		var level := Manager.required(key)
		store.manager.xp = Manager.threshold(level) - 1
		check.call(not store.unlocked(key), "One XP below unlock: " + key)
		store.manager.xp += 1
		check.call(store.unlocked(key) and store.manager_level() == level, "Unlock at the threshold: " + key)
	store.manager = Manager.fresh()
	check.call(not store.feed(99) and store.feed(1) and store.feed(1) and store.manager_xp() == 5
		and store.manager.feed == ["1"] and not store.unlocked("breed"), "Count distinct cats, not meal taps")
	check.call(store.feed(3) and store.manager_xp() == 10 and store.unlocked("breed"),
		"Feeding both first parents unlocks breeding")
	store.set_guide(false)
	check.call(not store.guide_active() and not store.unlocked("task"), "Skipping the guide does not bypass levels")
	store.cafe_pending = 19
	check.call(store.collect_income() == 19 and store.collect_income() == 0 and store.manager_xp() == 20
		and store.unlocked("task"), "The first nonzero receipt grants its bonus once")
	var restored := State.new()
	check.call(restored.load_game() and restored.manager == store.manager and not restored.guide_active(),
		"New save restores its progress, guide preference and experience remainder")
	restored.cafe_pending = 21
	check.call(restored.collect_income() == 21 and restored.manager.collect == 40 and restored.manager_xp() == 22,
		"Split receipts carry their remainder across restarts")
	check.call(restored.start_breeding(1, 3), "First pair can start at the required level")
	restored.breeding.finish = 0
	check.call(restored.process_breeding() and restored.manager_xp() == 22 and restored.reveal_birth()
		and not restored.reveal_birth() and restored.manager_xp() == 37, "Award birth XP only on the first reveal")
	check.call(restored.put_at_cafe(1, 1) and not restored.put_at_cafe(1, 1) and restored.put_at_cafe(3, 2)
		and restored.manager.shift == 2 and restored.manager_xp() == 47, "Only the first manual assignment pays")
	check.call(restored.feed(2) and restored.feed(restored.last_kitten_id) and restored.manager_xp() == 52,
		"Only the first three distinct fed cats earn starter credit")
	for cat in restored.cats:
		cat.mood = 40
	restored.play_all()
	check.call(restored.manager.play == 4 and restored.manager_xp() == 62,
		"Batch play respects the same first-two reward limit")
	check.call(restored.start_dispatch_team([1, 2], 0) and restored.start_dispatch(3, 1),
		"Form two independent dispatch teams")
	for job in restored.dispatches:
		job.finish = 0
	check.call(restored.process_dispatches() > 0 and restored.process_dispatches() == 0 and restored.manager_xp() == 72,
		"Credit each completed team once regardless of size")
	restored.add_event("回信", "测试")
	var event_id := int(restored.events.front().id)
	check.call(restored.resolve_event(event_id) and not restored.resolve_event(event_id) and restored.manager_xp() == 77,
		"An event cannot be credited twice")
	restored.manager_record("task", 1)
	restored.manager_record("task", 3)
	for i in 3:
		restored.manager_record("birth")
	check.call(restored.manager_xp() == 131 and restored.reputation == 0,
		"Daily, weekly and repeat birth credit do not directly change reputation")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(State.SAVE_PATH))
	data.erase("manager")
	var file := FileAccess.open(State.SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	check.call(restored.load_game() and restored.manager.legacy and restored.manager_level() == 10
		and not restored.guide_active() and restored.unlocked("adoption") and restored.cats.size() == 4,
		"Existing saves retain all features, cats and no startup guide")
	restored.save_game()
	check.call(store.load_game() and store.manager.legacy and store.manager_level() == 10 and store.reputation == 0,
		"Persist legacy access without granting reputation")
	store.manager = Manager.restore(null, 300)
	check.call(store.manager_level() == 13 and Manager.threshold(14) == store.manager_xp() + 200,
		"Legacy levels above ten remain available and continue to gain XP")
	store.manager = Manager.fresh()
	store.cats.resize(1)
	check.call(store.sell_cat(1) == 0 and store.cats.size() == 1,
		"The last earner cannot leave before the market opens")
	store.manager.xp = Manager.threshold(Manager.required("market"))
	check.call(store.sell_cat(1) > 0, "The starter sale restriction ends at the market unlock")
	# Delete only the isolated test snapshot before restoring the starter state.
	store.save_game()
	check.call(FileAccess.file_exists(State.SAVE_PATH), "Save probe writes a local snapshot")
	check.call(store.delete_save(), "Delete-save removes an existing local snapshot")
	check.call(not FileAccess.file_exists(State.SAVE_PATH), "Deleted snapshot is no longer readable")
	store.reset_for_new_game()
	check.call(store.coins == 320 and store.cats.size() == 3 and store.manager_level() == 1
		and store.guide_active() and store.cafe_slots[0] == 2,
		"Reset restores the three starter cats, coins and first-run guide")
	check.call(not store.delete_save(), "Deleting again reports that no snapshot exists")
	restored.free()
	store.free()
