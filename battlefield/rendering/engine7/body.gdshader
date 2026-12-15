shader_type canvas_item;
render_mode unshaded;

// Diagnostic ONLY: tick-prepared plain shield pose, GPU position interpolation.
uniform sampler2D state_rows : filter_nearest, repeat_disable;
uniform float fraction : hint_range(0.0, 1.0) = 0.0;
uniform float tick_clock = 0.0;

void vertex() {
	int row_id = INSTANCE_ID;
	vec4 motion = texelFetch(state_rows, ivec2(0, row_id), 0);
	vec4 basis = texelFetch(state_rows, ivec2(1, row_id), 0);
	vec4 region = texelFetch(state_rows, ivec2(2, row_id), 0);
	vec4 pose = texelFetch(state_rows, ivec2(3, row_id), 0);
	vec2 point = motion.xy + (motion.zw - motion.xy) * fraction;
	vec2 origin = point - vec2(0.0, pose.x);
	VERTEX = basis.xy * VERTEX.x + basis.zw * VERTEX.y + origin;
	UV = vec2(UV.x < 0.5 ? region.x : region.z, UV.y < 0.5 ? region.y : region.w);
}
