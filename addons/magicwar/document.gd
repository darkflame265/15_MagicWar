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
	var value:Variant={"parts":[]}
	var stamp:=""
	if FileAccess.file_exists(file):
		stamp=FileAccess.get_sha256(file)
		value=JSON.parse_string(FileAccess.get_file_as_string(file))
		var problem:=Castle.validate(value) if id=="castle" else Layout.validate(id,value,{})
		if problem!="":return file+" · "+problem
	elif id in ["castle","road","guild"]:return "필수 파일 없음 · "+file
	key=id
	path=file
	digest=stamp
	data=value
	baseline=data.duplicate(true)
	undo.clear()
	redo.clear()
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
	var problem:=Castle.validate(data) if key=="castle" else Layout.validate(key,data,{})
	if problem!="":return problem
	var file:=ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(file)!=(digest!="") or (digest!="" and FileAccess.get_sha256(file)!=digest):
		return "외부 수정 감지 · 저장 중단. 다른 변경을 확인한 뒤 다시 읽으세요"
	var temp:=file+"."+str(OS.get_process_id())+".tmp"
	var f:=FileAccess.open(temp,FileAccess.WRITE)
	if f==null:return "임시 파일 생성 실패"
	var contents:=JSON.stringify(data,"  ",false,true)+"\n"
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
