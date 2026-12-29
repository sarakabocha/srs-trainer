#include "store.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// First line:  #stall  1  weekly  week_start  sessions  streak  last  coins  made  read  read_time
// Each word:   ko  en  hook  level  hard  next  added  introduced  order     ("-" for no day)
// Last line:   #end  count                                                   (shows that it was written whole)

enum { LINE = 2048 };

static void path_in(char *out, size_t size, const char *folder, const char *name) { snprintf(out, size, "%s/%s", folder, name); }

static int split(char *line, char *parts[], int most) {
    int n = 0;
    line[strcspn(line, "\r\n")] = 0;
    while (n < most) {
        parts[n++] = line;
        line = strchr(line, '\t');
        if (!line) break;
        *line++ = 0;
    }
    return n;
}

static int within(const char *text, int low, int high) {
    int v = atoi(text);
    return v < low ? low : v > high ? high : v;
}

// `merge`: words already here keep their progress. `whole`: the file must have its last line.
static bool read_file(Library *l, const char *path, bool merge, bool whole) {
    FILE *f = fopen(path, "rb");
    if (!f) return false;
    char *line = malloc(LINE), *p[11];
    int here = l->count, order = 0, read = 0;
    bool started = false, ended = false;
    for (int i = 0; i < here; i++) if (l->words[i].order > order) order = l->words[i].order;
    while (line && fgets(line, LINE, f)) {
        int n = split(line, p, 11);
        char *first = p[0];
        if (!strncmp(first, "\xEF\xBB\xBF", 3)) first += 3;
        if (!strcmp(first, "#stall")) {
            if (n < 8 || atoi(p[1]) != 1) break;
            started = true;
            l->weekly = within(p[2], 1, 12);
            l->week_start = within(p[3], 0, 6);
            if (!merge) {
                l->sessions = within(p[4], 0, 1 << 30);
                l->streak = within(p[5], 0, 1 << 30);
                l->last = day_parse(p[6]);
                l->coins = within(p[7], 0, 1 << 30);
                if (n == 11) { l->made = atol(p[8]); l->read = atol(p[9]); l->read_time = atol(p[10]); }
            }
        } else if (!strcmp(first, "#end")) {
            ended = n > 1 && atoi(p[1]) == read;
        } else if (started && n == 9 && *first && *p[1]) {
            read++;
            Word *w = merge ? library_find(l, first) : NULL;
            if (w) {
                char *en = strdup(p[1]), *hook = strdup(p[2]);
                if (en && hook) { free(w->en); free(w->hook); w->en = en; w->hook = hook; } else { free(en); free(hook); }
                continue;
            }
            w = library_add(l, first, p[1], p[2]);
            if (!w) break;
            w->level = within(p[3], 0, TOP_LEVEL);
            w->hard = within(p[4], 0, 1 << 20);
            w->next = day_parse(p[5]);
            w->added = day_parse(p[6]);
            w->introduced = day_parse(p[7]);
            // New words line up behind the ones already waiting
            w->order = merge ? ++order : atoi(p[8]);
        }
    }
    free(line);
    fclose(f);
    return started && (ended || !whole);
}

static bool exists(const char *path) {
    FILE *f = fopen(path, "rb");
    if (f) fclose(f);
    return f != NULL;
}

static void clear(Library *l) {
    library_free(l);
    l->weekly = 10;
    l->last = NO_DAY;
}

bool store_read(Library *l, const char *path) {
    clear(l);
    return read_file(l, path, false, false);
}

// Adds the answers after the ones the iPhone app had read. A line without its end was cut off.
static void replay(Library *l, const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return;
    char *line = malloc(LINE), *p[4];
    bool same = l->read == 0;
    for (int pass = 0; line && pass < 2; pass++) {
        rewind(f);
        for (long at = 1; fgets(line, LINE, f) && strchr(line, '\n'); at++) {
            int n = split(line, p, 4);
            long time = atol(p[0]);
            if (pass == 0) { if (at == l->read) { same = time == l->read_time; break; } }
            else if (n == 4 && (same ? at > l->read : time > l->read_time)) library_replay(l, p[1], p[2], p[3], time / 86400);
        }
    }
    free(line);
    fclose(f);
}

StoreResult store_load(Library *l, const char *folder) {
    char now[256], next[256], words[256];
    path_in(now, sizeof now, folder, "progress.tsv");
    path_in(next, sizeof next, folder, "progress.new");
    path_in(words, sizeof words, folder, "words.tsv");
    clear(l);
    bool had = exists(now); // a first save that broke off leaves only progress.new, with nothing lost
    bool mine = read_file(l, now, false, true);
    if (!mine) {
        // The power went between the two steps of a save
        clear(l);
        mine = read_file(l, next, false, true);
    }
    if (!mine) clear(l);
    // Never start over on top of progress that can't be read
    if (had && !mine) return STORE_BROKEN;
    Library sent = { .weekly = 10, .last = NO_DAY };
    if (read_file(&sent, words, false, true) && sent.count && sent.made > l->made) {
        char log[256];
        path_in(log, sizeof log, folder, "log.tsv");
        sent.coins = l->coins;
        library_free(l);
        *l = sent;
        replay(l, log);
        store_save(l, folder); // if this fails, it's done again next time
        return STORE_OK;
    }
    library_free(&sent);
    read_file(l, words, mine, false);
    return l->count ? STORE_OK : STORE_EMPTY;
}

bool store_save(const Library *l, const char *folder) {
    char now[256], next[256], day[3][11];
    path_in(now, sizeof now, folder, "progress.tsv");
    path_in(next, sizeof next, folder, "progress.new");
    FILE *f = fopen(next, "wb");
    if (!f) return false;
    if (l->last == NO_DAY) strcpy(day[0], "-"); else day_text(l->last, day[0]);
    bool ok = fprintf(f, "#stall\t1\t%d\t%d\t%d\t%d\t%s\t%d\t%ld\t%ld\t%ld\n", l->weekly, l->week_start, l->sessions, l->streak, day[0], l->coins, l->made, l->read, l->read_time) > 0;
    for (int i = 0; ok && i < l->count; i++) {
        const Word *w = &l->words[i];
        const Day days[3] = { w->next, w->added, w->introduced };
        for (int k = 0; k < 3; k++) if (days[k] == NO_DAY) strcpy(day[k], "-"); else day_text(days[k], day[k]);
        ok = fprintf(f, "%s\t%s\t%s\t%d\t%d\t%s\t%s\t%s\t%d\n", w->ko, w->en, w->hook, w->level, w->hard, day[0], day[1], day[2], w->order) > 0;
    }
    ok = ok && fprintf(f, "#end\t%d\n", l->count) > 0;
    ok = fclose(f) == 0 && ok;
    if (!ok) return false;
    // Whole now, so the old one can go. If the power goes here, loading finds progress.new.
    remove(now);
    return rename(next, now) == 0;
}

bool store_log(const char *folder, long time, const char *ko, const char *round, const char *result) {
    char path[256];
    path_in(path, sizeof path, folder, "log.tsv");
    FILE *f = fopen(path, "ab");
    if (!f) return false;
    bool ok = fprintf(f, "%ld\t%s\t%s\t%s\n", time, ko, round, result) > 0;
    return fclose(f) == 0 && ok;
}
