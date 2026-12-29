#include "draw.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// MARK: Shapes

static inline Color mix(Color under, Color over, int a) { // a: 0 to 16
    if (a >= 16) return over;
    int r = under & 31, g = under >> 5 & 31, b = under >> 10 & 31;
    r += (((over & 31) - r) * a + 8) >> 4;
    g += (((over >> 5 & 31) - g) * a + 8) >> 4;
    b += (((over >> 10 & 31) - b) * a + 8) >> 4;
    return 0x8000 | b << 10 | g << 5 | r;
}

static inline void dot(Screen *s, int x, int y, Color c, int a) {
    if (a > 0 && (unsigned)x < WIDTH && (unsigned)y < HEIGHT) s->px[y * WIDTH + x] = mix(s->px[y * WIDTH + x], c, a);
}

void draw_fill(Screen *s, int x, int y, int w, int h, Color c) {
    for (int j = y < 0 ? 0 : y; j < y + h && j < HEIGHT; j++)
        for (int i = x < 0 ? 0 : x; i < x + w && i < WIDTH; i++) s->px[j * WIDTH + i] = c;
}

enum { ROUND = 11 };
static uint8_t outer[ROUND][ROUND], inner[ROUND][ROUND]; // how much of each corner pixel is inside

static void make_corners(void) {
    // Counted in quarter pixels; the edge is one and a half pixels wide
    for (int y = 0; y < ROUND; y++) for (int x = 0; x < ROUND; x++) for (int k = 0; k < 16; k++) {
        int dx = ROUND * 8 - (x * 8 + k % 4 * 2 + 1), dy = ROUND * 8 - (y * 8 + k / 4 * 2 + 1), d = dx * dx + dy * dy;
        outer[y][x] += d <= ROUND * 8 * ROUND * 8;
        inner[y][x] += d <= (ROUND * 8 - 12) * (ROUND * 8 - 12);
    }
}

static void box(Screen *s, int x, int y, int w, int h, Color fill, Color edge, Color shade, int depth) {
    for (int j = 0; j < h; j++) {
        int v = j < h - 1 - j ? j : h - 1 - j;
        Color in = j >= h - 1 - depth ? shade : fill;
        for (int i = 0; i < w; i++) {
            int u = i < w - 1 - i ? i : w - 1 - i, near = u < v ? u : v;
            if (u < ROUND && v < ROUND) {
                dot(s, x + i, y + j, edge, outer[v][u]);
                dot(s, x + i, y + j, in, inner[v][u]);
            } else {
                dot(s, x + i, y + j, near ? in : edge, 16);
                if (near == 1) dot(s, x + i, y + j, edge, 8);
            }
        }
    }
}

void draw_box(Screen *s, int x, int y, int w, int h, Color fill, Color edge) { box(s, x, y, w, h, fill, edge, fill, 0); }

void draw_button(Screen *s, int x, int y, int w, int h, bool main) {
    if (main) box(s, x, y, w, h, RGB(0xFFDF6B), RGB(0xE0A92F), RGB(0xF3C23F), 3);
    else box(s, x, y, w, h, RGB(0xFFFFFF), RGB(0xDB8D8A), RGB(0xFBE3E1), 3);
}

void draw_tail(Screen *s, int x, int y, Color fill, Color edge) {
    for (int j = -7; j <= 7; j++) {
        int out = 7 - abs(j);
        draw_fill(s, x - out, y + j, out + 2, 1, fill);
        dot(s, x - out, y + j, edge, 16);
        dot(s, x - out + 1, y + j, edge, 8);
    }
}

// MARK: Pictures

bool picture_load(Picture *p, const char *root, const char *name) {
    char path[128];
    uint16_t size[2];
    uint32_t clear;
    snprintf(path, sizeof path, "%s/art/%s.bin", root, name);
    FILE *f = fopen(path, "rb");
    if (!f) return false;
    bool ok = fread(size, 2, 2, f) == 2 && fread(&clear, 4, 1, f) == 1;
    if (ok) {
        size_t n = size[0] * size[1];
        *p = (Picture){ size[0], size[1], malloc(n * 2), clear ? malloc(n) : NULL };
        ok = p->px && (p->opacity || !clear) && fread(p->px, 2, n, f) == n && (!clear || fread(p->opacity, 1, n, f) == n);
    }
    fclose(f);
    return ok;
}

void draw_picture(Screen *s, const Picture *p, int x, int y) {
    if (!p->opacity && x == 0 && p->w == WIDTH && y >= 0 && y + p->h <= HEIGHT) { memcpy(&s->px[y * WIDTH], p->px, p->w * p->h * 2); return; }
    for (int j = 0; j < p->h; j++)
        for (int i = 0; i < p->w; i++) dot(s, x + i, y + j, p->px[j * p->w + i], p->opacity ? p->opacity[j * p->w + i] : 16);
}

// MARK: Text

typedef struct { uint16_t code; int8_t x, y; uint8_t w, h, advance, empty; uint32_t at; } Glyph;
typedef struct { FILE *file; int count; long bits; Glyph *glyphs; uint8_t **loaded; } Letters;
static Letters letters[FONT_COUNT];
static const int sizes[FONT_COUNT] = { 36, 26, 19, 15, 13 };
static size_t held;

bool draw_load(const char *root) {
    make_corners();
    for (int i = 0; i < FONT_COUNT; i++) {
        Letters *l = &letters[i];
        char path[128];
        uint16_t head[2];
        snprintf(path, sizeof path, "%s/font/%d.bin", root, sizes[i]);
        l->file = fopen(path, "rb");
        if (!l->file || fread(head, 2, 2, l->file) != 2) return false;
        l->count = head[1];
        l->bits = 4 + l->count * (long)sizeof(Glyph);
        l->glyphs = malloc(l->count * sizeof(Glyph));
        l->loaded = calloc(l->count, sizeof(uint8_t *));
        if (!l->glyphs || !l->loaded || fread(l->glyphs, sizeof(Glyph), l->count, l->file) != (size_t)l->count) return false;
    }
    return true;
}

static int next_code(const char **t) {
    const unsigned char *u = (const unsigned char *)*t;
    int c = *u++, more = c >= 0xF0 ? 3 : c >= 0xE0 ? 2 : c >= 0xC0 ? 1 : 0;
    if (more) c &= 0x3F >> more;
    while (more-- && (*u & 0xC0) == 0x80) c = c << 6 | (*u++ & 0x3F);
    *t = (const char *)u;
    return c;
}

static int find(const Letters *l, int code) {
    int low = 0, high = l->count - 1;
    while (low <= high) {
        int mid = (low + high) / 2, c = l->glyphs[mid].code;
        if (c == code) return mid;
        if (c < code) low = mid + 1; else high = mid - 1;
    }
    return -1;
}

// Letters are read from the card the first time they're needed.
static const uint8_t *bits_of(Letters *l, int i) {
    if (l->loaded[i]) return l->loaded[i];
    size_t size = (l->glyphs[i].w * l->glyphs[i].h + 1) / 2;
    if (held + size > 600 * 1024) {
        for (int f = 0; f < FONT_COUNT; f++) for (int k = 0; k < letters[f].count; k++) { free(letters[f].loaded[k]); letters[f].loaded[k] = NULL; }
        held = 0;
    }
    uint8_t *bits = malloc(size);
    if (!bits) return NULL;
    if (fseek(l->file, l->bits + l->glyphs[i].at, SEEK_SET) || fread(bits, 1, size, l->file) != size) { free(bits); return NULL; }
    held += size;
    return l->loaded[i] = bits;
}

int font_line(Font f) { return sizes[f] * 9 / 8 + 1; }

static int width_of(Font f, const char *t, const char *end) {
    int w = 0;
    while (*t && t < end) {
        int code = next_code(&t);
        if (code == 1) continue;
        int i = find(&letters[f], code);
        w += i < 0 ? sizes[f] * 3 / 4 : letters[f].glyphs[i].advance;
    }
    return w;
}

int text_width(Font f, const char *t) { return width_of(f, t, t + strlen(t)); }

static void write(Screen *s, Font f, int x, int y, const char *t, const char *end, Color c) {
    Letters *l = &letters[f];
    int base = y + sizes[f] * 15 / 16;
    const Color usual = c;
    while (*t && t < end) {
        int code = next_code(&t), i = find(l, code);
        if (code == 1) { c = c == usual ? RGB(0xCF3226) : usual; continue; }
        if (i < 0) {
            // A character the font doesn't have
            int w = sizes[f] * 3 / 4;
            for (int k = 1; k < w - 1; k++) { dot(s, x + k, base, c, 16); dot(s, x + k, base - w, c, 16); dot(s, x + 1, base - k, c, 16); dot(s, x + w - 2, base - k, c, 16); }
            x += w;
            continue;
        }
        const Glyph *g = &l->glyphs[i];
        const uint8_t *bits = g->w ? bits_of(l, i) : NULL;
        for (int n = 0; bits && n < g->w * g->h; n++) {
            int a = bits[n / 2] >> (n % 2 * 4) & 15;
            if (a) dot(s, x + g->x + n % g->w, base + g->y + n / g->w, c, a + (a > 7));
        }
        x += g->advance;
    }
}

void draw_text(Screen *s, Font f, int x, int y, const char *t, Color c) { write(s, f, x, y, t, t + strlen(t), c); }
void draw_center(Screen *s, Font f, int x, int y, const char *t, Color c) { draw_text(s, f, x - text_width(f, t) / 2, y, t, c); }

void draw_title(Screen *s, int x, int y, const char *t, Color c) {
    for (int dy = -2; dy <= 3; dy++) for (int dx = -2; dx <= 2; dx++) if (abs(dx) + abs(dy) < 5 && (dx || dy)) draw_center(s, TITLE, x + dx, y + dy, t, RGB(0xFFFFFF));
    draw_center(s, TITLE, x, y, t, c);
}

typedef struct { const char *from, *to; } Part;

// Breaks at spaces, or inside a word that's too long for a line.
static int wrap(Font f, const char *t, int w, Part *parts, int most) {
    int n = 0;
    while (*t && n < most) {
        while (*t == ' ') t++;
        const char *from = t, *space = NULL, *end = t;
        while (*t) {
            const char *after = t;
            next_code(&after);
            if (*t == ' ') space = t;
            if (width_of(f, from, after) > w && end > from) break;
            end = t = after;
        }
        if (*t && space && space > from) end = t = space;
        parts[n++] = (Part){ from, end };
    }
    return *t ? most + 1 : n;
}

void draw_lines(Screen *s, int x, int y, int w, int h, const Line *lines, int count) {
    enum { MOST = 5 };
    Part parts[4][MOST];
    int n[4];
    Font font[4];
    if (count > 4) count = 4;
    for (int less = 0; ; less++) {
        int total = 0;
        bool fits = true;
        for (int i = 0; i < count; i++) {
            font[i] = lines[i].font + less > SMALL ? SMALL : lines[i].font + less;
            n[i] = wrap(font[i], lines[i].text, w, parts[i], MOST);
            if (n[i] > MOST) { fits = false; n[i] = MOST; }
            // Next to other text, anything above SMALL is one line; a text by itself may wrap at any size
            if (count > 1 && font[i] < LARGE && n[i] > 1) fits = false;
            total += n[i] * font_line(font[i]);
        }
        if ((!fits || total > h) && less < SMALL) continue;
        // Still too long: the end of the longest text goes
        while (total > h) {
            int longest = 0;
            for (int i = 1; i < count; i++) if (n[i] >= n[longest]) longest = i;
            if (n[longest] <= 1) break;
            n[longest]--;
            total -= font_line(font[longest]);
        }
        y += (h - total) / 2;
        break;
    }
    for (int i = 0; i < count; i++) for (int k = 0; k < n[i]; k++) {
        write(s, font[i], x + (w - width_of(font[i], parts[i][k].from, parts[i][k].to)) / 2, y, parts[i][k].from, parts[i][k].to, lines[i].color);
        y += font_line(font[i]);
    }
}
