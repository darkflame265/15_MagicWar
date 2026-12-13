extends RefCounted
## Spell enum order; slot 4 reuses the original purple sanctuary atlas for Astral Trinity.
const ROOT := "res://art/units/bosses/animation/"
const NAMES := ["aimed","convergence","ring","beam","sanctuary","blades","cross","walls"]
var cache: Dictionary = {}
# Per-boss ownership: no global startup preload or cross-map permanent cache.
var cold_load_count := 0
var cold_load_usec := 0
var cold_load_max_usec := 0

func prepare_all() -> void:
	for pattern in NAMES.size():
		get_book(pattern)

func get_book(pattern: int) -> Texture2D:
	if pattern<0 or pattern>=NAMES.size():
		return null
	if not cache.has(pattern):
		var started := Time.get_ticks_usec()
		var path: String = ROOT+"lord_grimoire_aura_"+NAMES[pattern]+".webp"
		var tex: Texture2D = null
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
			if tex!=null and tex.get_size()!=Vector2(1536,1152):
				push_warning("Invalid grimoire atlas: "+path)
				tex = null
		cache[pattern] = tex
		var elapsed := Time.get_ticks_usec()-started
		cold_load_count+=1
		cold_load_usec+=elapsed
		cold_load_max_usec=maxi(cold_load_max_usec,elapsed)
	return cache[pattern] as Texture2D
