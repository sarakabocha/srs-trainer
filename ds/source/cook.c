#include "cook.h"
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { STEMS = 24 };
typedef struct { const char *ko, *hanja, *meaning, *sentence, *translation; bool done; } Candidate;
typedef struct { const char *hanja, *stems; int level; } Origin;

static char *words; // sorted lines: ko, hanja, level, stems
static long words_size;
static Candidate *candidates;
static int candidate_count;
static struct { const char *character, *meaning; } *labels;
static int label_count;

// MARK: Reading

static char *read_all(const char *root, const char *name, long *size) {
    char path[128];
    snprintf(path, sizeof path, "%s/recipes/%s.tsv", root, name);
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    rewind(f);
    char *text = malloc(n + 1);
    if (text && fread(text, 1, n, f) != (size_t)n) { free(text); text = NULL; }
    if (text) text[n] = 0;
    fclose(f);
    if (size) *size = n;
    return text;
}

// Cuts the line at *at into its fields and moves on to the next.
static bool row(char **at, const char *parts[], int count) {
    char *t = *at;
    if (!*t) return false;
    char *end = strchr(t, '\n');
    if (end) { *end = 0; *at = end + 1; } else *at = t + strlen(t);
    for (int i = 0; i < count; i++) {
        parts[i] = t ? t : "";
        if (t && (t = strchr(t, '\t'))) *t++ = 0;
    }
    return true;
}

static int lines_in(const char *t) { int n = 0; while ((t = strchr(t, '\n'))) { n++; t++; } return n; }

bool cook_load(const char *root) {
    char *blocks = read_all(root, "blocks", NULL), *guesses = read_all(root, "guesses", NULL);
    words = read_all(root, "words", &words_size);
    if (!blocks || !guesses || !words) return false;
    labels = malloc((lines_in(blocks) + 1) * sizeof *labels);
    candidates = malloc((lines_in(guesses) + 1) * sizeof *candidates);
    if (!labels || !candidates) return false;
    const char *p[5];
    while (row(&blocks, p, 2)) { labels[label_count].character = p[0]; labels[label_count++].meaning = p[1]; }
    while (row(&guesses, p, 5)) candidates[candidate_count++] = (Candidate){ p[0], p[1], p[2], p[3], p[4], false };
    return true;
}

// MARK: Text

static int size_of(const char *t) { unsigned char c = *t; return c >= 0xF0 ? 4 : c >= 0xE0 ? 3 : c >= 0xC0 ? 2 : c ? 1 : 0; }
static int length(const char *t) { int n = 0; for (; *t; t += size_of(t)) n++; return n; }

// A character that stays around, for the screens to point to.
static const char *keep(const char *t, int size) {
    static char pool[4096];
    static int used;
    for (const char *k = pool; k < pool + used; k += strlen(k) + 1) if ((int)strlen(k) == size && !memcmp(k, t, size)) return k;
    if (used + size + 1 > (int)sizeof pool) used = 0;
    char *k = pool + used;
    memcpy(k, t, size);
    k[size] = 0;
    used += size + 1;
    return k;
}

typedef struct { char of[STEMS][6]; int count; } Stems;

static Stems stems(const char *t) {
    static const char *skip[] = { "the", "and", "for", "one", "someone", "something" };
    Stems s = { .count = 0 };
    while (*t && s.count < STEMS) {
        char word[12];
        int n = 0;
        for (; isalpha((unsigned char)*t); t++) if (n++ < 11) word[n - 1] = tolower((unsigned char)*t);
        if (*t && !n) { t++; continue; }
        word[n < 11 ? n : 11] = 0;
        bool drop = n < 3;
        for (int i = 0; i < 6; i++) drop |= !strcmp(word, skip[i]);
        word[5] = 0;
        for (int i = 0; i < s.count; i++) drop |= !strcmp(s.of[i], word);
        if (!drop) strcpy(s.of[s.count++], word);
    }
    return s;
}

static int shared(const Stems *a, const Stems *b) {
    int n = 0;
    for (int i = 0; i < a->count; i++) for (int k = 0; k < b->count; k++) n += !strcmp(a->of[i], b->of[k]);
    return n;
}

// MARK: A word's blocks

static int split(const char *word, const char *hanja, Block *out, int most) {
    int n = 0;
    while (*word && *hanja && n < most) {
        int a = size_of(word), b = size_of(hanja);
        if (a != b || memcmp(word, hanja, a)) {
            Block block = { keep(hanja, b), keep(word, a), "" };
            for (int low = 0, high = label_count - 1; low <= high;) {
                int mid = (low + high) / 2, c = strcmp(labels[mid].character, block.character);
                if (!c) { block.meaning = labels[mid].meaning; break; }
                if (c < 0) low = mid + 1; else high = mid - 1;
            }
            out[n++] = block;
        }
        word += a;
        hanja += b;
    }
    return n;
}

static int compare(const char *line, const char *ko, size_t size) {
    int c = strncmp(line, ko, size);
    return c ? c : line[size] != '\t'; // a longer word comes later
}

// Where the word is, or would be.
static long place(const char *ko, size_t size) {
    long low = 0, high = words_size;
    while (low < high) {
        long mid = (low + high) / 2;
        while (mid > low && words[mid - 1] != '\n') mid--;
        if (compare(words + mid, ko, size) < 0) { char *next = strchr(words + mid, '\n'); low = next ? next + 1 - words : words_size; }
        else high = mid;
    }
    return low;
}

// The Hanja meant, by the word's English. If that doesn't tell, the only one a beginner would meet; else none.
static bool origin(const char *ko, size_t size, const char *meaning, char out[64]) {
    const Stems wanted = stems(meaning);
    int found = 0, best = 0, level = 99, at_best = 0, at_level = 0;
    char by_score[64] = "", by_level[64] = "";
    for (char *line = words + place(ko, size); *line && !compare(line, ko, size);) {
        char *hanja = line + size + 1, *tab = strchr(hanja, '\t'), *end = strchr(tab, '\n');
        int its_level = atoi(tab + 1), its_size = tab - hanja < 63 ? tab - hanja : 63;
        char *english = strchr(tab + 1, '\t') + 1;
        *end = 0;
        Stems its = stems(english);
        *end = '\n';
        int score = shared(&wanted, &its);
        found++;
        if (score > best) { best = score; at_best = 0; at_level = 0; level = 99; }
        if (score == best) {
            at_best++;
            snprintf(by_score, sizeof by_score, "%.*s", its_size, hanja);
            if (its_level < level) { level = its_level; at_level = 0; }
            if (its_level == level) { at_level++; snprintf(by_level, sizeof by_level, "%.*s", its_size, hanja); }
        }
        line = end + 1;
    }
    if (found == 1 || (best > 0 && at_best == 1)) return strcpy(out, by_score);
    return found && at_level == 1 && strcpy(out, by_level);
}

// An ambiguous word is listed too, and then its parts aren't tried.
static bool listed(const char *ko, size_t size) {
    long at = place(ko, size);
    return at < words_size && !compare(words + at, ko, size);
}

int cook_blocks(const char *ko, const char *meaning, Block out[8]) {
    char hanja[64], word[64];
    if (!words || strlen(ko) >= sizeof word) return 0;
    if (listed(ko, strlen(ko))) return origin(ko, strlen(ko), meaning, hanja) ? split(ko, hanja, out, 8) : 0;
    if (strchr(ko, ' ')) {
        int n = 0;
        for (const char *t = ko; *t;) {
            size_t size = strcspn(t, " ");
            Block part[8];
            if (size) {
                memcpy(word, t, size);
                word[size] = 0;
                int found = cook_blocks(word, meaning, part);
                for (int i = 0; i < found && n < 8; i++) out[n++] = part[i];
            }
            t += size + (t[size] == ' ');
        }
        return n;
    }
    static const char *tails[] = { "선생님", "하다", "되다" };
    for (int i = 0; i < 3; i++) {
        size_t all = strlen(ko), tail = strlen(tails[i]);
        if (length(ko) <= length(tails[i]) + 1 || strcmp(ko + all - tail, tails[i])) continue;
        memcpy(word, ko, all - tail);
        word[all - tail] = 0;
        if (!listed(word, all - tail)) continue;
        int n = origin(word, all - tail, meaning, hanja) ? split(word, hanja, out, 8) : 0;
        if (!i && origin(tails[0], tail, "", hanja)) n += split(tails[0], hanja, out + n, 8 - n);
        return n;
    }
    return 0;
}

// MARK: Recipes

void cook_done(const char *ko) { for (int i = 0; i < candidate_count; i++) if (!strcmp(candidates[i].ko, ko)) candidates[i].done = true; }

static void choose(Recipe *r, unsigned *seed) {
    const Stems right = stems(r->meaning);
    int n = 1;
    r->choices[0] = r->meaning;
    // One that shares a block first, so that one block isn't enough
    for (int near = 1; near >= 0; near--) {
        int got = 0, most = near ? 1 : 3;
        for (int tries = 0; tries < candidate_count * 2 && got < most && n < 4; tries++) {
            const Candidate *c = &candidates[chance(seed, candidate_count)];
            const Stems its = stems(c->meaning);
            bool fits = strcmp(c->ko, r->ko) && !shared(&right, &its), shares = false;
            for (int i = 0; i < n; i++) fits &= strcmp(r->choices[i], c->meaning) != 0;
            for (int i = 0; i < r->count; i++) shares |= strstr(c->hanja, r->blocks[i].character) != NULL;
            if (fits && (!near || shares)) { r->choices[n++] = c->meaning; got++; }
        }
    }
    r->right = chance(seed, n);
    r->choices[0] = r->choices[r->right];
    r->choices[r->right] = r->meaning;
}

static bool cook(const Library *l, const Word *w, const Recipe *made, int made_count, Recipe *out, unsigned *seed) {
    Block mine[8];
    int n = cook_blocks(w->ko, w->en, mine), fits = 0;
    if (!n) return false;
    for (int i = 0; i < candidate_count; i++) {
        const Candidate *c = &candidates[i];
        if (c->done || strstr(w->ko, c->ko) || strstr(c->ko, w->ko)) continue;
        bool any = false;
        for (int k = 0; k < n; k++) any |= *mine[k].meaning && strstr(c->hanja, mine[k].character);
        if (!any || library_find(l, c->ko)) continue;
        for (int k = 0; k < made_count; k++) any &= strcmp(made[k].ko, c->ko) != 0;
        if (!any) continue;
        Recipe r = { .ko = c->ko, .meaning = c->meaning, .sentence = c->sentence, .translation = c->translation, .known = -1, .source = w->ko };
        r.count = split(c->ko, c->hanja, r.blocks, 4);
        int old = 0;
        for (int b = 0; b < r.count; b++) for (int k = 0; k < n; k++) if (*mine[k].meaning && !strcmp(r.blocks[b].character, mine[k].character)) {
            old++;
            if (r.known < 0) r.known = b;
            break;
        }
        // One new block at a time; every one that fits is as likely
        if (old && r.count - old == 1 && !chance(seed, ++fits)) *out = r;
    }
    if (fits) choose(out, seed);
    return fits;
}

int cook_recipes(const Library *l, const int *first, int first_count, Recipe *out, int limit, unsigned seed) {
    int n = 0, count = 0, *order = malloc((l->count + first_count + 1) * sizeof(int));
    if (!order || !words) { free(order); return 0; }
    for (int i = 0; i < first_count; i++) order[count++] = first[i];
    for (int i = 0; i < l->count; i++) {
        bool there = l->words[i].introduced == NO_DAY;
        for (int k = 0; k < first_count; k++) there |= first[k] == i;
        if (!there) order[count++] = i;
    }
    for (int i = count - 1; i > first_count; i--) {
        int j = first_count + chance(&seed, i - first_count + 1), t = order[i];
        order[i] = order[j];
        order[j] = t;
    }
    for (int i = 0; i < count && n < limit; i++) n += cook(l, &l->words[order[i]], out, n, &out[n], &seed);
    free(order);
    return n;
}
