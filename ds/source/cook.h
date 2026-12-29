// "Cook up a word": new words made of Hanja from words already met. The same rules as Hanja.swift in the iPhone app.
#pragma once
#include "srs.h"

typedef struct { const char *character, *sound, *meaning; } Block; // 給, 급, "give"; the meaning is "" without a label

typedef struct {
    const char *ko, *meaning, *sentence, *translation; // the sentences are "" if there are none
    Block blocks[4];
    int count, known; // `known` is the block already met
    const char *source; // the learner's word it's in
    const char *choices[4];
    int right;
} Recipe;

bool cook_load(const char *root); // the folder with recipes/
int cook_blocks(const char *ko, const char *meaning, Block out[8]);
void cook_done(const char *ko); // won't come again
// `first` are places in Library.words to start from; the other words already started come after them.
int cook_recipes(const Library *l, const int *first, int first_count, Recipe *out, int limit, unsigned seed);
