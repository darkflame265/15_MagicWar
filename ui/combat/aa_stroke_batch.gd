extends RefCounted
# AA polyline tessellation adapted from Godot Engine renderer_canvas_cull.cpp
# (MIT; Copyright (c) 2014-present Godot Engine contributors,
# Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur).
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
# The above copyright notice and this permission notice shall be included in
# all copies or substantial portions of the Software.
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
# THE SOFTWARE.
# Only uniform-color positive-width strokes. Keep core/left/right order and
# stroke order, including translucent overlaps. No texture or zoom quantization.
var vertices:=PackedVector2Array()
var colors:=PackedColorArray()
var indices:=PackedInt32Array()

func _strip(points: PackedVector2Array,ink: PackedColorArray) -> void:
	var base:=vertices.size()
	vertices.append_array(points)
	colors.append_array(ink)
	for i in range(points.size()-2):
		if i%2==0:indices.append_array(PackedInt32Array([base+i,base+i+1,base+i+2]))
		else:indices.append_array(PackedInt32Array([base+i+1,base+i,base+i+2]))

func stroke(path: PackedVector2Array,ink: Color,width: float) -> void:
	var n:=path.size()
	if n<2:return
	var loop:=path[0].is_equal_approx(path[-1])
	var first:=path[0].direction_to(path[1])
	var last:=path[n-2].direction_to(path[n-1])
	for i in range(1,n):
		first=(path[i]-path[i-1]).normalized()
		if not first.is_zero_approx():break
	for i in range(n-1,0,-1):
		last=(path[i]-path[i-1]).normalized()
		if not last.is_zero_approx():break
	var w:=width*.5 if width<=2.50001 else (remap(width,2.5,5.0,width*.5,width-.625) if width<=5.00001 else width-.625)
	var feather:=1.25*minf(w,1.0)
	var transparent:=Color(ink,0)
	var core:=PackedVector2Array()
	var left:=PackedVector2Array()
	var right:=PackedVector2Array()
	var cc:=PackedColorArray()
	var lc:=PackedColorArray()
	var rc:=PackedColorArray()
	var prev:=Vector2.ZERO
	for i in n:
		var seg:Vector2=(path[i+1]-path[i]).normalized() if i<n-1 else prev
		if seg.is_zero_approx():seg=prev
		if loop and i==0:prev=last
		elif loop and i==n-1:prev=first
		var miter:=seg.orthogonal()
		if not loop and i==0:miter=first.orthogonal()
		elif not loop and i==n-1:miter=last.orthogonal()
		else:
			var bisector:Vector2=(prev*seg.length()-seg*prev.length()).normalized()
			var sine:=sin(atan2(bisector.cross(prev),bisector.dot(prev)))
			if not is_zero_approx(sine) and not seg.is_equal_approx(prev) and not bisector.is_zero_approx():
				miter=bisector*clampf(1.0/sine,-3,3)
		var edge:=miter*(w*.5)
		var border:=miter*feather
		var p:=path[i]
		var a:=p+edge
		var b:=p-edge
		if not loop and i==0:
			var cap:Vector2=-seg*feather
			core.append_array(PackedVector2Array([a+cap,b+cap]))
			left.append_array(PackedVector2Array([a+cap,a+cap+border]))
			right.append_array(PackedVector2Array([b+cap,b+cap-border]))
			cc.append_array(PackedColorArray([transparent,transparent]))
			lc.append_array(PackedColorArray([transparent,transparent]))
			rc.append_array(PackedColorArray([transparent,transparent]))
		core.append_array(PackedVector2Array([a,b]))
		left.append_array(PackedVector2Array([a,a+border]))
		right.append_array(PackedVector2Array([b,b-border]))
		cc.append_array(PackedColorArray([ink,ink]))
		lc.append_array(PackedColorArray([ink,transparent]))
		rc.append_array(PackedColorArray([ink,transparent]))
		if not loop and i==n-1:
			var cap:=prev*feather
			core.append_array(PackedVector2Array([a+cap,b+cap]))
			cc.append_array(PackedColorArray([transparent,transparent]))
			left.append_array(PackedVector2Array([a,a+cap+border,a+cap]))
			right.append_array(PackedVector2Array([b,b+cap-border,b+cap]))
			lc.append_array(PackedColorArray([ink,transparent,transparent]))
			rc.append_array(PackedColorArray([ink,transparent,transparent]))
		prev=seg
	_strip(core,cc)
	_strip(left,lc)
	_strip(right,rc)

func draw(canvas: CanvasItem) -> void:
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),indices,vertices,colors)


func arc(center:Vector2,radius:float,start:float,end:float,count:int,ink:Color,width:float) -> void:
	var path:=PackedVector2Array()
	# Godot's standard real_t is float32. Round each scalar operation
	# at the same boundary as CanvasItem::draw_arc.
	var f:=PackedFloat32Array([start,end,radius,0,0,0])
	f[3]=clampf(f[1]-f[0],-TAU,TAU)
	for i in count:
		f[4]=float(i)/(count-1)
		f[5]=f[4]*f[3]
		f[5]+=f[0]
		path.append(center+Vector2.from_angle(f[5])*f[2])
	stroke(path,ink,width)
