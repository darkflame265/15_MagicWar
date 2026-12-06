extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func _run() -> void:
	var houses := VillageA.mask_shapes(VillageA.BUILDING_COLLISION, VillageA.BUILDING_CELL, 3, 3)
	var extra := VillageA.mask_shapes(VillageA.EXTRA_BUILDING_COLLISION, VillageA.BUILDING_CELL, 3, 3)
	check(VillageA.BUILDINGS.get_size()==Vector2(3072,1024) and VillageA.EXTRA_BUILDINGS.get_size()==Vector2(3072,1024),"both building atlases use 1024px cells")
	check(VillageA.BUILDING_COLLISION.get_size()==VillageA.BUILDINGS.get_size() and VillageA.EXTRA_BUILDING_COLLISION.get_size()==VillageA.EXTRA_BUILDINGS.get_size(),"building masks match actual art")
	houses.append_array(extra)
	var props := VillageA.mask_shapes(VillageA.PROP_COLLISION, 256, 4, 8)
	check(houses.size() == 6 and props.size() == 8, "fourteen source mask cells")
	for i in houses.size() + props.size():
		var polygon: PackedVector2Array = houses[i] if i < houses.size() else props[i - houses.size()]
		var valid := polygon.size() >= 3 and polygon.size() <= 10
		for point in polygon:
			valid = valid and point.x >= 0.0 and point.x <= 1.0 and point.y >= 0.0 and point.y <= 1.0
		check(valid, "normalized compact mask polygon %d" % i)
	var item := [Vector2(325,270),0,Vector2(250,225),true]
	var base := VillageA.prop_footprint(item)
	var bigger := [Vector2(500,500),0,Vector2(500,450),true]
	var resized := VillageA.prop_footprint(bigger)
	var b1 := VillageA.prop_rect(item)
	var b2 := VillageA.prop_rect(bigger)
	var scaled := base.size() == resized.size()
	for i in base.size():
		scaled = scaled and (b1.position + (resized[i]-b2.position)*0.5).is_equal_approx(base[i])
	check(scaled, "same mask scales and translates with sprite")
	var image := Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(12,35,24,18),Color.WHITE)
	var shape := VillageA.mask_shapes(ImageTexture.create_from_image(image),64,1,1)[0]
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(32,20,18,22),Color.WHITE)
	var edited := VillageA.mask_shapes(ImageTexture.create_from_image(image),64,1,1)[0]
	check(shape != edited and shape.size() >= 3 and edited.size() >= 3, "edited mask recomputes polygon automatically")
	var cover := FormationCover.new(BarrierSystem.new(),false,false,false,true)
	cover.add_footprint(base)
	var expanded := Geometry2D.offset_polygon(base,FormationCover.BODY_CLEARANCE,Geometry2D.JOIN_ROUND)
	check(expanded.size() == 1 and expanded[0].size() >= base.size(), "debug movement clearance outline")
	print("COLLISION MASK TEST FAILURES: ", failures)
	quit(1 if failures else 0)
