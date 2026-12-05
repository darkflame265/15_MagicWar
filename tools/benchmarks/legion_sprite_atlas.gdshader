shader_type canvas_item;

void vertex() {
	// Per-instance atlas rectangle is stored in pixels to avoid half-float UV drift in OpenGL.
	// QuadMesh uses a bottom-left UV origin while the source rectangle is top-left.
	vec2 cell_uv = vec2(UV.x, 1.0 - UV.y);
	UV = (INSTANCE_CUSTOM.xy + cell_uv * INSTANCE_CUSTOM.zw) * TEXTURE_PIXEL_SIZE;
}
