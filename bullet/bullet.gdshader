// Draws bullets for BulletManager. One square draws both the bottom and the top sprite.
shader_type canvas_item;
// The color is multiplied by alpha here instead of by the GPU, so that ADD and MIX bullets can share a draw call.
render_mode blend_premul_alpha, unshaded;

const int MAX_CELLS = 512;

uniform sampler2D atlas : filter_nearest, repeat_disable;
// For each animation frame of each bullet type, where its bottom sprite is in the atlas: x, y, width, height (in pixels).
uniform vec4 cells[MAX_CELLS];

varying flat vec4 cell;
varying flat vec4 bottom_tint;
varying flat vec4 top_tint;
varying flat float additive;

void vertex() {
	// COLOR: the bullet's color, and the bullet's transparency.
	// INSTANCE_CUSTOM: the bullet's cell and flags, then the tint of the whole bullet.
	int packed_cell = int(INSTANCE_CUSTOM.x + 0.5);
	cell = cells[packed_cell / 4];
	bool inverted = (packed_cell / 2) % 2 == 1;
	additive = float(packed_cell % 2);
	
	vec3 top_color = mix(inverted ? vec3(0.0) : vec3(1.0), COLOR.rgb, 0.02);
	bottom_tint = vec4(COLOR.rgb * INSTANCE_CUSTOM.yzw, COLOR.a);
	top_tint = vec4(top_color * INSTANCE_CUSTOM.yzw, COLOR.a);
	
	VERTEX *= cell.zw;
}

void fragment() {
	vec2 pixel = clamp(UV * cell.zw, vec2(0.5), cell.zw - 0.5) + cell.xy;
	vec2 atlas_size = vec2(textureSize(atlas, 0));
	vec4 bottom = texture(atlas, pixel / atlas_size) * bottom_tint;
	vec4 top = texture(atlas, (pixel + vec2(cell.z + 1.0, 0.0)) / atlas_size) * top_tint;
	
	vec3 added = bottom.rgb * bottom.a + top.rgb * top.a;
	vec3 mixed = bottom.rgb * bottom.a * (1.0 - top.a) + top.rgb * top.a;
	float mixed_alpha = top.a + bottom.a * (1.0 - top.a);
	COLOR = additive > 0.5 ? vec4(added, 0.0) : vec4(mixed, mixed_alpha);
}
