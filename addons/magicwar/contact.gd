@tool
extends RefCounted
# Editor only. Affine coordinates are relative to the displayed sprite, not the map.
static func hull(image:Image,threshold:float)->Array:
	var bitmap:=BitMap.new()
	bitmap.create_from_image_alpha(image,threshold)
	var all:=PackedVector2Array()
	for outline in bitmap.opaque_to_polygons(Rect2i(Vector2i.ZERO,image.get_size()),1.5):
		all.append_array(outline)
	if all.size()<3:return []
	var points:=Geometry2D.convex_hull(all)
	points.remove_at(points.size()-1)
	while points.size()>4:
		var least:=INF
		var index:=-1
		for i in points.size():
			var dist:=points[i].distance_to(Geometry2D.get_closest_point_to_segment(points[i],points[i-1],points[(i+1)%points.size()]))
			if dist<least:
				least=dist
				index=i
		if points.size()<=10 and least>maxi(image.get_width(),image.get_height())*0.004:break
		points.remove_at(index)
	var out:=[]
	for v in points:out.append([snappedf(v.x/image.get_width(),0.00001),snappedf(v.y/image.get_height(),0.00001)])
	return out

static func estimate(path:String,src:Array,band:=0.22,prefer_mask:=true)->Dictionary:
	var region:=Rect2i(src[0],src[1],src[2],src[3])
	var mask:=path.get_basename()+"_collision.png"
	if prefer_mask and ResourceLoader.exists(mask):
		var tex:=load(mask) as Texture2D
		if tex and Rect2i(Vector2i.ZERO,tex.get_size()).encloses(region):
			var poly:=hull(tex.get_image().get_region(region),0.5)
			if poly.size()>=3:return {"shape":poly,"contact":"mask"}
	if not ResourceLoader.exists(path):return {}
	var art:=load(path) as Texture2D
	if not art or not Rect2i(Vector2i.ZERO,art.get_size()).encloses(region):return {}
	var img:=art.get_image().get_region(region)
	if img.is_compressed():img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var alpha:=BitMap.new()
	alpha.create_from_image_alpha(img,0.57)
	# Ignore transparent padding and translucent shadows when finding the base.
	var top:=img.get_height()
	var bottom:=-1
	for outline in alpha.opaque_to_polygons(Rect2i(Vector2i.ZERO,img.get_size()),2):
		for p in outline:
			top=mini(top,int(p.y))
			bottom=maxi(bottom,int(p.y))
	if bottom<=top:return {}
	var cut:=clampi(roundi(bottom-(bottom-top)*band),0,img.get_height()-1)
	img.fill_rect(Rect2i(0,0,img.get_width(),cut),Color.TRANSPARENT)
	var points:=hull(img,0.57)
	if points.size()<3:return {}
	return {"shape":points,"contact":"estimate"}
