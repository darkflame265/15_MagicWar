extends RefCounted
# Stable spell enum palette, independent of phase.
const COLORS := [Color("#328aff"),Color("#ff173c"),Color("#ff831c"),Color("#ffd34d"),Color("#a044f5"),Color("#bbcddc"),Color("#fff4dc"),Color("#13d9b1")]
static func color_for(id: int) -> Color:
	return COLORS[id] if id>=0 and id<COLORS.size() else Color("#ffd18a")