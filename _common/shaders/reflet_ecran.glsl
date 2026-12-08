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
uniform   COMPAT_PRECISION vec2      textureSize;
uniform   COMPAT_PRECISION float     ajuster;
uniform   COMPAT_PRECISION float     ecranX0;
uniform   COMPAT_PRECISION float     ecranY0;
uniform   COMPAT_PRECISION float     ecranX1;
uniform   COMPAT_PRECISION float     ecranY1;
uniform   COMPAT_PRECISION float     cadre;
uniform   COMPAT_PRECISION float     rayon;
uniform   COMPAT_PRECISION float     bande;
uniform   COMPAT_PRECISION float     flou;
uniform   COMPAT_PRECISION float     force;
uniform   COMPAT_PRECISION float     retrait;
uniform   COMPAT_PRECISION float     couleurR;
uniform   COMPAT_PRECISION float     couleurV;
uniform   COMPAT_PRECISION float     couleurB;
uniform   COMPAT_PRECISION float     lumiere;
uniform   COMPAT_PRECISION float     vitre;

vec2 r0;
vec2 r1;
float sensY;

vec4 lire(vec2 q)
{
	vec2 f = clamp((q - r0) / (r1 - r0), 0.0, 1.0);
	return COMPAT_TEXTURE(u_tex, vec2(f.x, sensY > 0.0 ? f.y : 1.0 - f.y));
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

vec3 ecran(vec3 a, vec3 b)
{
	return 1.0 - (1.0 - a) * (1.0 - b);
}

uniform   COMPAT_PRECISION float     tubeHX;
uniform   COMPAT_PRECISION float     tubeHY;
uniform   COMPAT_PRECISION float     bombeX;
uniform   COMPAT_PRECISION float     bombeY;
uniform   COMPAT_PRECISION float     ombre;
uniform   COMPAT_PRECISION float     ombreX;
uniform   COMPAT_PRECISION float     ombreY;
uniform   COMPAT_PRECISION float     eclat;
uniform   COMPAT_PRECISION float     teinte;
uniform   COMPAT_PRECISION float     arete;
uniform   COMPAT_PRECISION float     courbure;
uniform   COMPAT_PRECISION float     vivacite;

vec4 tube(vec2 px, vec2 taille)
{
	vec2 centre = taille * 0.5;
	vec2 h = vec2(tubeHX, tubeHY) * taille;
	float largeur = 2.0 * h.x;
	r0 = centre - h;
	r1 = centre + h;

	vec2 d = px - centre;
	vec2 sg = vec2(d.x < 0.0 ? -1.0 : 1.0, d.y < 0.0 ? -1.0 : 1.0);
	vec2 he = h - vec2(bombeX * largeur * (d.y / h.y) * (d.y / h.y), bombeY * largeur * (d.x / h.x) * (d.x / h.x));
	float rc = min(rayon * largeur, min(he.x, he.y));
	vec2 q = abs(d) - (he - vec2(rc));
	float dist = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - rc;
	bool coin = q.x > 0.0 && q.y > 0.0;
	vec2 n = coin ? sg * normalize(q) : (q.x > q.y ? vec2(sg.x, 0.0) : vec2(0.0, sg.y));

	float fw = max(fwidth(dist), 0.001);
	float couverture = clamp(0.5 - dist / fw, 0.0, 1.0);

	vec4 ecranCol = vec4(0.0);
	if (couverture > 0.0)
	{
		float di = min(dist, 0.0);
		if (courbure > 0.0)
		{
			vec2 f = clamp(mix(d / h, d / he, courbure) * 0.5 + 0.5, 0.0, 1.0);
			ecranCol = COMPAT_TEXTURE(u_tex, vec2(f.x, sensY > 0.0 ? f.y : 1.0 - f.y));
		}
		else
			ecranCol = lire(px);
		float L = (abs(n.x) * ombreX + abs(n.y) * ombreY) * taille.y * (1.0 - 0.5 * abs(n.x * n.y));
		float a = ombre * (1.0 - smoothstep(0.25 * L, L, -di)) + 0.25 * exp(di / 1.5);
		float vv = clamp(vivacite, 0.0, 1.0);
		float luma = dot(ecranCol.rgb, vec3(0.299, 0.587, 0.114));
		ecranCol.rgb = mix(vec3(luma), ecranCol.rgb, 1.0 + 0.8 * vv);
		ecranCol.rgb = clamp((ecranCol.rgb - 0.5) * (1.0 + 0.3 * vv) + 0.5, 0.0, 1.0);
		ecranCol.rgb *= 1.0 - clamp(a, 0.0, 1.0);
		if (couverture >= 1.0)
			return ecranCol * v_col;
	}

	float de = max(dist, 0.0);
	float lum = 24.0 / 255.0 + (12.0 / 255.0) * exp(-de / 1.5);
	float bordExt = min(min(px.x, taille.x - px.x), min(px.y, taille.y - px.y));
	lum *= mix(0.45, 1.0, clamp(bordExt, 0.0, 1.0));
	float hz = taille.y;
	vec2 coinOuv = h - vec2(bombeX, bombeY) * largeur - vec2(rc * 0.29);
	vec2 dc = abs(d);
	vec2 depart = vec2(centre.x - arete * largeur, centre.y);
	vec2 dir = normalize(coinOuv - depart);
	float perp = abs((dc.x - depart.x) * dir.y - (dc.y - depart.y) * dir.x) / hz;
	float bd = (d.x > 0.0 && d.y > 0.0) ? 1.0 : 0.0;
	float r = length(dc - centre) / hz;
	float ligne = exp(-(perp * perp) / (0.008 * 0.008));
	lum += eclat * mix((70.0 / 255.0) * ligne + (30.0 / 255.0) * exp(-(r * r) / (0.042 * 0.042)),
	                   (200.0 / 255.0) * ligne + (60.0 / 255.0) * exp(-(r * r) / (0.06 * 0.06)) + (40.0 / 255.0) * exp(-(r * r) / (0.21 * 0.21)),
	                   bd);
	vec3 plastique = vec3(clamp(lum, 0.0, 1.0) * teinte);

	float bandePx = max(bande * largeur, 1.0);
	if (force > 0.0 && de < bandePx)
	{
		float t = de / bandePx;
		vec2 s0 = r0 + vec2(retrait * largeur);
		vec2 s1 = r1 - vec2(retrait * largeur);
		vec3 reflet = flouAutour(px - n * (2.0 * de + retrait * largeur), flou * largeur * (0.5 + t), s0, s1);
		float w = max(force * pow(1.0 - t, 1.5) * (1.0 - 1.2 * abs(n.x * n.y)), 0.0);
		plastique = ecran(plastique, reflet * w);
	}
	return mix(vec4(plastique, 1.0), vec4(ecranCol.rgb, 1.0), couverture) * v_col;
}

void main(void)
{
	vec2 taille = max(abs(outputSize), vec2(1.0));
	vec2 px = v_pos - outputOffset;

	float g = dot(vec2(dFdx(v_tex.y), dFdy(v_tex.y)), vec2(dFdx(v_pos.y), dFdy(v_pos.y)));
	sensY = (g < 0.0) ? -1.0 : 1.0;

	if (cadre > 1.5)
	{
		FragColor = tube(px, taille);
		return;
	}

	r0 = vec2(ecranX0, ecranY0) * taille;
	r1 = vec2(ecranX1, ecranY1) * taille;
	if (ajuster > 0.5 && textureSize.x > 1.0 && textureSize.y > 1.0)
	{
		vec2 boite = r1 - r0;
		float av = textureSize.x / textureSize.y;
		vec2 dim = (av > boite.x / boite.y) ? vec2(boite.x, boite.x / av) : vec2(boite.y * av, boite.y);
		vec2 milieu = (r0 + r1) * 0.5;
		r0 = milieu - dim * 0.5;
		r1 = milieu + dim * 0.5;
	}
	vec2 centre = (r0 + r1) * 0.5;
	vec2 demi = (r1 - r0) * 0.5;
	float largeur = r1.x - r0.x;
	float rc = min(rayon * largeur, min(demi.x, demi.y));
	float bandePx = max(bande * largeur, 1.0);
	bool avecCadre = cadre > 0.5;

	vec2 d = px - centre;
	vec2 sg = vec2(d.x < 0.0 ? -1.0 : 1.0, d.y < 0.0 ? -1.0 : 1.0);
	vec2 q = abs(d) - (demi - vec2(rc));
	float dist = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - rc;
	bool carre = rc < 0.5;
	if (carre)
		dist = max(q.x, q.y);
	vec2 n;
	if (q.x > 0.0 && q.y > 0.0)
		n = sg * normalize(q);
	else if (q.x > q.y)
		n = vec2(sg.x, 0.0);
	else
		n = vec2(0.0, sg.y);

	float fw = max(fwidth(dist), 0.001);
	float couverture = clamp(0.5 - dist / fw, 0.0, 1.0);
	vec4 ecranCol = vec4(0.0);

	if (dist < 0.0 || (avecCadre && couverture > 0.0))
	{
		vec4 col = lire(px);
		if (!avecCadre)
		{
			float aa = clamp(-dist, 0.0, 1.0);
			FragColor = vec4(col.rgb, col.a * aa) * v_col;
			return;
		}
		float di = min(dist, 0.0);
		float ombreBord = clamp(1.0 + di / (0.025 * largeur), 0.0, 1.0);
		float diag = (d.x + d.y) / largeur + 0.25;
		float brillance = vitre * clamp(1.0 - abs(diag) / 0.12, 0.0, 1.0);
		col.rgb = col.rgb * (1.0 - 0.45 * ombreBord * ombreBord) + vec3(brillance);
		if (couverture >= 1.0)
		{
			FragColor = col * v_col;
			return;
		}
		ecranCol = col;
	}
	dist = max(dist, 0.0);

	if (dist >= bandePx + 1.0)
	{
		FragColor = vec4(0.0);
		return;
	}

	float t = clamp(dist / bandePx, 0.0, 1.0);

	vec2 s0 = r0 + vec2(retrait * largeur);
	vec2 s1 = r1 - vec2(retrait * largeur);
	float rayonFlou = flou * largeur * (0.5 + t);
	vec3 reflet;
	float coins;
	if (carre)
	{
		vec2 dehors = max(q, vec2(0.0));
		float ret = retrait * largeur;
		vec3 refletX = flouAutour(vec2(px.x - sg.x * (2.0 * dehors.x + ret), px.y), rayonFlou, s0, s1);
		if (dehors.y > 0.0 && dehors.x > 0.0)
		{
			vec3 refletY = flouAutour(vec2(px.x, px.y - sg.y * (2.0 * dehors.y + ret)), rayonFlou, s0, s1);
			vec2 c2 = dehors * dehors;
			reflet = mix(refletY, refletX, c2.x / (c2.x + c2.y));
		}
		else if (dehors.y > 0.0)
			reflet = flouAutour(vec2(px.x, px.y - sg.y * (2.0 * dehors.y + ret)), rayonFlou, s0, s1);
		else
			reflet = refletX;
		coins = 1.0 - 0.6 * clamp(min(dehors.x, dehors.y) / bandePx, 0.0, 1.0);
		vec2 e2 = dehors * dehors;
		t = clamp(sqrt(sqrt(e2.x * e2.x + e2.y * e2.y)) / bandePx, 0.0, 1.0);
	}
	else
	{
		reflet = flouAutour(px - n * (2.0 * dist + retrait * largeur), rayonFlou, s0, s1);
		coins = 1.0 - 1.2 * abs(n.x * n.y);
	}
	float w = max(force * pow(1.0 - t, 1.5) * coins, 0.0);
	float tBiseau = t;
	t = clamp(dist / bandePx, 0.0, 1.0);

	if (avecCadre)
	{
		float biseau = 0.3;
		float ndl = -n.y;
		float b = clamp(1.0 - tBiseau / biseau, 0.0, 1.0);
		float ombrage = 1.0 + lumiere * (tBiseau < biseau ? -ndl * b * 1.6 : ndl * 0.5);
		float e = (t - 0.97) / 0.02;
		float lisere = 0.10 * exp(-e * e) * lumiere / 0.35;
		vec3 plastique = clamp(vec3(couleurR, couleurV, couleurB) * ombrage + vec3(lisere), 0.0, 1.0);
		vec3 res = ecran(plastique, reflet * w);
		float aa = clamp(bandePx - dist, 0.0, 1.0);
		FragColor = mix(vec4(res, aa), vec4(ecranCol.rgb, 1.0), couverture) * v_col;
	}
	else
	{
		float lum = max(reflet.r, max(reflet.g, reflet.b));
		FragColor = vec4(reflet, clamp(w * lum * 1.5, 0.0, 1.0)) * v_col;
	}
}
#endif
