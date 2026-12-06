extends SceneTree

func _initialize() -> void:
	var feedback := CounterFeedback.new()
	assert(feedback.claim_cue(&"player_hit",1.0,CounterFeedback.PLAYER_HIT_INTERVAL))
	assert(not feedback.claim_cue(&"player_hit",1.05,CounterFeedback.PLAYER_HIT_INTERVAL))
	assert(feedback.claim_cue(&"player_hit",1.11,CounterFeedback.PLAYER_HIT_INTERVAL))
	assert(feedback.claim_cue(&"ambient",1.11,CounterFeedback.AMBIENT_INTERVAL))
	assert(not feedback.claim_cue(&"ambient",1.30,CounterFeedback.AMBIENT_INTERVAL))
	assert(feedback.claim_cue(&"ambient",1.37,CounterFeedback.AMBIENT_INTERVAL))
	assert(feedback.claim_cue(&"barrier",2.0,CounterFeedback.BARRIER_INTERVAL))
	assert(feedback.claim_cue(&"personal_shield",2.0,CounterFeedback.PERSONAL_SHIELD_INTERVAL))
	assert(not feedback.claim_cue(&"barrier",2.16,CounterFeedback.BARRIER_INTERVAL))
	assert(feedback.claim_cue(&"personal_shield",2.16,CounterFeedback.PERSONAL_SHIELD_INTERVAL))
	for player in [feedback._guard,feedback._impact,feedback._light,feedback._hurt,feedback._shield,feedback._weapon,feedback._iron_will,feedback._personal_shield,feedback._ambient]:
		player.free()
	feedback.free()
	print("COMBAT AUDIO COOLDOWNS PASS")
	quit()
