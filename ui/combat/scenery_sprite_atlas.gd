extends RefCounted
# One bounded page of unique authored sprite regions. No resampling.
const WIDTH:=4096
const MAX_HEIGHT:=4096
var texture: ImageTexture
var regions: Dictionary={}
var bytes:=0
var build_ms:=0.0

func build(descriptors: Array) -> bool:
	var start:=Time.get_ticks_usec()
	var items: Array=[]
	var seen: Dictionary={}
	for d in descriptors:
		if d==null or d.image==null:continue
		var key: Array=[d.image,d.source]
		if seen.has(key):continue
		seen[key]=true
		items.append(key)
	if items.is_empty():return false
	items.sort_custom(func(a,b):return a[1].size.y>b[1].size.y or (a[1].size.y==b[1].size.y and a[1].size.x>b[1].size.x))
	var shelves: Array=[]
	var packed: Array[Rect2i]=[]
	var height:=0
	var used_width:=0
	for key in items:
		var source: Rect2i=key[1]
		var size:=source.size+Vector2i(2,2)
		if size.x>WIDTH or size.y>MAX_HEIGHT:return false
		var best:=-1
		var remain:=WIDTH+1
		for j in shelves.size():
			var shelf: Array=shelves[j]
			if size.y<=shelf[2] and size.x<=WIDTH-shelf[0] and WIDTH-shelf[0]-size.x<remain:
				best=j
				remain=WIDTH-shelf[0]-size.x
		if best<0:
			best=shelves.size()
			shelves.append([0,height,size.y])
			height+=size.y
		if height>MAX_HEIGHT:return false
		var shelf: Array=shelves[best]
		packed.append(Rect2i(Vector2i(shelf[0]+1,shelf[1]+1),source.size))
		shelf[0]+=size.x
		used_width=maxi(used_width,shelf[0])
	var page:=Image.create_empty(used_width,height,false,Image.FORMAT_RGBA8)
	page.fill(Color.TRANSPARENT)
	for i in items.size():
		var image: Image=items[i][0]
		var source: Rect2i=items[i][1]
		if image.is_compressed():return false
		if not Rect2i(Vector2i.ZERO,image.get_size()).encloses(source):return false
		var sprite:=image.get_region(source)
		sprite.convert(Image.FORMAT_RGBA8)
		var rect:=packed[i]
		var w:=rect.size.x
		var h:=rect.size.y
		var pos:=rect.position
		page.blit_rect(sprite,Rect2i(0,0,w,h),pos)
		# Replicate boundary texels; independent sprites must never bleed.
		page.blit_rect(sprite,Rect2i(0,0,w,1),pos-Vector2i(0,1))
		page.blit_rect(sprite,Rect2i(0,h-1,w,1),pos+Vector2i(0,h))
		page.blit_rect(sprite,Rect2i(0,0,1,h),pos-Vector2i(1,0))
		page.blit_rect(sprite,Rect2i(w-1,0,1,h),pos+Vector2i(w,0))
		page.set_pixelv(pos-Vector2i.ONE,sprite.get_pixel(0,0))
		page.set_pixelv(pos+Vector2i(w,-1),sprite.get_pixel(w-1,0))
		page.set_pixelv(pos+Vector2i(-1,h),sprite.get_pixel(0,h-1))
		page.set_pixelv(pos+Vector2i(w,h),sprite.get_pixel(w-1,h-1))
		regions[items[i]]=rect
	texture=ImageTexture.create_from_image(page)
	if texture==null:return false
	bytes=used_width*height*4
	build_ms=(Time.get_ticks_usec()-start)/1000.0
	return true

func region_for(d: Variant) -> Rect2i:
	return regions.get([d.image,d.source],Rect2i()) if d!=null else Rect2i()
