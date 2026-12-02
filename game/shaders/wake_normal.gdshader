// Wake normal buffer pass (water_render.md §5, tiers M and H): the ribbons seen from above in a camera-centred
// orthographic view, written as a normal disturbance (R, G = world east, north; 0.5 = none) that the sea shader
// adds to its detail normal: the waves of the wake (wake_common wm_wake_disturb; the bow ribbons only). The buffer
// viewport has a linear tonemap, so the output is the sRGB-decoded value.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

// wake_common's sea inputs are not used here: only wm_wake_disturb
uniform vec3 col_sss = vec3(0.03, 0.33, 0.40);
uniform vec3 col_foam = vec3(0.86, 0.90, 0.92);
#define WM_WAKE_NO_DRAPE
#include "res://shaders/wake_common.gdshaderinc"

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	vec3 d = wm_wake_disturb(UV, UV2, COLOR.b, COLOR.a, COLOR.g);
	ALBEDO = srgb_to_linear(vec3(0.5 + 0.5 * d.xy, 0.5));
	ALPHA = d.z;
}
