extends RefCounted
## Each award belongs to a single cat. Old saves have no choices yet.

const CAFE := "擅长猫咖"
const DISPATCH := "擅长派遣"
const BREED := "擅长繁育"
const SKILLS := {CAFE: 3, DISPATCH: 5, BREED: 1}
const SPECIALTIES := {CAFE: 8, DISPATCH: 12, BREED: 3}
const TRAINED_ATTRACTION := 2

static func skill(cat: Dictionary, tag: String) -> int:
	if int(cat.get("bond", 0)) < 40 or not cat.get("traits", []).has(tag):
		return 0
	return SKILLS.get(tag, 0)

static func specialty(cat: Dictionary, tag: String) -> int:
	if int(cat.get("bond", 0)) < 100 or cat.get("specialty", "") != tag:
		return 0
	return SPECIALTIES.get(tag, 0)

static func trained(cat: Dictionary, tag: String) -> bool:
	return int(cat.get("bond", 0)) >= 80 and cat.get("trained_tag", "") == tag and cat.get("traits", []).has(tag)

static func rank_cap(store, cat: Dictionary) -> int:
	return mini(5, store.quality_rank(cat.quality) + 1)

static func trainable(store, cat: Dictionary) -> Array:
	if int(cat.get("bond", 0)) < 80 or cat.get("trained_tag", "") != "":
		return []
	var cap := rank_cap(store, cat)
	var tags: Array = cat.get("traits", [])
	var choices := tags.filter(func(tag): return int(cat.trait_ranks.get(tag, 1)) < cap)
	# Even a cat with every star capped can claim the attraction benefit.
	return tags if choices.is_empty() else choices

static func train(store, id: int, tag: String) -> bool:
	var cat: Dictionary = store.get_cat(id)
	if not trainable(store, cat).has(tag):
		return false
	var rank := int(cat.trait_ranks.get(tag, 1))
	if rank < rank_cap(store, cat):
		cat.trait_ranks[tag] = rank + 1
	cat.trained_tag = tag
	store.save_game()
	return true

static func specialize(store, id: int, tag: String) -> bool:
	var cat: Dictionary = store.get_cat(id)
	if int(cat.get("bond", 0)) < 100 or cat.get("specialty", "") != "" or not SPECIALTIES.has(tag):
		return false
	cat.specialty = tag
	store.save_game()
	return true
