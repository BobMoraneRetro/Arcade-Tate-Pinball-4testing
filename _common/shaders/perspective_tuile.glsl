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
COMPAT_VARYING   vec2 v_pos;

void main(void)
{
	gl_Position = MVPMatrix * vec4(VertexCoord.xy, 0.0, 1.0);
	v_tex       = TexCoord;
	v_col       = COLOR;
	v_pos       = VertexCoord;
}

#elif defined(FRAGMENT)

#extension GL_OES_standard_derivatives : enable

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
COMPAT_VARYING   vec2      v_pos;

uniform   sampler2D u_tex;
uniform   COMPAT_PRECISION vec2      outputSize;
uniform   COMPAT_PRECISION vec2      outputOffset;
uniform   COMPAT_PRECISION float     angle;
uniform   COMPAT_PRECISION float     recul;
uniform   COMPAT_PRECISION float     rayon;
uniform   COMPAT_PRECISION float     ombre;
uniform   COMPAT_PRECISION float     largeurEcran;
uniform   COMPAT_PRECISION float     bascule;
uniform   COMPAT_PRECISION float     eclat;
uniform   COMPAT_PRECISION float     reflet;
uniform   COMPAT_PRECISION float     cisaille;
uniform   COMPAT_PRECISION float     miroir;
uniform   COMPAT_PRECISION float     longueurReflet;
uniform   COMPAT_PRECISION float     bordure;
uniform   COMPAT_PRECISION float     fonduGauche;
uniform   COMPAT_PRECISION float     gris;
uniform   COMPAT_PRECISION float     argent;
uniform   COMPAT_PRECISION float     biseau;
uniform   COMPAT_PRECISION float     teinteR;
uniform   COMPAT_PRECISION float     teinteG;
uniform   COMPAT_PRECISION float     teinteB;

void main(void)
{
	vec2 taille = max(abs(outputSize), vec2(1.0));
	vec2 px = v_pos - outputOffset;
	vec2 demi = taille * 0.5;

	vec2 dpx = dFdx(px), dpy = dFdy(px);
	vec2 dtx = dFdx(v_tex), dty = dFdy(v_tex);
	float det = dpx.x * dpy.y - dpx.y * dpy.x;
	mat2 J = mat2(1.0 / taille.x, 0.0, 0.0, 1.0 / taille.y);
	if (abs(det) > 0.0001)
		J = mat2(dtx, dty) * mat2(dpy.y, -dpx.y, -dpy.x, dpx.x) / det;

	float echelle = dFdx(px.x);
	float centreX = gl_FragCoord.x + (abs(echelle) > 0.0001 ? (demi.x - px.x) / echelle : 0.0);
	float cote = (centreX < largeurEcran * 0.5) ? -1.0 : 1.0;
	float distCentre = (centreX - largeurEcran * 0.5) / (largeurEcran * 0.5);
	float decalage = clamp(distCentre, -1.0, 1.0);
	float visible = 1.0 - smoothstep(0.86, 0.98, abs(distCentre));
	if (visible <= 0.0)
	{
		FragColor = vec4(0.0);
		return;
	}
	float sh = cisaille * clamp(decalage * 4.0, -1.0, 1.0) * (0.5 + 0.5 * abs(decalage));

	float a = radians(angle) * cote;
	float b = radians(bascule);
	float D = max(recul, 1.0);
	float Dp = D * demi.x;
	float ca = cos(a), sa = sin(a), cb = cos(b), sb = sin(b);
	mat3 Ry = mat3(ca, 0.0, sa,  0.0, 1.0, 0.0,  -sa, 0.0, ca);
	mat3 Rx = mat3(1.0, 0.0, 0.0,  0.0, cb, -sb,  0.0, sb, cb);
	mat3 R = Ry * Rx;
	vec3 n = R * vec3(0.0, 0.0, 1.0);
	float ajuste = D / max(D - abs(sa) - abs(sb) * demi.y / demi.x, 0.5);
	vec2 e = (px - demi) * ajuste;
	e.x *= 1.0 + abs(sh) * demi.y / demi.x;
	e.x -= sh * e.y;
	float bis = biseau * clamp(abs(decalage) * 4.0, 0.0, 1.0);
	if (bis > 0.0)
	{
		float versCentre = -cote;
		e.x *= 1.0 + bis;
		float u = clamp(0.5 + 0.5 * versCentre * e.x / demi.x, 0.0, 1.0);
		e.x -= versCentre * bis * (-e.y / demi.y) * u * demi.x;
	}
	vec3 rayonVue = vec3(e, Dp);
	float t = Dp * n.z / dot(n, rayonVue);
	vec3 P = t * rayonVue - vec3(0.0, 0.0, Dp);
	vec3 L = P * R;
	vec2 p = L.xy;

	float rc = rayon * min(taille.x, taille.y);
	vec2 q = abs(p) - (demi - vec2(rc));
	float dist = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - rc;
	float aa = max(fwidth(dist), 0.5);
	float couverture = clamp(0.5 - dist / aa, 0.0, 1.0);
	if (couverture <= 0.0)
	{
		FragColor = vec4(0.0);
		return;
	}

	vec2 tex = v_tex + J * (p + demi - px);
	vec4 c = COMPAT_TEXTURE(u_tex, tex);
	c.rgb *= 1.0 - ombre * clamp(P.z / demi.x, 0.0, 1.0);
	if (eclat > 0.0)
	{
		float u = ((p.x + demi.x) / taille.x + (p.y + demi.y) / taille.y) * 0.5;
		float d = u - reflet;
		float bande = exp(-d * d / 0.0006) * 0.7 + exp(-d * d / 0.00006);
		float trait = smoothstep(0.55, 0.95, c.a) * smoothstep(0.35, 0.6, max(c.r, c.g));
		float force = clamp(bande * eclat, 0.0, 1.0) * trait;
		c.rgb = mix(c.rgb, vec3(1.0, 1.0, 0.94), force);
	}
	if (bordure > 0.0)
	{
		float tY = clamp((p.y + demi.y) / taille.y, 0.0, 1.0);
		vec3 dore = mix(vec3(1.0, 0.94, 0.62), vec3(0.89, 0.59, 0.0), tY);
		if (argent > 0.0)
			dore = mix(dore, mix(vec3(0.86, 0.86, 0.88), vec3(0.42, 0.42, 0.45), tY), argent);
		if (teinteR + teinteG + teinteB > 0.0)
			dore = vec3(clamp(dot(dore, vec3(0.299, 0.587, 0.114)) / 0.86, 0.0, 1.0)) * vec3(teinteR, teinteG, teinteB);
		float dansBord = clamp(0.5 - (-dist - bordure) / aa, 0.0, 1.0);
		float lisere = clamp(0.5 - (-dist - bordure - 1.5) / aa, 0.0, 1.0) - dansBord;
		c.rgb = mix(c.rgb, vec3(0.0), lisere * 0.6);
		c.rgb = mix(c.rgb, dore, dansBord);
		c.a = max(c.a, dansBord);
	}
	if (miroir > 0.0)
	{
		float t = clamp((p.y + demi.y) / taille.y, 0.0, 1.0);
		float lg = max(longueurReflet, 0.05);
		float f = clamp(1.0 - t / lg, 0.0, 1.0);
		vec2 r = J * vec2(2.0 + 10.0 * t / lg, 0.0);
		vec2 rv = J * vec2(0.0, 2.0 + 10.0 * t / lg);
		vec4 flou = c * 0.2;
		flou += COMPAT_TEXTURE(u_tex, tex + r) * 0.2 + COMPAT_TEXTURE(u_tex, tex - r) * 0.2;
		flou += COMPAT_TEXTURE(u_tex, tex + rv) * 0.2 + COMPAT_TEXTURE(u_tex, tex - rv) * 0.2;
		c = flou;
		c.rgb *= 0.75;
		c.a *= miroir * f * sqrt(f);
	}
	c.a *= couverture;
	c.a *= visible;
	if (gris > 0.0)
		c.rgb = mix(c.rgb, vec3(dot(c.rgb, vec3(0.299, 0.587, 0.114))), gris);
	if (fonduGauche > 0.0)
		c.a *= smoothstep(0.0, fonduGauche, (p.x + demi.x) / taille.x);
	FragColor = c * v_col;
}
#endif
