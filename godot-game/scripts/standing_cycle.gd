extends RefCounted
## Both room sprites and portraits use one second of continuous motion.
const FPS := 8
const FRAMES := 8
const BLINK := 8
const PERIOD := 4.0

static func frame_at(seconds: float) -> int:
	var tick := floori(fposmod(seconds, PERIOD) * FPS)
	# A closed-eye version of pose zero replaces it once every four loops.
	return BLINK if tick == 3 * FRAMES else tick % FRAMES
