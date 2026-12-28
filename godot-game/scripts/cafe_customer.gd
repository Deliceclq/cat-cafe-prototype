extends RefCounted

const WALK_SPEED := 110.0
const TYPES := {
	"regular": {"label": "普通客人", "patience": 35.0, "stay": 9.0, "price": 1.0, "tip": .12, "color": "#93b9ad"},
	"cat_lover": {"label": "爱猫客人", "patience": 45.0, "stay": 12.0, "price": 1.05, "tip": .22, "color": "#d4a0ae"},
	"photo": {"label": "拍照客人", "patience": 30.0, "stay": 10.0, "price": 1.1, "tip": .18, "color": "#a7aed0"},
	"vip": {"label": "VIP 客人", "patience": 18.0, "stay": 11.0, "price": 1.45, "tip": .28, "color": "#d5b27e"}
}
const STATE_LABELS := {
	"entering": "进店看看", "waiting": "等待座位", "seating": "走向座位",
	"watching": "等猫咪过来", "interacting": "和猫咪玩", "consuming": "享用甜点",
	"checkout": "走向收银台", "paying": "正在结账", "leaving": "下次再来"
}

static func create(id: int, type: String, position: Vector2, menu: String) -> Dictionary:
	var definition: Dictionary = TYPES.get(type, TYPES["regular"])
	return {
		"id": id, "type": type, "name": definition["label"], "state": "entering",
		"position": position, "path": [], "facing": 1, "seat": -1, "cat_id": -1,
		"timer": 0.0, "age": 0.0, "waited": 0.0, "patience": definition["patience"],
		"menu": menu, "interaction_score": 0.0, "paid": false, "lost": false, "spend": 0,
		"history": ["entering"]
	}

static func change(customer: Dictionary, state: String, timer: float = 0.0) -> void:
	customer["state"] = state
	customer["timer"] = timer
	var history: Array = customer["history"]
	history.append(state)

static func move(customer: Dictionary, delta: float, speed: float = WALK_SPEED) -> bool:
	var route: Array = customer["path"]
	var remaining := speed * delta
	while not route.is_empty() and remaining > 0.0:
		var position: Vector2 = customer["position"]
		var target: Vector2 = route[0]
		var distance := position.distance_to(target)
		if absf(target.x - position.x) > .01:
			customer["facing"] = 1 if target.x > position.x else -1
		if distance <= remaining:
			customer["position"] = target
			route.pop_front()
			remaining -= distance
		else:
			customer["position"] = position.move_toward(target, remaining)
			remaining = 0.0
	return route.is_empty()
