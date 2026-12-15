shader_type canvas_item;
render_mode unshaded;

// Diagnostic ONLY: ordinary live uninjured shield infantry.
// Current native ABI lacks hit/guard/swing/fall/raise presentation inputs.
// Do not use as a production replacement until exact parity is proven.
uniform sampler2D state_rows : filter_nearest, repeat_disable;
uniform float fraction : hint_range(0.0, 1.0) = 0.0;
uniform float tick_clock = 0.0;

void vertex() {
	int row_id = INSTANCE_ID;
	vec4 motion = texelFetch(state_rows, ivec2(0, row_id), 0);
	vec4 vectors = texelFetch(state_rows, ivec2(1, row_id), 0);
	vec4 state = texelFetch(state_rows, ivec2(2, row_id), 0);
	vec4 meta = texelFetch(state_rows, ivec2(3, row_id), 0);
	int flags = int(state.z);
	vec2 front = vectors.zw;
	vec2 velocity = vectors.xy;
	bool moving = (flags & 4) == 0 && dot(velocity, velocity) > 256.0;
	float wave = sin(tick_clock * 18.0 + meta.y * 1.7 + meta.z);
	float phase = dot(velocity, front) < 0.0 ? -wave : wave;
	int cell_row = moving ? (phase > 0.35 ? 1 : (phase < -0.35 ? 2 : 0)) : 0;
	cell_row += int(meta.x) * 4;
	float stride = moving ? abs(phase) * 1.1 : 0.0;
	float angle = atan(front.y, front.x);
	float raw_sector = angle * 4.0 / PI;
	int sector = int(sign(raw_sector) * floor(abs(raw_sector) + 0.5));
	sector = (sector % 8 + 8) % 8;
	int columns[8] = int[8](2, 1, 0, 1, 2, 3, 4, 3);
	float mirror = sector >= 3 && sector <= 5 ? -1.0 : 1.0;
	float diff = mod(angle - float(sector) * PI / 4.0 + PI, TAU) - PI;
	float rot = diff * 0.4;
	vec2 local = VERTEX * vec2(mirror, 1.0);
	vec2 rotated = vec2(cos(rot)*local.x - sin(rot)*local.y, sin(rot)*local.x + cos(rot)*local.y);
	vec2 point = motion.xy + (motion.zw - motion.xy) * fraction;
	VERTEX = point - vec2(0.0, stride) + rotated;
	UV = (vec2(float(columns[sector]), float(cell_row)) * 128.0 + vec2(0.5) + UV * 127.0) * TEXTURE_PIXEL_SIZE;
}
