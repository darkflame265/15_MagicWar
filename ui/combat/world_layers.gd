extends RefCounted
# Shared absolute CanvasItem Z bands. Native host mirrors these values.
# Ground packets must never share the actor canvas when native graves exist.
const RETAINED_FLOOR := -70
const FLOOR := -60
const GROUND_DETAILS := -50
const GRAVES := -40
const GROUND_MARKERS := -30
const GROUND_SKILLS := -20
const WARNINGS := -10
const ACTORS := 0
const NATIVE_ACTORS := 1
const AIR_EFFECTS := 20
const PROJECTILES := 30
const IMPACTS := 40
const UNIT_INFO := 50
const DAMAGE := 60

static func apply(item: CanvasItem, layer: int) -> void:
	item.z_as_relative=false
	item.z_index=layer
