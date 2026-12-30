// What game.c shares with the verb grill: the pictures, the buttons and the ink.
#pragma once
#include "game.h"

#define INK RGB(0x4A2A26)
#define SOFT RGB(0x8A5B56)
#define RED RGB(0xCF3226)
#define WHITE RGB(0xFFFFFF)
#define EDGE RGB(0xDB8D8A)

enum { ANIMALS = 6, DISHES = 4 };
typedef enum { NORMAL, HAPPY, PUZZLED } Mood;
extern Picture street, counter, worktop, pan_open, plate[DISHES][3], big[DISHES][3], animal[ANIMALS][3];
extern bool save_failed;

typedef struct { int x, y, w, h; } Area;
bool hit(const Input *in, Area a);
unsigned number_of(const char *ko); // the same for a word every time, for its animal and dish
void sign(const char *t);
void button(Area a, const char *t, bool main);
void button_with(Area a, const Picture *p, const char *t, bool main);
void play(Sound sound); // whatever changes on a touch without a sound of its own gets a tap
bool ink(const Input *in); // draws with the pen on the ticket; true if something changed
void ink_lift(void);

// The verb grill, from its menu until it's closed.
typedef struct {
    bool draw, top, bottom; // everything has to be drawn, or a screen was changed and has to be shown
    bool settle;            // coins were earned and answers given: time to save
    bool closed;
} GrillStep;
bool grill_load(const char *art, const char *card); // no card, no saving
void grill_open(const Library *l, unsigned seed);
GrillStep grill_step(const Input *in);
void grill_draw_top(void);
void grill_draw_bottom(void);
bool grill_can_leave(void); // there's something to leave: START asks first
bool grill_is_writing(void);
int grill_settle(void); // saves how it went, and returns the coins earned since the last time
const char *grill_view(void);
int grill_right(void); // the place of the right answer, for tests
