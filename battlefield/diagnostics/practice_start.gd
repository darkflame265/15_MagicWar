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
	for role: int in counts:
		var group:=BattalionBattle.SurvivorSquad.new()
		group.role=role as BattalionBattle.Role
		group.undead=true
		group.rank=0
		group.health.resize(counts[role])
		group.health.fill(BattalionBattle.role_health(group.role))
		roster.append(group)
	return {"roster":roster,"souls":15+maxi(0,Route.ordinal(location)-1)*25}
