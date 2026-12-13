// Invoke with test_nanovg_glyphs.py. The EGL pbuffer never creates a window.
// Render actual embedded NanoVG ESSL against the engine's R8 SDF glyph format.
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>
#include "Shader/nanovg/fs_nanovg_fill.bin.h"
#include "Shader/nanovg/vs_nanovg_fill.bin.h"
#include "font/coverage_sdf.h"
#define STB_TRUETYPE_IMPLEMENTATION
#include "stb/stb_truetype.h"

static void check(bool ok, const char *why) {
	if (!ok) {
		fprintf(stderr, "FAIL %s EGL=%x GL=%x\n", why, eglGetError(), glGetError());
		std::exit(1);
	}
}

static std::string load(const char *file) {
	std::ifstream fs(file, std::ios::binary);
	check(fs.good(), file);
	return {std::istreambuf_iterator<char>(fs), {}};
}

template <size_t N> static GLuint shader(GLenum type, const uint8_t (&embedded)[N]) {
	// bgfx prepends binary reflection data to the null-terminated ESSL payload.
	const std::string bytes(reinterpret_cast<const char *>(embedded), N);
	auto start = bytes.find("precision ");
	check(start != std::string::npos && bytes.find(char(0), start) != std::string::npos, "embedded ESSL");
	GLuint s = glCreateShader(type);
	const char *strings[] = {"#version 300 es\n", bytes.c_str() + start};
	glShaderSource(s, 2, strings, nullptr);
	glCompileShader(s);
	GLint ok = 0;
	glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
	if (!ok) {
		char msg[4096];
		glGetShaderInfoLog(s, sizeof(msg), nullptr, msg);
		fprintf(stderr, "%s\n", msg);
	}
	check(ok, "compile shader");
	return s;
}

int main(int argc, char **argv) {
	check(argc == 2, "expected Sarasa font path");
	EGLDisplay dpy = eglGetDisplay(EGL_DEFAULT_DISPLAY);
	if (dpy == EGL_NO_DISPLAY || !eglInitialize(dpy, nullptr, nullptr)) {
		fprintf(stderr, "No EGL display available (0x%x)\n", eglGetError());
		return 77;
	}
	EGLConfig cfg{};
	EGLint count;
	const EGLint opts[] = {EGL_RED_SIZE,
	                       8,
	                       EGL_GREEN_SIZE,
	                       8,
	                       EGL_BLUE_SIZE,
	                       8,
	                       EGL_ALPHA_SIZE,
	                       8,
	                       EGL_SURFACE_TYPE,
	                       EGL_PBUFFER_BIT,
	                       EGL_RENDERABLE_TYPE,
	                       EGL_OPENGL_ES3_BIT,
	                       EGL_NONE};
	check(eglChooseConfig(dpy, opts, &cfg, 1, &count), "eglChooseConfig");
	if (count == 0) {
		fprintf(stderr, "No ES3 RGBA8 pbuffer config available\n");
		return 77;
	}
	const EGLint sopts[] = {EGL_WIDTH, 480, EGL_HEIGHT, 96, EGL_NONE};
	const EGLint copts[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
	EGLSurface surface = eglCreatePbufferSurface(dpy, cfg, sopts);
	EGLContext ctx = eglCreateContext(dpy, cfg, EGL_NO_CONTEXT, copts);
	check(surface != EGL_NO_SURFACE && ctx != EGL_NO_CONTEXT, "create ES3 pbuffer and context");
	check(eglMakeCurrent(dpy, surface, surface, ctx), "eglMakeCurrent");
	printf("%s %s\n", glGetString(GL_VERSION), glGetString(GL_RENDERER));
	GLuint program = glCreateProgram();
	glAttachShader(program, shader(GL_VERTEX_SHADER, vs_nanovg_fill_essl));
	glAttachShader(program, shader(GL_FRAGMENT_SHADER, fs_nanovg_fill_essl));
	glLinkProgram(program);
	GLint linked;
	glGetProgramiv(program, GL_LINK_STATUS, &linked);
	check(linked, "link shader");
	glUseProgram(program);
	auto u = [program](const char *name) { return glGetUniformLocation(program, name); };
	glUniform4f(u("u_viewSize"), 480, 96, 0, 0);
	glUniform4f(u("u_halfTexel"), 0, 0, 0, 0);
	glUniform4f(u("u_scissorExtScale"), 1, 1, 1, 1);
	// NanoVG 64 px text, no blur, NSVG_SHADER_TEXTSDF mode.
	glUniform4f(u("u_params"), .009f, .684f, 0, 4);
	glUniform4f(u("u_innerCol"), 1, .8f, .4f, 1);
	glUniform1i(u("s_tex"), 0);
	glViewport(0, 0, 480, 96);
	glClearColor(0, 0, 0, 0);
	glClear(GL_COLOR_BUFFER_BIT);
	GLuint texture;
	glGenTextures(1, &texture);
	glBindTexture(GL_TEXTURE_2D, texture);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
	glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
	std::vector<uint8_t> zeros(2048 * 2048);
	glTexImage2D(GL_TEXTURE_2D, 0, GL_R8, 2048, 2048, 0, GL_RED, GL_UNSIGNED_BYTE, zeros.data());
	GLint alpha;
	glGetTexParameteriv(GL_TEXTURE_2D, GL_TEXTURE_SWIZZLE_A, &alpha);
	check(alpha == GL_ALPHA, "unexpected alpha swizzle");
	printf("Texture GL_R8 2048x2048, alpha swizzle GL_ALPHA, no mipmaps\n");
	auto data = load(argv[1]);
	stbtt_fontinfo font{};
	check(stbtt_InitFont(&font, (const unsigned char *)data.data(), 0), "load Sarasa");
	float scale = stbtt_ScaleForPixelHeight(&font, 64);
	GLuint buffer;
	glGenBuffers(1, &buffer);
	glBindBuffer(GL_ARRAY_BUFFER, buffer);
	GLint a = glGetAttribLocation(program, "a_position"), b = glGetAttribLocation(program, "a_texcoord0");
	glEnableVertexAttribArray(a);
	glEnableVertexAttribArray(b);
	glVertexAttribPointer(a, 2, GL_FLOAT, GL_FALSE, 16, nullptr);
	glVertexAttribPointer(b, 2, GL_FLOAT, GL_FALSE, 16, (void *)8);
	int index = 0, solid = 0;
	// Chinese strokes and an ASCII control. Match TrueTypeFont::bakeGlyphAlpha
	// and its 8 px SDF padding at the default 64 px bake size.
	for (int ch : {0x54c8, 0x6c14, 0x65b9, 0x7a0b, 0x41}) {
		check(stbtt_FindGlyphIndex(&font, ch) != 0, "missing test glyph");
		int l, t, r, bt;
		stbtt_GetCodepointBitmapBox(&font, ch, scale, scale, &l, &t, &r, &bt);
		int w = r - l + 16, h = bt - t + 16;
		check(w > 16 && w <= 96 && h > 16 && h <= 96, "glyph dimensions");
		std::vector<uint8_t> bitmap(w * h);
		stbtt_MakeCodepointBitmap(&font, bitmap.data() + 8 * w + 8, w - 16, h - 16, w, scale, scale, ch);
		auto sdf = bgfx::buildCoverageSDF(bitmap.data(), w, h);
		int tx = 8 + index * 96, ty = 8;
		glTexSubImage2D(GL_TEXTURE_2D, 0, tx, ty, w, h, GL_RED, GL_UNSIGNED_BYTE, sdf.data());
		float U = tx / 2048.f, V = ty / 2048.f, R = (tx + w) / 2048.f, B = (ty + h) / 2048.f;
		float x = 96 * index + (96 - w) / 2, y = (96 - h) / 2;
		float pos[] = {x, y, U, V, x + w, y, R, V, x, y + h, U, B, x + w, y + h, R, B};
		glBufferData(GL_ARRAY_BUFFER, sizeof(pos), pos, GL_STATIC_DRAW);
		glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
		std::vector<uint8_t> pixels(4 * w * h);
		glReadPixels((int)x, 96 - (int)y - h, w, h, GL_RGBA, GL_UNSIGNED_BYTE, pixels.data());
		check(glGetError() == 0, "draw and read back");
		// Compare the thresholded output against the CPU 3x3 filter. The
		// readback uses a bottom-left origin, while the bitmap is top-down.
		int ink = 0, clear = 0, reference = 0, diff = 0;
		for (int i = 0; i < w * h; ++i) {
			auto p = pixels[4 * i + 3];
			ink += p >= 128;
			clear += p == 0;
			int gx = i % w, gy = h - 1 - i / w, sum = 0;
			for (int j = -1; j <= 1; ++j)
				for (int k = -1; k <= 1; ++k)
					if (gx + k >= 0 && gx + k < w && gy + j >= 0 && gy + j < h)
						sum += sdf[(gy + j) * w + gx + k];
			bool ref = sum >= 0.684f * 9 * 255;
			reference += ref;
			diff += ref != (p >= 128);
		}
		printf("U+%04X %dx%d ink-mask=%d/%d transparent=%d CPU-mask=%d different=%d\n", ch, w, h, ink, w * h,
		       clear, reference, diff);
		// Let fixed-point sampler rounding affect at most 5% of the mask.
		if (ink == w * h && clear == 0)
			++solid;
		else
			check(ink > 20 && clear > w * h / 3 && diff <= w * h / 20, "shape mismatch");
		++index;
	}
	printf("%d/%d solid rectangles\n", solid, index);
	eglMakeCurrent(dpy, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
	eglDestroyContext(dpy, ctx);
	eglDestroySurface(dpy, surface);
	eglTerminate(dpy);
	return solid ? 2 : 0;
}
