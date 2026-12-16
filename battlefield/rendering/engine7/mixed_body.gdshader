shader_type canvas_item;
render_mode unshaded;

// Native tick-prepared body style; constant frame interpolation.
// Source atlases remain separate to preserve original normalized UVs.
uniform sampler2D state_rows : filter_nearest, repeat_disable;
uniform sampler2D cull_rows : filter_nearest, repeat_disable;
uniform bool cull_view=false;
uniform vec4 body_bounds;
uniform vec4 effect_bounds;
uniform uint rounding_mask=4294967295u;
vec2 rounded(vec2 v){return uintBitsToFloat(floatBitsToUint(v)&uvec2(rounding_mask));}
uniform float fraction : hint_range(0.0, 1.0) = 0.0;
uniform bool has_order = false;
uniform sampler2D order_rows : filter_nearest, repeat_disable;
uniform int order_width = 256;
uniform sampler2D atlas_0 : filter_linear, repeat_disable;
uniform sampler2D atlas_1 : filter_linear, repeat_disable;
uniform sampler2D atlas_2 : filter_linear, repeat_disable;
uniform sampler2D atlas_3 : filter_linear, repeat_disable;
uniform sampler2D atlas_4 : filter_linear, repeat_disable;
uniform sampler2D atlas_5 : filter_linear, repeat_disable;
uniform sampler2D atlas_6 : filter_linear, repeat_disable;
uniform sampler2D atlas_7 : filter_linear, repeat_disable;
uniform sampler2D atlas_8 : filter_linear, repeat_disable;
uniform sampler2D atlas_9 : filter_linear, repeat_disable;
uniform sampler2D atlas_10 : filter_linear, repeat_disable;
uniform sampler2D atlas_11 : filter_linear, repeat_disable;

varying flat int atlas_index;
varying flat vec4 tint;

vec4 order_fetch(int index) {
	return texelFetch(order_rows, ivec2(index % order_width, index / order_width), 0);
}
int ordered_row(int rank) {
	if (!has_order) return rank;
	vec4 header = order_fetch(rank);
	int start = int(header.x);
	int lo = 0;
	int hi = int(header.y);
	while (lo + 1 < hi) {
		int mid = lo + (hi - lo) / 2;
		if (order_fetch(start + mid).x <= fraction) lo = mid;
		else hi = mid;
	}
	return int(order_fetch(start + lo).y);
}
void vertex() {
	int row_id = ordered_row(INSTANCE_ID);
	vec4 motion = texelFetch(state_rows, ivec2(0, row_id), 0);
	vec4 basis = texelFetch(state_rows, ivec2(1, row_id), 0);
	vec4 region = texelFetch(state_rows, ivec2(2, row_id), 0);
	vec4 rect = texelFetch(state_rows, ivec2(3, row_id), 0);
	vec4 offsets = texelFetch(state_rows, ivec2(4, row_id), 0);
	vec4 extra = texelFetch(state_rows, ivec2(5, row_id), 0);
	tint = texelFetch(state_rows, ivec2(6, row_id), 0);
	atlas_index = int(extra.z);
	int flags = int(extra.w);
	vec2 origin = motion.xy + rounded((motion.zw - motion.xy) * fraction);
	origin += offsets.xy;
	origin = (flags & 1) != 0 ? origin - offsets.zw : origin + offsets.zw;
	origin = (flags & 2) != 0 ? origin - extra.xy : origin + extra.xy;
	vec2 local = vec2(UV.x < 0.5 ? rect.x : rect.z, UV.y < 0.5 ? rect.y : rect.w);
	VERTEX = rounded(rounded(basis.xy * local.x) + rounded(basis.zw * local.y)) + origin;
	UV = vec2(UV.x < 0.5 ? region.x : region.z, UV.y < 0.5 ? region.y : region.w);
 if(cull_view){
  vec4 raw=texelFetch(cull_rows,ivec2(0,row_id),0);
  vec2 p=raw.xy+rounded((raw.zw-raw.xy)*fraction);
  vec4 bounds=texelFetch(cull_rows,ivec2(1,row_id),0).x>0.5?effect_bounds:body_bounds;
  if(any(lessThan(p,bounds.xy))||any(greaterThanEqual(p,bounds.zw))){VERTEX=vec2(0.0);tint=vec4(0.0);}
 }
}
void fragment() {
	vec4 sample_color = vec4(0.0);
	if (atlas_index == 0) sample_color = texture(atlas_0, UV);
	else if (atlas_index == 1) sample_color = texture(atlas_1, UV);
	else if (atlas_index == 2) sample_color = texture(atlas_2, UV);
	else if (atlas_index == 3) sample_color = texture(atlas_3, UV);
	else if (atlas_index == 4) sample_color = texture(atlas_4, UV);
	else if (atlas_index == 5) sample_color = texture(atlas_5, UV);
	else if (atlas_index == 6) sample_color = texture(atlas_6, UV);
	else if (atlas_index == 7) sample_color = texture(atlas_7, UV);
	else if (atlas_index == 8) sample_color = texture(atlas_8, UV);
	else if (atlas_index == 9) sample_color = texture(atlas_9, UV);
	else if (atlas_index == 10) sample_color = texture(atlas_10, UV);
	else if (atlas_index == 11) sample_color = texture(atlas_11, UV);
	COLOR = sample_color * tint;
}
