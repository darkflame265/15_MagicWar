extends RefCounted
# Fixed closed-hexagon geometry only. Reconstruct the installed Godot
# ed1daf0bf closed AA polyline convention, not a general stroke renderer.
# Reference: Godot Engine renderer_canvas_cull.cpp (MIT), Godot contributors.
# https://github.com/godotengine/godot/blob/ed1daf0bf/servers/rendering/renderer_canvas_cull.cpp
# White/transparent vertices avoid quantizing the authored dynamic tint.
# Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md).
# Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.
# Permission is hereby granted, free of charge, to any person obtaining a
# copy of this software and associated documentation files (the "Software"),
# to deal in the Software without restriction, including without limitation
# the rights to use, copy, modify, merge, publish, distribute, sublicense,
# and/or sell copies of the Software, and to permit persons to whom the
# Software is furnished to do so, subject to the following conditions:
# The above copyright notice and this permission notice shall be included
# in all copies or substantial portions of the Software.
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
# OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL
# THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
# FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
# DEALINGS IN THE SOFTWARE.

static func mesh(points: PackedVector2Array,indices: PackedInt32Array,colors: PackedColorArray=PackedColorArray()) -> ArrayMesh:
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_INDEX]=indices
	if not colors.is_empty():arrays[Mesh.ARRAY_COLOR]=colors
	var result:=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return result

static func fill(hexagon: PackedVector2Array) -> ArrayMesh:
	return mesh(hexagon,Geometry2D.triangulate_polygon(hexagon))

static func rim(edge: PackedVector2Array) -> ArrayMesh:
	assert(edge.size()==7 and edge[0]==edge[-1])
	var strips: Array[PackedVector2Array]=[PackedVector2Array(),PackedVector2Array(),PackedVector2Array()]
	var previous:=Vector2.ZERO
	var first:=edge[0].direction_to(edge[1])
	var last:=edge[5].direction_to(edge[6])
	# Width 1.7 uses the engine's compensated .85 center strip and
	# .85*1.25 feather. Keep the duplicated seam in the same order.
	for i in edge.size():
		var direction:=previous if i==6 else edge[i].direction_to(edge[i+1])
		if i==0:previous=last
		elif i==6:previous=first
		var bisector: Vector2=(previous*direction.length()-direction*previous.length()).normalized()
		var sine:=sin(atan2(bisector.cross(previous),bisector.dot(previous)))
		var multiplier:=1.0
		if not is_zero_approx(sine) and not direction.is_equal_approx(previous):
			multiplier=clampf(1.0/sine,-3.0,3.0)
		else:bisector=direction.orthogonal()
		if bisector.is_zero_approx():bisector=direction.orthogonal()
		var offset:=bisector*multiplier
		var inner:=offset*0.425
		var feather:=offset*1.0625
		strips[0].append(edge[i]+inner)
		strips[0].append(edge[i]-inner)
		strips[1].append(edge[i]+inner)
		strips[1].append(edge[i]+inner+feather)
		strips[2].append(edge[i]-inner)
		strips[2].append(edge[i]-inner-feather)
		previous=direction
	var points:=PackedVector2Array()
	var colors:=PackedColorArray()
	var indices:=PackedInt32Array()
	for i in strips.size():
		var base:=points.size()
		var strip:=strips[i]
		points.append_array(strip)
		for j in strip.size():
			colors.append(Color(1,1,1,0) if i>0 and j%2==1 else Color.WHITE)
		for j in strip.size()-2:
			indices.append_array(PackedInt32Array([base+j,base+j+1,base+j+2] if j%2==0 else [base+j+1,base+j,base+j+2]))
	return mesh(points,indices,colors)
