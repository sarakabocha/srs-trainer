// A day at the stall: what's on the two screens and what happens when you touch them.
#pragma once
#include "draw.h"
#include "store.h"

typedef struct {
    bool a, b, x, y, start; // pressed just now
    bool touching, touched, lid; // held, pressed just now, closed
    int tx, ty;
} Input;

typedef struct {
    bool top, bottom; // what has to be shown again
    bool quit;
    bool stay_awake;  // closing the lid means something right now
} Changes;

typedef struct {
    const char *art;  // the folder with art/ and font/
    const char *card; // the folder with the word files, or NULL if there's no SD card
    long time; // seconds since 1970 by the DS's own clock, which has no time zone
    unsigned seed;
    Day today; // set by the game
} Setup;

extern Screen top_screen, bottom_screen;

bool game_start(const Setup *setup); // false if the art can't be read
Changes game_step(const Input *in, long time); // 60 times a second
const Library *game_library(void);
const char *game_view(void); // the name of the screen, for tests
