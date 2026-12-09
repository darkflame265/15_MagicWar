extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var drop := ArtifactDrop.new()
	var inventory := ArtifactInventory.new()
	var ok := inventory.offer("boss")
	drop.spawn(Vector2(200,300),10.0)
	ok = ok and not drop.can_interact(Vector2(200,300),11.0)
	ok = ok and drop.can_interact(Vector2(200,300),11.3)
	ok = ok and not drop.can_interact(Vector2(400,300),11.3)
	var reward := preload("res://ui/artifacts/artifact_reward.tscn").instantiate()
	root.add_child(reward)
	reward.open(inventory.pending)
	var original := inventory.pending.duplicate()
	reward.hide()
	reward.open(inventory.pending)
	ok = ok and reward.options == original and not inventory.offer("boss")
	ok = ok and inventory.choose(ArtifactInventory.Relic.CROWN)
	drop.collect(ArtifactInventory.Relic.CROWN,12.0)
	ok = ok and not drop.active and drop.absorbed_id == ArtifactInventory.Relic.CROWN
	ok = ok and inventory.pending.is_empty() and not inventory.offer("boss")
	drop.reset()
	ok = ok and drop.absorbed_id == -1
	reward.queue_free()
	print("PASS artifact reward lifecycle" if ok else "FAIL artifact reward lifecycle")
	quit(0 if ok else 1)
