shader_type canvas_item;
render_mode unshaded;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = UV;
	float warp = noise(p * 7.0) * 0.26;
	vec2 along = vec2(p.x * 10.0 + p.y * 5.0, p.y * 23.0 + p.x * 13.0);
	float cloud = noise(along) * 0.56 + noise(along * 2.25) * 0.29 + noise(along * 4.0) * 0.15;
	float band = exp(-abs(p.y + p.x * 0.59 - 0.83 + warp) * 14.0);
	float counter_band = exp(-abs(p.y + p.x * 0.43 - 0.62 + warp * 1.75) * 20.0);
	float outer = smoothstep(0.24, 0.52, abs(p.x - 0.51));
	float wisps = pow(cloud, 2.65) * (band * 1.12 + counter_band * 0.65) * (0.12 + outer * 1.2);
	vec2 grid = p * vec2(165.0, 93.0);
	float seed = hash(floor(grid));
	float stars = smoothstep(0.975, 1.0, seed) * (1.0 - smoothstep(0.02, 0.22, length(fract(grid) - 0.5)));
	stars *= 0.64 + 0.36 * sin(TIME * 0.9 + seed * 290.0);
	vec2 dust_grid = (p + vec2(TIME * -0.0018, TIME * 0.0012)) * vec2(96.0, 55.0);
	float dust_seed = hash(floor(dust_grid));
	float dust = smoothstep(0.984, 1.0, dust_seed) * (1.0 - smoothstep(0.01, 0.16, length(fract(dust_grid) - 0.5)));
	float radial = max(0.0, 1.0 - length((p - vec2(0.61, 0.53)) * vec2(1.27, 1.13)));
	float vignette = clamp(1.0 - length((p - 0.5) * vec2(0.9, 0.82)) * 0.32, 0.0, 1.0);
	vec3 background = (vec3(0.035, 0.024, 0.052) + vec3(0.078, 0.040, 0.125) * radial * radial) * vignette;
	vec3 color = background + wisps * vec3(0.40, 0.19, 0.76) + stars * vec3(0.36, 0.40, 0.71) + dust * vec3(0.48, 0.40, 0.79);
	COLOR = vec4(color, 1.0);
}
