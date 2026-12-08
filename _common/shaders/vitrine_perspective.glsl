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
uniform   COMPAT_PRECISION float     haut;
uniform   COMPAT_PRECISION float     lointain;
uniform   COMPAT_PRECISION float     miroir;

void main(void)
{
	float k = clamp(haut, 0.05, 1.0);
	float Y = v_tex.y;
	float w = k + (1.0 - k) * Y;
	float u = 0.5 + (v_tex.x - 0.5) / w;
	float v = Y / (k + (1.0 - k) * Y);
	float us = (miroir > 0.5) ? 1.0 - u : u;
	vec4 c = vec4(0.0);
	if (u >= 0.0 && u <= 1.0)
	{
		c = COMPAT_TEXTURE(u_tex, vec2(us, v));
		c.rgb *= 1.0 - lointain * (1.0 - v);
		float bord = min(u, 1.0 - u) / max(fwidth(u), 0.0001);
		c *= clamp(bord, 0.0, 1.0);
	}
	FragColor = c * v_col;
}
#endif
