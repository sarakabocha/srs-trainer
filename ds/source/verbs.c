#include "verbs.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// First line:  #grill   1  number of verbs                     (from tools/bake_verbs.py)
// Then:        verb     ko  family  group  v or a  I or it  present  past  base
//              form     ko  change  stem  rule  wrong ...      (six of them)
// Last line:   #end     number of lines in between

enum { MOST = 200, FIELDS = 10 };
static Verb verbs[MOST];
static int count;
static int skill[SKILLS], ending_skill[ENDINGS];

static char *whole_file(const char *folder, const char *name) {
    char path[256];
    snprintf(path, sizeof path, "%s/%s", folder, name);
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    rewind(f);
    char *text = n >= 0 && n < 1 << 20 ? malloc(n + 1) : NULL;
    if (text) text[fread(text, 1, n, f)] = 0;
    fclose(f);
    return text;
}

static int fields(char *line, char *p[], int most) {
    int n = 0;
    while (n < most) {
        p[n++] = line;
        if (!(line = strchr(line, '\t'))) break;
        *line++ = 0;
    }
    return n;
}

static Skill family_named(const char *t) {
    static const char *names[] = { "d", "b", "s", "reu", "eu", "h", "l", "vow" };
    for (int i = 0; i < 8; i++) if (!strcmp(t, names[i])) return i;
    return REGULAR;
}

bool verbs_load(const char *root) {
    char *p[FIELDS], *text = whole_file(root, "verbs.tsv");
    int expected = 0, read = 0, form = ENDINGS;
    bool ended = false;
    count = 0;
    for (char *t = text, *next; t && *t && !ended; t = next) {
        next = strchr(t, '\n');
        if (!next) next = t + strlen(t); else *next++ = 0;
        int n = fields(t, p, FIELDS);
        if (!strcmp(p[0], "#grill")) { expected = n > 2 && atoi(p[1]) == 1 ? atoi(p[2]) : 0; continue; }
        if (!strcmp(p[0], "#end")) { ended = n > 1 && atoi(p[1]) == read; continue; }
        read++;
        if (!strcmp(p[0], "verb") && n == 9 && count < MOST && form == ENDINGS) {
            verbs[count++] = (Verb){ .ko = p[1], .family = family_named(p[2]), .group = family_named(p[3]), .adjective = *p[4] == 'a', .me = *p[5] == 'I', .present = p[6], .past = p[7], .base = p[8] };
            form = 0;
        } else if (!strcmp(p[0], "form") && n > 7 && count && form < ENDINGS) {
            Form f = { .ko = p[1], .change = atoi(p[2]), .stem = p[3], .rule = p[4], .wrong_count = n - 5 < WRONG ? n - 5 : WRONG };
            for (int i = 0; i < f.wrong_count; i++) f.wrong[i] = p[5 + i];
            verbs[count - 1].forms[form++] = f;
        }
    }
    for (int i = 0; i < SKILLS; i++) skill[i] = 50;
    for (int i = 0; i < ENDINGS; i++) ending_skill[i] = 50;
    return ended && count && count == expected && form == ENDINGS;
}

int verbs_count(void) { return count; }
Verb *verb_at(int i) { return &verbs[i]; }

// MARK: How it went

// verbs.tsv on the card: #verbs 1, then "skill place score", "ending place score" and "missed ko times", then #end and the number of lines.
static bool read_scores(const char *folder, const char *name) {
    char *p[3], *text = whole_file(folder, name), *copy = text ? strdup(text) : NULL;
    bool ok = false;
    // Once to see if it's whole, then for good
    for (int pass = 0; copy && pass < 2 && (pass == 0 || ok); pass++) {
        int read = 0;
        for (char *t = pass ? copy : text, *next; (next = strchr(t, '\n')); t = next) {
            *next++ = 0;
            int n = fields(t, p, 3);
            if (!strcmp(p[0], "#verbs")) continue;
            if (!strcmp(p[0], "#end")) { ok = n > 1 && atoi(p[1]) == read; break; }
            read++;
            if (!pass || n < 3) continue;
            int at = atoi(p[1]), value = atoi(p[2]);
            if (value < 0 || value > 100) continue;
            if (!strcmp(p[0], "skill") && at >= 0 && at < SKILLS) skill[at] = value;
            else if (!strcmp(p[0], "ending") && at >= 0 && at < ENDINGS) ending_skill[at] = value;
            else if (!strcmp(p[0], "missed")) for (int i = 0; i < count; i++) if (!strcmp(verbs[i].ko, p[1])) verbs[i].missed = value > 2 ? 2 : value;
        }
    }
    free(text);
    free(copy);
    return ok;
}

void verbs_read(const char *folder) { if (!read_scores(folder, "verbs.tsv")) read_scores(folder, "verbs.new"); }

bool verbs_write(const char *folder) {
    char now[256], next[256];
    snprintf(now, sizeof now, "%s/verbs.tsv", folder);
    snprintf(next, sizeof next, "%s/verbs.new", folder);
    FILE *f = fopen(next, "wb");
    if (!f) return false;
    int lines = SKILLS + ENDINGS;
    bool ok = fprintf(f, "#verbs\t1\n") > 0;
    for (int i = 0; i < SKILLS; i++) ok = ok && fprintf(f, "skill\t%d\t%d\n", i, skill[i]) > 0;
    for (int i = 0; i < ENDINGS; i++) ok = ok && fprintf(f, "ending\t%d\t%d\n", i, ending_skill[i]) > 0;
    for (int i = 0; i < count; i++) if (verbs[i].missed) { ok = ok && fprintf(f, "missed\t%s\t%d\n", verbs[i].ko, verbs[i].missed) > 0; lines++; }
    ok = ok && fprintf(f, "#end\t%d\n", lines) > 0;
    ok = fclose(f) == 0 && ok;
    if (!ok) return false;
    remove(now); // if the power goes here, verbs.new is read
    return rename(next, now) == 0;
}

int skill_score(Skill s) { return skill[s]; }
int ending_score(int ending) { return ending_skill[ending]; }

static void move(int *score, bool right) { *score = (*score * 4 + (right ? 100 : 0)) / 5; }

void verbs_note(const Verb *v, Skill s, int ending, bool right) {
    move(&skill[s], right);
    if (ending >= 0) move(&ending_skill[ending], right);
    if (!right) verbs[v - verbs].missed = 2;
}

// MARK: Words for things

const char *const *changes_of(Skill group) {
    static const char *const changes[][4] = {
        [D_VERB] = { "No change", "ㄷ → ㄹ", "ㄷ drops out", "ㄷ → ㅅ" },
        [B_VERB] = { "No change", "ㅂ → 우", "ㅂ → 오", "ㅂ drops out" },
        [S_VERB] = { "No change", "ㅅ drops out", "ㅅ → ㄹ", "ㅅ → ㄷ" },
        [REU_VERB] = { "No change", "르 → ㄹㄹ", "ㅡ drops out", "르 drops out" },
        [EU_VERB] = { "No change", "ㅡ drops out", "ㅡ → ㅜ", "ㅡ → ㅣ" },
        [H_VERB] = { "No change", "ㅎ drops out", "ㅎ out, ㅐ in", "ㅎ → ㄷ" },
        [L_VERB] = { "No change", "ㄹ drops out", "ㄹ → ㄷ", "ㄹ doubles" },
    };
    return changes[group];
}

const char *ending_name(int ending, bool adjective) {
    static const char *names[ENDINGS] = { "아/어요", "았/었어요", "(으)면", "(으)ㄹ 거예요", "고", "는데" };
    return ending == 5 && adjective ? "(으)ㄴ데" : names[ending];
}

const char *ending_meaning(int ending) {
    static const char *meanings[ENDINGS] = { "is for now, or in general", "is for the past", "means “if” or “when”", "means “will”", "means “and”", "means “but”, or sets the scene" };
    return meanings[ending];
}

void stem_reason(const Verb *v, int ending, char *out, size_t size) {
    static const char *finals[] = { [D_VERB] = "ㄷ", [B_VERB] = "ㅂ", [S_VERB] = "ㅅ", [H_VERB] = "ㅎ" };
    const Form *f = &v->forms[ending];
    // The rule of a form that stays the same is about its ending, so these are their own
    if (f->change > 0) snprintf(out, size, "%s", f->rule);
    else if (v->family == REGULAR) snprintf(out, size, "%s is regular, so its %s always stays", v->ko, finals[v->group]);
    else if (v->family == L_VERB) snprintf(out, size, "ㄹ drops out before ㄴ, but not here");
    else if (v->family == REU_VERB || v->family == EU_VERB) snprintf(out, size, "%s only changes before 아 or 어", v->group == REU_VERB ? "르" : "ㅡ");
    else snprintf(out, size, "%s only changes before a vowel", finals[v->group]);
}

void verb_meaning(const Verb *v, char *out, size_t size) { snprintf(out, size, v->adjective ? "to be %s" : "to %s", v->base); }

void verb_cue(const Verb *v, int ending, char *out, size_t size) {
    static const char *is[2][4] = { { "it’s", "it was", "if it’s", "it will be" }, { "I’m", "I was", "if I’m", "I will be" } };
    static const char *after[ENDINGS] = { "", "", "", "", " and…", ", but…" };
    int kind = ending < 4 ? ending : 0;
    if (v->adjective) snprintf(out, size, "“%s %s%s”", is[v->me][kind], v->present, after[ending]);
    else snprintf(out, size, "“%s%s %s%s%s”", kind == 2 ? "if " : "", v->me ? "I" : "it", kind == 3 ? "will " : "", kind == 3 ? v->base : kind == 1 ? v->past : v->present, after[ending]);
}

// MARK: Rounds

static bool taken(const Verb *v, const Order *o, int n) { for (int i = 0; i < n; i++) if (o[i].verb == v) return true; return false; }

// Missed ones and the learner's own words come more often.
static const Verb *pick(Skill family, Skill group, const Order *o, int n, const Library *l, unsigned *seed) {
    const Verb *best = NULL;
    int sum = 0;
    for (int i = 0; i < count; i++) {
        const Verb *v = &verbs[i];
        if (v->family != family || (group != SKILLS && v->group != group) || taken(v, o, n)) continue;
        const Word *w = l ? library_find(l, v->ko) : NULL;
        int weight = 1 + v->missed * 3 + (w && w->introduced != NO_DAY ? 4 : 0);
        sum += weight;
        if ((int)chance(seed, sum) < weight) best = v;
    }
    return best;
}

static void shuffle(Order *o, int n, unsigned *seed) {
    for (int i = n - 1; i > 0; i--) { int j = chance(seed, i + 1); Order t = o[i]; o[i] = o[j]; o[j] = t; }
}

void round_families(Skill pair[2], unsigned *seed) {
    pair[0] = pair[1] = SKILLS;
    for (int k = 0; k < 2; k++) for (int i = 0, sum = 0; i < FAMILIES; i++) {
        if (k && pair[0] == (Skill)i) continue;
        int weight = 110 - skill[i];
        sum += weight;
        if ((int)chance(seed, sum) < weight) pair[k] = i;
    }
    if (pair[0] > pair[1]) { Skill t = pair[0]; pair[0] = pair[1]; pair[1] = t; }
}

const Verb *family_example(Skill family) {
    for (int i = 0; i < count; i++) if (verbs[i].family == family) return &verbs[i];
    return NULL;
}

int round_sort(Order out[], const Skill pair[2], const Library *l, unsigned *seed) {
    // The examples on the trays are kept out by standing at the end while choosing
    Order o[SORTED + 3] = { { family_example(pair[0]), 0, false }, { family_example(pair[1]), 0, false }, { family_example(REGULAR), 0, false } };
    int n = 3;
    for (int k = 0; k < 2; k++) for (int i = 0; i < 2; i++, n++) o[n].verb = pick(pair[k], SKILLS, o, n, l, seed);
    // Those that stay the same, if possible ones that look as if they wouldn't
    for (int k = 0; k < 2; k++, n++) {
        const Verb *v = pick(REGULAR, pair[k], o, n, l, seed);
        o[n].verb = v ? v : pick(REGULAR, SKILLS, o, n, l, seed);
    }
    memcpy(out, o + 3, SORTED * sizeof *o);
    shuffle(out, SORTED, seed);
    return SORTED;
}

static int pick_ending(unsigned allowed, unsigned used, unsigned *seed) {
    if (allowed & ~used) allowed &= ~used;
    int best = 0, sum = 0;
    for (int i = 0; i < ENDINGS; i++) if (allowed >> i & 1) {
        int weight = 110 - ending_skill[i];
        sum += weight;
        if ((int)chance(seed, sum) < weight) best = i;
    }
    return best;
}

int round_grill(Order out[], const Skill pair[2], const Order *sorted, int sorted_count, const Library *l, unsigned *seed) {
    int n = 0;
    for (int k = 0; k < 2; k++) {
        const Verb *v = NULL;
        for (int i = 0, seen = 0; i < sorted_count; i++) if (sorted[i].verb->family == pair[k] && !chance(seed, ++seen)) v = sorted[i].verb;
        if (!v) v = pick(pair[k], SKILLS, out, n, l, seed);
        out[n++] = (Order){ v, 0, false };
    }
    out[n++] = (Order){ pick(VOWEL, SKILLS, NULL, 0, l, seed), 0, false };
    out[n++] = (Order){ pick(L_VERB, SKILLS, NULL, 0, l, seed), 0, false };
    out[n++] = (Order){ pick(REGULAR, SKILLS, sorted, sorted_count, l, seed), 0, false };
    unsigned used = 0;
    for (int i = 0; i < n; i++) {
        // The endings where something happens to that kind of verb, and each ending once if possible
        Skill f = out[i].verb->family;
        unsigned allowed = f == REU_VERB || f == EU_VERB || f == VOWEL ? 0x03 : f == L_VERB ? 0x2C : f == REGULAR ? 0x3F : 0x0F;
        out[i].ending = pick_ending(allowed, used, seed);
        used |= 1u << out[i].ending;
    }
    shuffle(out, n, seed);
    return n;
}

int round_rush(Order out[], const Order *used, int used_count, unsigned *seed) {
    Order all[ORDERS];
    int n = 0;
    for (int i = 0; i < used_count && n < ORDERS; i++) if (!taken(used[i].verb, all, n)) all[n++] = used[i];
    shuffle(all, n, seed);
    // Once around, then again with other endings
    unsigned done[ORDERS] = { 0 };
    for (int i = 0; n && i < RUSHED; i++) {
        int k = i % n;
        out[i] = (Order){ all[k].verb, pick_ending(0x3F, done[k] | 1u << all[k].ending, seed), false };
        done[k] |= 1u << out[i].ending;
    }
    return n ? RUSHED : 0;
}

static int place(const char *out[4], unsigned *seed) { // the right one is first, and goes to one of the four places
    for (int i = 3; i > 0; i--) {
        int j = 1 + chance(seed, i);
        const char *t = out[i]; out[i] = out[j]; out[j] = t;
    }
    int right = chance(seed, 4);
    const char *t = out[0]; out[0] = out[right]; out[right] = t;
    return right;
}

int form_choices(const Order *o, bool mixed, const char *out[4], unsigned *seed) {
    const Form *f = &o->verb->forms[o->ending];
    int n = 0, from = 0, need = mixed ? 2 : 3;
    out[n++] = f->ko;
    // Any of the wrong ones, equally likely
    for (; from < f->wrong_count && need; from++) if ((int)chance(seed, f->wrong_count - from) < need) { out[n++] = f->wrong[from]; need--; }
    if (mixed) out[n++] = o->verb->forms[(o->ending + 1 + chance(seed, ENDINGS - 1)) % ENDINGS].ko;
    return place(out, seed);
}

int ending_choices(const Order *o, const char *out[4], unsigned *seed) {
    bool adjective = o->verb->adjective;
    int n = 0, need = 3;
    out[n++] = ending_name(o->ending, adjective);
    if (o->ending == 5) { out[n++] = ending_name(5, !adjective); need--; }
    for (int i = 0, left = ENDINGS - 1; i < ENDINGS; i++) {
        if (i == o->ending) continue;
        if ((int)chance(seed, left--) < need) { out[n++] = ending_name(i, adjective); need--; }
    }
    return place(out, seed);
}
