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
uniform   COMPAT_PRECISION float     hauteurEcran;
uniform   COMPAT_PRECISION float     zoneHaut;
uniform   COMPAT_PRECISION float     zoneBas;
uniform   COMPAT_PRECISION float     fondu;
uniform   COMPAT_PRECISION float     inverserY;

void main(void)
{
	vec4 c = COMPAT_TEXTURE(u_tex, v_tex);
	float y = gl_FragCoord.y / max(hauteurEcran, 1.0);
	if (inverserY < 0.5)
		y = 1.0 - y;
	float f = max(fondu, 0.001);
	float a = smoothstep(zoneHaut, zoneHaut + f, y) * (1.0 - smoothstep(zoneBas - f, zoneBas, y));
	FragColor = c * v_col * a;
}
#endif
