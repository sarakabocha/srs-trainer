// The week's story, overheard at the counter. story.tsv comes from the iPhone app or prepare_words.py.
#pragma once
#include "srs.h"

typedef struct {
    const char *speaker; // "" for narration
    const char *ko;      // the words to fill in are marked **like this**
    const char *en;
    const char *words[4]; // behind each blank, as in the word list
    int blanks;
} StoryLine;

typedef struct {
    const char *id, *title;
    bool done;  // finished on the iPhone, or here
    long heard; // when it was last heard here, or 0
    StoryLine *lines;
    int count;
} Scene;

typedef struct { Scene *scenes; int count; } Story;

// Also reads log.tsv, for the scenes heard and the words cooked here.
bool story_load(Story *s, const char *folder);
// The next part if all its words have been met. When there's no new one, the one heard longest ago.
Scene *story_next(const Story *s, const Library *l);
// The line with blanks before `solved` filled in and that one marked by \1 around it. Later ones stay blank.
void story_text(const StoryLine *line, int solved, char *out, size_t size);
// Up to four words to choose from. Returns how many; *right is the place of the answer.
int story_choices(const StoryLine *line, int blank, const Library *l, unsigned *seed, const char *out[4], int *right);
