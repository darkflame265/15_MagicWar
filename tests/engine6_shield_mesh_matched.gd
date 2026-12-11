extends "res://tests/engine6_boss_overlay_matched.gd"
# Existing matched active phase harness, but both modes use the accepted
# native impact emitter. Only the immutable fill/rim geometry path changes.
func configure(enabled: bool) -> void:
	super.configure(false)
	BarrierCastFx.use_native_impact_commands=true
	BarrierCastFx.use_impact_meshes=enabled

func prepare_fixture_boss() -> void:
	a.field_boss._pattern_rng.seed=20261210
	a.field_boss.blades.rng.seed=20261211
