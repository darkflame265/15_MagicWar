shader_type canvas_item;

// Ordinary CanvasItem commands have normal UVs. Only the dedicated
// instance mesh has UV.x in [8,9]. Atlas rectangles are packed in pixels.
varying flat vec4 atlas_cell;
varying vec2 cell_uv;
varying flat float atlas_mode;
uniform bool inset_raw_cells = false;

void vertex() {
	atlas_mode = float(UV.x >= 8.0 && UV.x <= 9.0);
	atlas_cell = INSTANCE_CUSTOM;
	cell_uv = vec2(UV.x - 8.0, UV.y);
	if (atlas_mode > 0.5) {
		float inset = inset_raw_cells ? 0.5 : 0.0;
		UV = (atlas_cell.xy + vec2(inset) + cell_uv * (atlas_cell.zw - vec2(2.0 * inset))) * TEXTURE_PIXEL_SIZE;
	}
}
