extends RefCounted
## Spell enum order; original art is never tinted.
const ROOT := "res://art/units/bosses/animation/"
const NAMES := ["aimed","convergence","ring","beam","sanctuary","blades","cross","walls"]
var cache: Dictionary = {}

func get_book(pattern: int) -> Texture2D:
	if pattern<0 or pattern>=NAMES.size():
		return null
	if not cache.has(pattern):
		var path: String = ROOT+"lord_grimoire_aura_"+NAMES[pattern]+".webp"
		var tex: Texture2D = null
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
			if tex!=null and tex.get_size()!=Vector2(1536,1152):
				push_warning("Invalid grimoire atlas: "+path)
				tex = null
		cache[pattern] = tex
	return cache[pattern] as Texture2D
