#include "story.h"
#include "cook.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// First line:  #story  1
// Then:        guessed  ko                          (cooked already)
//              scene    id  done  title
//              line     speaker  ko  en  word ...   (a word for each blank)
// Last line:   #end     number of lines in between

enum { MOST_SCENES = 24, MOST_LINES = 200, FIELDS = 8 };

static char *whole_file(const char *folder, const char *name) {
    char path[256];
    snprintf(path, sizeof path, "%s/%s", folder, name);
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    rewind(f);
    char *text = n >= 0 && n < 1 << 21 ? malloc(n + 1) : NULL;
    if (text) text[fread(text, 1, n, f)] = 0;
    fclose(f);
    return text;
}

static int fields(char *line, char *p[], int most) {
    int n = 0;
    line[strcspn(line, "\r")] = 0;
    while (n < most) {
        p[n++] = line;
        if (!(line = strchr(line, '\t'))) break;
        *line++ = 0;
    }
    return n;
}

static int marks(const char *t) { int n = 0; while ((t = strstr(t, "**"))) { n++; t += 2; } return n; }

bool story_load(Story *s, const char *folder) {
    *s = (Story){ 0 };
    char *p[FIELDS], *text = whole_file(folder, "story.tsv");
    static Scene scenes[MOST_SCENES];
    static StoryLine lines[MOST_LINES];
    int scene_count = 0, line_count = 0, read = 0;
    bool started = false, ended = false;
    for (char *t = text, *next; t && *t && !ended; t = next) {
        next = strchr(t, '\n');
        if (!next) next = t + strlen(t); else *next++ = 0;
        int n = fields(t, p, FIELDS);
        if (!strcmp(p[0], "#story")) { started = n > 1 && atoi(p[1]) == 1; continue; }
        if (!strcmp(p[0], "#end")) { ended = n > 1 && atoi(p[1]) == read; continue; }
        read++;
        if (!strcmp(p[0], "guessed") && n > 1) cook_done(p[1]);
        else if (!strcmp(p[0], "scene") && n > 3 && scene_count < MOST_SCENES) {
            scenes[scene_count++] = (Scene){ p[1], p[3], atoi(p[2]), 0, &lines[line_count], 0 };
        } else if (!strcmp(p[0], "line") && n > 3 && scene_count && line_count < MOST_LINES) {
            StoryLine line = { .speaker = p[1], .ko = p[2], .en = p[3], .blanks = n - 4 };
            for (int i = 4; i < n; i++) line.words[i - 4] = p[i];
            if (marks(line.ko) != line.blanks * 2) line.blanks = 0; // it can still be read
            lines[line_count++] = line;
            scenes[scene_count - 1].count++;
        }
    }
    bool ok = started && ended && scene_count;
    if (ok) *s = (Story){ scenes, scene_count }; else free(text);

    char *log = whole_file(folder, "log.tsv");
    for (char *t = log, *next; t && (next = strchr(t, '\n')); t = next) {
        *next++ = 0;
        if (fields(t, p, 4) != 4) continue;
        if (!strcmp(p[2], "cook") && !strcmp(p[3], "right")) cook_done(p[1]);
        if (strcmp(p[2], "heard")) continue;
        for (int i = 0; i < s->count; i++) if (!strcmp(s->scenes[i].id, p[1])) { s->scenes[i].done = true; s->scenes[i].heard = atol(p[0]); }
    }
    free(log);
    return ok;
}

static bool ready(const Scene *scene, const Library *l) {
    for (int i = 0; i < scene->count; i++) for (int k = 0; k < scene->lines[i].blanks; k++) {
        const Word *w = library_find(l, scene->lines[i].words[k]);
        if (w && w->introduced == NO_DAY) return false;
    }
    return scene->count > 0;
}

Scene *story_next(const Story *s, const Library *l) {
    Scene *best = NULL;
    for (int i = 0; i < s->count; i++) {
        Scene *a = &s->scenes[i];
        if (!ready(a, l)) continue;
        if (!best || (best->done && !a->done) || (best->done == a->done && a->heard < best->heard)) best = a;
    }
    return best;
}

void story_text(const StoryLine *line, int solved, char *out, size_t size) {
    size_t n = 0;
    int mark = 0;
    #define PUT(c) do { if (n + 1 < size) out[n++] = (c); } while (0)
    for (const char *t = line->ko; *t;) {
        if (t[0] == '*' && t[1] == '*') {
            t += 2;
            int blank = mark / 2;
            bool opens = mark++ % 2 == 0;
            if (blank >= line->blanks) continue;
            // The word just filled in, or the one to fill in now, stands out
            if (blank == solved || (solved >= line->blanks && blank == line->blanks - 1)) PUT('\1');
            if (opens && blank >= solved) {
                PUT('_'); PUT('_'); PUT('_');
                const char *end = strstr(t, "**");
                t = end ? end : t + strlen(t);
            }
        } else PUT(*t++);
    }
    #undef PUT
    out[n] = 0;
}

static bool is_verb(const char *ko) { size_t n = strlen(ko); return n > 3 && !strcmp(ko + n - 3, "다"); }

int story_choices(const StoryLine *line, int blank, const Library *l, unsigned *seed, const char *out[4], int *right) {
    const char *answer = line->words[blank];
    int n = 1;
    out[0] = answer;
    // Best are words of the same kind that have been met, then any met, then any at all
    for (int pass = 0; pass < 3 && n < 4; pass++) {
        int seen = 0, start = l->count ? chance(seed, l->count) : 0;
        for (; seen < l->count && n < 4; seen++) {
            // A step that visits every word once, in no obvious order
            const Word *w = &l->words[(start + (long)seen * (l->count % 37 ? 37 : 1)) % l->count];
            if (pass < 2 && w->introduced == NO_DAY) continue;
            if (pass == 0 && is_verb(w->ko) != is_verb(answer)) continue;
            bool fits = !strstr(w->ko, answer) && !strstr(answer, w->ko) && !strstr(line->ko, w->ko);
            for (int i = 0; i < n; i++) fits &= strcmp(out[i], w->ko) != 0;
            if (fits) out[n++] = w->ko;
        }
    }
    *right = chance(seed, n);
    const char *other = out[*right];
    out[*right] = answer;
    out[0] = *right ? other : answer;
    return n;
}
