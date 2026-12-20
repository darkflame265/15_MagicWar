extends RefCounted
# Test-only checkpoint data. No AI, map factory, render, combat or reward
# switches live here. The existing synthetic recruit counts are preserved.
const Route=preload("res://battlefield/campaign_route.gd")
const LOC=DevelopmentMapMenu.Location

static func build(location: int) -> Dictionary:
	var counts: Dictionary[int,int]={}
	var roster: Array[BattalionBattle.SurvivorSquad]=[]
	if Route.ordinal(location)<=0:return {"roster":roster,"souls":0}
	counts[BattalionBattle.Role.SKELETON]=5 if location==LOC.VILLAGE_ENTRANCE else (10 if location==LOC.VILLAGE_A else 38)
	if location!=LOC.VILLAGE_ENTRANCE:counts[BattalionBattle.Role.RANGED]=2
	for row in [[LOC.LORD_GATE,LordGate.formation("approach")],[LOC.LORD_COURTYARD,LordGate.formation("courtyard")],[LOC.LORD_HALL,LordGate.formation("hall")]]:
		if Route.ordinal(location)<=Route.ordinal(row[0]):continue
		for group: Array in row[1]:
			var role:=BattalionBattle.recruited_role(group[0])
			counts[role]=counts.get(role,0)+group[2]
	# Prior authored enemy squads use the same synthetic recruitment rule.
	for id in Route.PROTOTYPE.KEYS:
		if Route.ordinal(location)<=Route.ordinal(id):continue
		var key:String=Route.PROTOTYPE.KEYS[id]
		var path:String=Route.PROTOTYPE.Layout.MAPS[key][0]
		if not FileAccess.file_exists(path):continue
		var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
		if not data is Dictionary or not data.get("combat",true) or not data.has("squads"):continue
		var units:Dictionary=Route.PROTOTYPE.Layout.Castle.current().units
		if Route.PROTOTYPE.Layout.Castle.validate_groups(data.squads,units,Route.PROTOTYPE.BOUNDS.size,key)!="":continue
		for squad in data.squads:
			var role:=BattalionBattle.recruited_role(BattalionBattle.Role[units[squad.unit].role])
			counts[role]=counts.get(role,0)+int(squad.count)
	for role: int in counts:
		# Use the same per-party limits as recruitment, not one oversized
		# squad of every priest or knight from all earlier stages.
		var limit:int={BattalionBattle.Role.KNIGHT:1,BattalionBattle.Role.CLERIC:3,BattalionBattle.Role.SHIELD:10}.get(role,maxi(1,counts[role]))
		for first in range(0,counts[role],limit):
			var group:=BattalionBattle.SurvivorSquad.new()
			group.role=role as BattalionBattle.Role
			group.undead=true
			group.rank=0
			group.health.resize(mini(limit,counts[role]-first))
			group.health.fill(BattalionBattle.role_health(group.role))
			roster.append(group)
	return {"roster":roster,"souls":15+maxi(0,Route.ordinal(location)-1)*25}
