#if defined(VERTEX)

#if __VERSION__ >= 130
#define COMPAT_VARYING out
#define COMPAT_ATTRIBUTE in
#define COMPAT_TEXTURE texture
#else
#define COMPAT_VARYING varying
#define COMPAT_ATTRIBUTE attribute
#define COMPAT_TEXTURE texture2D
#endif

#ifdef GL_ES
#define COMPAT_PRECISION mediump
#else
#define COMPAT_PRECISION
#endif

uniform   mat4 MVPMatrix;
COMPAT_ATTRIBUTE vec2 VertexCoord;
COMPAT_ATTRIBUTE vec2 TexCoord;
COMPAT_ATTRIBUTE vec4 COLOR;
COMPAT_VARYING   vec2 v_tex;
COMPAT_VARYING   vec4 v_col;

void main(void)
{
	gl_Position = MVPMatrix * vec4(VertexCoord.xy, 0.0, 1.0);
	v_tex       = TexCoord;
	v_col       = COLOR;
}

#elif defined(FRAGMENT)

#if __VERSION__ >= 130
#define COMPAT_VARYING in
#define COMPAT_TEXTURE texture
#ifdef GL_ES
out mediump vec4 FragColor;
#else
out vec4 FragColor;
#endif
#else
#define COMPAT_VARYING varying
#define FragColor gl_FragColor
#define COMPAT_TEXTURE texture2D
#endif

#ifdef GL_ES
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif
#define COMPAT_PRECISION mediump
#else
#define COMPAT_PRECISION
#endif

COMPAT_VARYING   vec4      v_col;
COMPAT_VARYING   vec2      v_tex;

uniform   sampler2D u_tex;
uniform   COMPAT_PRECISION vec2      textureSize;
uniform   COMPAT_PRECISION float     ecranX0;
uniform   COMPAT_PRECISION float     ecranY0;
uniform   COMPAT_PRECISION float     ecranX1;
uniform   COMPAT_PRECISION float     ecranY1;
uniform   COMPAT_PRECISION float     rayon;
uniform   COMPAT_PRECISION float     bande;
uniform   COMPAT_PRECISION float     flou;
uniform   COMPAT_PRECISION float     force;
uniform   COMPAT_PRECISION float     retrait;

vec4 lire(vec2 px)
{
	return COMPAT_TEXTURE(u_tex, vec2(px.x / textureSize.x, 1.0 - px.y / textureSize.y));
}

vec3 flouAutour(vec2 m, float rayonFlou, vec2 s0, vec2 s1)
{
	m = clamp(m, s0, s1);
	vec3 somme = vec3(0.0);
	for (int i = 0; i < 16; i++)
	{
		float fi = float(i);
		float r = sqrt((fi + 0.5) / 16.0) * rayonFlou;
		float a = fi * 2.39996;
		somme += lire(clamp(m + vec2(cos(a), sin(a)) * r, s0, s1)).rgb;
	}
	return somme / 16.0;
}

void main(void)
{
	vec2 px = vec2(v_tex.x, 1.0 - v_tex.y) * textureSize;
	vec3 base = lire(px).rgb;

	vec2 r0 = vec2(ecranX0, ecranY0) * textureSize;
	vec2 r1 = vec2(ecranX1, ecranY1) * textureSize;
	vec2 centre = (r0 + r1) * 0.5;
	vec2 demi = (r1 - r0) * 0.5;
	float largeur = r1.x - r0.x;
	float rc = min(rayon * largeur, min(demi.x, demi.y));
	float bandePx = max(bande * largeur, 1.0);

	vec2 d = px - centre;
	vec2 sg = vec2(d.x < 0.0 ? -1.0 : 1.0, d.y < 0.0 ? -1.0 : 1.0);
	vec2 q = abs(d) - (demi - vec2(rc));
	float dist = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - rc;

	if (dist <= 0.0 || dist >= bandePx || force <= 0.0)
	{
		FragColor = vec4(base, 1.0);
		return;
	}

	vec2 n;
	if (q.x > 0.0 && q.y > 0.0)
		n = sg * normalize(q);
	else if (q.x > q.y)
		n = vec2(sg.x, 0.0);
	else
		n = vec2(0.0, sg.y);

	float t = dist / bandePx;
	vec2 s0 = r0 + vec2(retrait * largeur);
	vec2 s1 = r1 - vec2(retrait * largeur);
	float rayonFlou = flou * largeur * (0.5 + t);
	vec3 reflet = flouAutour(px - n * (2.0 * dist + retrait * largeur), rayonFlou, s0, s1);
	float coins = 1.0 - 1.2 * abs(n.x * n.y);
	float w = max(force * pow(1.0 - t, 1.5) * coins, 0.0);

	vec3 res = 1.0 - (1.0 - base) * (1.0 - reflet * w);
	FragColor = vec4(res, 1.0);
}
#endif
