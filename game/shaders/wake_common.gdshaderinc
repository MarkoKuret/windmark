// Wake ribbon functions shared by wake.gdshader, wake_normal.gdshader and the offline preview
// (tests/water_preview.py). Include after sea_common.gdshaderinc, or define WM_WAKE_NO_DRAPE and the colours
// col_sss and col_foam (the buffer pass, which drapes nothing).

#ifndef WM_WAKE_NO_DRAPE
// Drapes a vertex (scene position, y ignored) on the drawn sea plus `lift` (the ribbon: 0.1 m), with the grid
// fade of the sea's tier at that distance from the camera origin, then pulls it toward the camera (cam, scene position) so the
// sea's facets never cover it. Between its vertices (at most about 0.8 m apart across) the ribbon is flat while
// the sea keeps the short waves its own grid carries, so the ribbon must clear the sea by the height of those
// waves: 0.15 m plus twice the amplitude of the components shorter than 2 to 4 m that the sea grid carries. The
// pull is along the view ray, which leaves the vertex on its pixel (only the depth changes), and a grazing view
// needs a longer pull for the same height; it is capped at 30 % of the distance. A vertex lifted above 0.1 m
// needs that much less.
vec3 wm_drape(vec3 v, float lift, vec3 cam, float grid_q, float grid_segments) {
	vec2 xl = vec2(v.x, -v.z) - sea_origin;
	float r = length(xl);
	float s = r < 0.6 ? 0.6 : max(r * (grid_q - 1.0), 6.28318530718 * r / grid_segments);
	float eta = 0.0;
	float short_a = 0.0;
	for (int i = 0; i < n_comp; i++) {
		vec4 c = comp[i];
		float w = wm_fade(c.y, c.z, s);
		float f = fract(c.y * xl.x + c.z * xl.y + c.w);
		eta += w * c.x * cos(WM_TWO_PI * f);
		short_a += w * c.x * (1.0 - wm_fade(c.y, c.z, 1.0));
	}
	float expo = wm_exposure(sea_origin + xl);
	vec3 p = vec3(v.x, eta * expo + lift, v.z);
	float clear_h = max(0.15 + 2.0 * short_a * expo - max(lift - 0.1, 0.0), 0.0);
	vec3 to_cam = cam - p;
	float d = max(length(to_cam), 1e-3);
	float elev = max(to_cam.y / d, 0.02);
	return p + to_cam * (min(clear_h / elev, 0.3 * d) / d);
}

vec3 wm_wake_drape(vec3 v, vec3 cam, float grid_q, float grid_segments) {
	return wm_drape(v, 0.1, cam, grid_q, grid_segments);
}
#endif

// Mist sprite coverage (water_render.md §5): a soft round cloud broken up by the foam noise, or (kind 1, a burst's
// sheet of droplets) only the noise's high values, a speckle thinning toward the edge. uv: the quad's 0..1; n: a
// foam noise sample for the sprite.
float wm_mist_alpha(vec2 uv, float n, float kind) {
	vec2 q = uv * 2.0 - 1.0;
	float r2 = clamp(dot(q, q), 0.0, 1.0);
	float soft = (1.0 - r2) * (1.0 - r2);
	float cloud = mix(0.35, 1.0, smoothstep(0.2, 0.8, n));
	float drops = smoothstep(0.5 + 0.2 * r2, 0.62 + 0.2 * r2, n) * 1.8;
	return soft * mix(cloud, drops, kind);
}

// Kelvin's wave pattern across a bow ribbon, steady in the boat's frame (water_render.md §5 "Wake waves"). q: across
// the ribbon, 0 on the track to 1 at the edge, which is the cusp line tan(beta) = q / (2 sqrt 2); gx = g t / v with
// t the row's age and v its speed (g x / v^2, x = v t behind the bow). A point lies on a diverging wave travelling
// at theta_d off the track and a transverse one at theta_t, tan(theta) = (1 +- sqrt(1 - q^2)) / (sqrt 2 q), each
// with the phase g x / (v^2 cos(theta) (1 + sin^2(theta))). Returns per family (x diverging, y transverse) the
// phase, and in dir (xy diverging, zw transverse) the wave's travel direction as (cos, sin) of theta.
vec2 wm_kelvin(float q, float gx, out vec4 dir) {
	float r = sqrt(1.0 - q * q);
	float td = (1.0 + r) / (1.41421356 * q);
	float cd = inversesqrt(1.0 + td * td);
	float sd = td * cd;
	float tt = q / (1.41421356 * (1.0 + r));
	float ct = inversesqrt(1.0 + tt * tt);
	float st = tt * ct;
	dir = vec4(cd, sd, ct, st);
	return vec2(gx / (cd * (1.0 + sd * sd)), gx / (ct * (1.0 + st * st)));
}

// Wake coverage (shared with the offline preview, water_render.md §5): x the foam, y the aerated water under it
// (the pale lane of bubbles a hull leaves). uv: (across 0..1, distance sailed / 10 m); centre: the turbulent
// band's half width over the ribbon's (transom ribbon; 0 on the bow ribbon); b: on the bow ribbon 0.25 m over the
// half width, on the transom ribbon the hollow behind a planing transom; a: row alpha (the fade with age times the
// strength by speed); age: the row's age over the ribbon's 9 s; n1: fine foam noise in world metres; n2, p: noise
// along the ribbon. The edge vertices sit at across 0.2 and 0.8 (|2u - 1| = 0.6), the outer vertices at 0 and 1
// are a feathered margin where nothing is drawn.
vec2 wm_wake_cover(vec2 uv, float centre, float b, float a, float age, float n1, float n2, float p) {
	float s = abs(uv.x * 2.0 - 1.0) / 0.6;
	float t = 9.0 * age;
	float n = 0.6 * (n1 * 0.7 + n2 * 0.5) + 0.4 * p;
	float foam = 0.0;
	float under = 0.0;
	if (centre <= 0.0) {
		if (b > 0.0 && s <= 1.0) {
			// the diverging waves' foam: bands inside the edges, narrow at the bow, widening and softening as they
			// spread; fresh off the bow (the curl along the hull) the foam is close and white, the more the faster
			float bw = (0.5 + 0.55 * t) * b / 0.25;
			float band = smoothstep(1.0 - bw, 1.0 - 0.35 * bw, s) * (1.0 - smoothstep(0.9, 1.0, s));
			float fresh = a * (1.0 - smoothstep(0.3, 1.8, t));
			float tl = 0.5 + 0.25 * age - 0.12 * fresh;
			float lace = smoothstep(tl, tl + 0.35, n);
			foam = band * lace * (1.0 - smoothstep(0.05, 0.38, age)) * (0.65 + 0.25 * fresh) / (1.0 + 0.25 * t);
		}
	} else {
		// the turbulent wake, hollow right behind a planing transom
		float open = 1.0 - 0.85 * b * (1.0 - smoothstep(0.25, 0.75, s));
		float sr = s + 0.3 * (p - 0.5);   // a ragged edge
		float mid = (1.0 - smoothstep(0.55 * centre, centre, sr)) * open;
		// the bubbles break up into clumps and streaks, and with age into separate patches that thin out; right
		// behind the transom of a boat at speed the foam is still close
		float fresh = a * (1.0 - smoothstep(0.0, 1.8, t));
		float th = 0.45 + 0.35 * age - 0.1 * fresh;
		float breakup = smoothstep(th, th + 0.4 - 0.25 * age, n);
		foam = 0.9 * mid * breakup;
		under = 0.3 * (1.0 - smoothstep(0.1 * centre, centre, sr)) * open * (1.0 - 0.6 * age) * (0.55 + 0.9 * p);
	}
	return vec2(clamp(a * a * foam, 0.0, 1.0), clamp(a * under, 0.0, 1.0));
}

// The colour and coverage of a wake pixel from wm_wake_cover: white foam over the pale green of aerated water.
vec4 wm_wake_color(vec2 cover) {
	float alpha = cover.x + cover.y - cover.x * cover.y;
	return vec4(mix(mix(col_sss, col_foam, 0.3), col_foam, cover.x / max(alpha, 1e-4)), alpha);
}

// The wake normal buffer's pixel (water_render.md §5 "Wake waves"): xy the normal's tilt toward world east and
// north in -1..1, z its blend weight: the longer waves of wm_kelvin's pattern, which the buffer's 0.8 m texels can
// carry. Bow ribbons only. uv2: the row's port direction (world east, north) times its speed, m/s; b, a, age as
// wm_wake_cover.
vec3 wm_wake_disturb(vec2 uv, vec2 uv2, float b, float a, float age) {
	float y = uv.x * 2.0 - 1.0;
	float s = abs(y) / 0.6;
	float v = max(length(uv2), 0.05);
	vec2 port = uv2 / v;
	vec2 fwd = vec2(port.y, -port.x);
	float side = y < 0.0 ? 1.0 : -1.0;   // across 0 is the port edge
	float t = 9.0 * age;
	float lam0 = 0.6405 * v * v;         // 2 pi v^2 / g, the transverse waves' length on the track, m
	vec4 dir;
	vec2 ph = wm_kelvin(clamp(s, 0.02, 1.0), 9.81 * t / v, dir);
	// diverging waves: short near the track (dropped under 1.5 m, two texels of the buffer), longest at the cusp
	// (dropped over 6 m: a fast boat's long waves are low, and as a normal alone they read as flat patches)
	float lam_d = lam0 * dir.x * dir.x;
	float wd = smoothstep(1.5, 3.5, lam_d) * (1.0 - smoothstep(6.0, 12.0, lam_d));
	vec2 d = wd * sin(ph.x) * (dir.x * fwd + side * dir.y * port);
	// transverse waves: across the track, a slow boat's only (longer ones as above), from one length behind the bow
	float wt = 0.35 * (1.0 - smoothstep(6.0, 14.0, lam0)) * smoothstep(0.0, 6.28, 9.81 * t / v);
	d += wt * sin(ph.y) * (dir.z * fwd + side * dir.w * port);
	// the waves spread: lower with the distance behind, gone as the ribbon ends
	float env = (1.0 - smoothstep(0.35, 0.9, age)) / sqrt(1.0 + v * t / 8.0);
	// nothing beyond the edge (the outer vertices reach as far as the spray), nor on a ribbon narrower than the
	// buffer can carry (half width 0.25 m / b under two texels: a fast, slender hull's)
	float wide = 1.0 - smoothstep(0.1, 0.25, b);
	return vec3(d * env, a * wide * (1.0 - smoothstep(1.0, 1.3, s)));
}
