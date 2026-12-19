@tool
extends RefCounted
const Castle=preload("res://battlefield/content/castle.gd")
const Layout=preload("res://battlefield/content/layout.gd")
var path:=""
var key:=""
var data:Dictionary
var baseline:Dictionary
var digest:=""
var undo:Array[Dictionary]=[]
var redo:Array[Dictionary]=[]

func dirty()->bool:return data!=baseline

func open(id:String)->String:
	var file:String=Castle.PATH if id=="castle" else Layout.MAPS[id][0]
	var value:Variant
	var stamp:=""
	if FileAccess.file_exists(file):
		stamp=FileAccess.get_sha256(file)
		value=JSON.parse_string(FileAccess.get_file_as_string(file))
		Layout.expand(id,value)
	elif id in ["castle","road","guild"]:return "필수 파일 없음 · "+file
	else:value=Layout.seed(id)
	if id=="castle" and value is Dictionary and value.get("layouts",{}) is Dictionary:
		var layouts:Dictionary=value.get_or_add("layouts",{})
		for stage in Castle.BOUNDS:
			if not layouts.has(stage):layouts[stage]=Layout.seed(stage)
	if id in Layout.EXPEDITION and value is Dictionary:
		value.get_or_add("squads",[])
		value.get_or_add("combat",true)
	var issue:=validate(id,value)
	if issue!="":return file+" · "+issue
	key=id
	path=file
	digest=stamp
	data=value
	baseline=data.duplicate(true)
	undo.clear()
	redo.clear()
	return ""

func validate(id:String,value:Variant)->String:
	if id!="castle":
		var catalog:Variant=JSON.parse_string(FileAccess.get_file_as_string(Castle.PATH))
		var err:=Castle.validate(catalog)
		if err!="":return err
		return Layout.validate(id,value,{},catalog.units)
	var issue:=Castle.validate(value)
	if issue!="":return issue
	if not value.layouts is Dictionary:return "성 배치 형식 오류"
	for stage in Castle.BOUNDS:
		issue=Layout.validate(stage,value.layouts[stage],{})
		if issue!="":return stage+" · "+issue
	for stage in Layout.EXPEDITION:
		var file:String=Layout.MAPS[stage][0]
		if not FileAccess.file_exists(file):continue
		var other:Variant=JSON.parse_string(FileAccess.get_file_as_string(file))
		if not other is Dictionary:return file+" · 형식 오류"
		issue=Castle.validate_groups(other.get("squads",[]),value.units,Layout.SIZE,stage)
		if issue!="":return issue
	return ""

func remember():
	undo.append(data.duplicate(true))
	if undo.size()>70:undo.pop_front()
	redo.clear()

func travel(back:bool):
	var src:=undo if back else redo
	var dst:=redo if back else undo
	if src.is_empty():return
	dst.append(data)
	data=src.pop_back()

func save()->String:
	if not dirty():return "변경 없음"
	var problem:=validate(key,data)
	if problem!="":return problem
	var file:=ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(file)!=(digest!="") or (digest!="" and FileAccess.get_sha256(file)!=digest):
		return "외부 수정 감지 · 저장 중단. 다른 변경을 확인한 뒤 다시 읽으세요"
	var temp:=file+"."+str(OS.get_process_id())+".tmp"
	var f:=FileAccess.open(temp,FileAccess.WRITE)
	if f==null:return "임시 파일 생성 실패"
	var output:=data.duplicate(true)
	if key=="castle":
		for stage in Castle.BOUNDS:
			if output.layouts[stage]==Layout.seed(stage):output.layouts.erase(stage)
		if output.layouts.is_empty():output.erase("layouts")
	var contents:=JSON.stringify(output,"  ",false,true)+"\n"
	f.store_string(contents)
	f.close()
	if FileAccess.get_file_as_string(temp)!=contents:return "쓰기 확인 실패"
	if digest!="":
		var dir:=ProjectSettings.globalize_path("res://performance_reports/content_backups/")
		if DirAccess.make_dir_recursive_absolute(dir)!=OK:return "백업 폴더 생성 실패"
		var backup:=dir+file.get_file()+"."+digest+".bak"
		if not FileAccess.file_exists(backup) and DirAccess.copy_absolute(file,backup)!=OK:return "백업 실패"
		if FileAccess.get_sha256(backup)!=digest or FileAccess.get_sha256(file)!=digest:return "저장 중 원본 변경"
	elif FileAccess.file_exists(file):return "외부 파일 생성 감지"
	if DirAccess.rename_absolute(temp,file)!=OK:return "교체 실패 · 원본 잠금 확인"
	digest=FileAccess.get_sha256(file)
	baseline=data.duplicate(true)
	return "저장 완료 · "+path
