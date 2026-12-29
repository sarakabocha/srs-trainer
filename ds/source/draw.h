// Draws into a 256 x 192 picture in memory, so the same code runs on the DS and in the previews on the Mac.
#pragma once
#include <stdbool.h>
#include <stdint.h>

enum { WIDTH = 256, HEIGHT = 192 };
typedef uint16_t Color;
typedef struct { Color px[WIDTH * HEIGHT]; } Screen;
typedef struct { int w, h; Color *px; uint8_t *opacity; } Picture;

#define RGB(hex) ((Color)(0x8000 | ((((hex) & 255) * 31 + 127) / 255) << 10 | ((((hex) >> 8 & 255) * 31 + 127) / 255) << 5 | (((hex) >> 16 & 255) * 31 + 127) / 255))

typedef enum { HUGE_TEXT, TITLE, LARGE, BUTTON, SMALL, FONT_COUNT } Font;

bool draw_load(const char *root); // the folder with art/ and font/
bool picture_load(Picture *p, const char *root, const char *name);

void draw_fill(Screen *s, int x, int y, int w, int h, Color c);
void draw_box(Screen *s, int x, int y, int w, int h, Color fill, Color edge);
void draw_button(Screen *s, int x, int y, int w, int h, bool main);
void draw_tail(Screen *s, int x, int y, Color fill, Color edge); // points left from a box whose edge is at x
void draw_picture(Screen *s, const Picture *p, int x, int y);

int font_line(Font f);
int text_width(Font f, const char *t);
// Text between two \1 is red.
void draw_text(Screen *s, Font f, int x, int y, const char *t, Color c); // y is the top of the line
void draw_center(Screen *s, Font f, int x, int y, const char *t, Color c);
void draw_title(Screen *s, int x, int y, const char *t, Color c); // with a white rim

// Lines of text in the middle of a box. If they don't fit, the fonts get smaller and the text wraps.
typedef struct { const char *text; Font font; Color color; } Line;
void draw_lines(Screen *s, int x, int y, int w, int h, const Line *lines, int count);
