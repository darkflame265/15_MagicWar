extends RefCounted
# Shared optional retained-presentation atlas. Source pixels are copied without
# resampling. Only active civilian poses use this atlas; authored work effects
# and legacy paths continue to use their original textures.
const WIDTH:=4096
const RING_SIZE:=128
var texture: ImageTexture
var bodies: Dictionary={}
var rings: Dictionary={}
var _radius_keys: Dictionary={}
var bytes:=0

var build_ms:=0.0

func build(sources: Array[Texture2D], radii: Array[float]) -> bool:
	var started:=Time.get_ticks_usec()
	var items: Array=[]
	for source in sources:
		var image:=source.get_image()
		if image==null or image.is_empty():return false
		if image.is_compressed() and image.decompress()!=OK:return false
		image.convert(Image.FORMAT_RGBA8)
		items.append([source,image])
	for radius in radii:
		if _radius_keys.has(radius):continue
		_radius_keys[radius]=true
		items.append([radius,_ring_image(radius)])
	# Best-fit shelves, tallest sources first. All pixels stay at their
	# original resolution; no resampling or lossy recompression.
	items.sort_custom(func(a,b):
		var h: int=a[1].get_height()
		var other: int=b[1].get_height()
		return h>other or (h==other and a[1].get_width()>b[1].get_width()))
	var shelves: Array=[]
	var regions: Array[Rect2i]=[]
	var height:=0
	for item in items:
		var image: Image=item[1]
		var w:=image.get_width()
		var h:=image.get_height()
		if w>WIDTH:return false
		var best:=-1
		var remaining:=WIDTH+1
		for i in shelves.size():
			var shelf: Array=shelves[i]
			if h<=shelf[2] and w<=WIDTH-shelf[0] and WIDTH-shelf[0]-w<remaining:
				best=i
				remaining=WIDTH-shelf[0]-w
		if best<0:
			best=shelves.size()
			shelves.append([0,height,h])
			height+=h
		var shelf: Array=shelves[best]
		regions.append(Rect2i(shelf[0],shelf[1],w,h))
		shelf[0]+=w
	if height<=0 or height>4096:return false
	var page:=Image.create_empty(WIDTH,height,false,Image.FORMAT_RGBA8)
	page.fill(Color.TRANSPARENT)
	for i in items.size():
		var image: Image=items[i][1]
		page.blit_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),regions[i].position)
	texture=ImageTexture.create_from_image(page)
	if texture==null:return false
	bytes=WIDTH*height*4
	for i in items.size():
		var region:=AtlasTexture.new()
		region.atlas=texture
		region.region=Rect2(regions[i])
		region.filter_clip=true
		var owner=items[i][0]
		if owner is Texture2D:bodies[owner]=region
		else:rings[owner]=region
	build_ms=(Time.get_ticks_usec()-started)/1000.0
	return true

# The original ring is two 12-segment antialiased arcs. Rasterize the
# same polygonal centerline at a fixed per-radius scale, not a scaled
# universal ring (which would change stroke thickness).
static func _ring_image(radius: float) -> Image:
	var image:=Image.create_empty(RING_SIZE,RING_SIZE,false,Image.FORMAT_RGBA8)
	image.fill(Color(TroopPose.ENEMY_FOOT_RING,0.0))
	var extent:=radius+3.0
	var px:=2.0*extent/RING_SIZE
	var vertices: Array[Vector2]=[]
	for half in 2:
		var start:=TroopPose.ENEMY_RING_GAP+half*PI
		var end:=PI-TroopPose.ENEMY_RING_GAP+half*PI
		for i in 12:
			vertices.append(Vector2.from_angle(lerpf(start,end,float(i)/11.0))*radius)
	for y in RING_SIZE:
		for x in RING_SIZE:
			var point:=(Vector2(x,y)+Vector2.ONE*(0.5-RING_SIZE*0.5))*px
			# Conservative radial reject of points too far from any segment.
			var sagitta:=radius*(1.0-cos((PI-2.0*TroopPose.ENEMY_RING_GAP)/22.0))
			if absf(point.length()-radius)>1.3+px+sagitta:continue
			var distance:=INF
			for i in 23:
				if i==11:continue
				var near:=Geometry2D.get_closest_point_to_segment(point,vertices[i],vertices[i+1])
				distance=minf(distance,point.distance_to(near))
			var alpha:=1.0-smoothstep(1.3-px,1.3+px,distance)
			image.set_pixel(x,y,Color(TroopPose.ENEMY_FOOT_RING,TroopPose.ENEMY_FOOT_RING.a*alpha))
	return image

func draw_ring(canvas: CanvasItem,point: Vector2,radius: float) -> bool:
	var region: Texture2D=rings.get(radius)
	if region==null:return false
	var extent:=radius+3.0
	var size:=Vector2(2.0*extent,2.0*extent*TroopPose.RING_FLATTEN)
	canvas.draw_texture_rect(region,Rect2(point-size*0.5,size),false)
	return true
