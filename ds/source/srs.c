#include "srs.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// MARK: Days

Day day_from(int y, int m, int d) {
    y -= m <= 2;
    int era = y / 400, yoe = y - era * 400;
    int doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
    return era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468;
}

void day_text(Day day, char out[11]) {
    int z = (day < 0 ? 0 : day) + 719468, era = z / 146097, doe = z - era * 146097;
    int yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365, doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    int mp = (5 * doy + 2) / 153, m = mp < 10 ? mp + 3 : mp - 9;
    unsigned y = (unsigned)(yoe + era * 400 + (m <= 2)) % 10000;
    snprintf(out, 11, "%04u-%02u-%02u", y, (unsigned)m % 100, (unsigned)(doy - (153 * mp + 2) / 5 + 1) % 100);
}

Day day_parse(const char *t) {
    int y, m, d;
    if (sscanf(t, "%4d-%2d-%2d", &y, &m, &d) != 3 || y < 1970 || m < 1 || m > 12 || d < 1 || d > 31) return NO_DAY;
    return day_from(y, m, d);
}

// MARK: Words

static char *copy(const char *s) {
    char *c = malloc(strlen(s) + 1);
    return c ? strcpy(c, s) : NULL;
}

Word *library_add(Library *l, const char *ko, const char *en, const char *hook) {
    if (l->count == l->room) {
        int room = l->room ? l->room * 2 : 64;
        Word *more = realloc(l->words, room * sizeof(Word));
        if (!more) return NULL;
        l->words = more;
        l->room = room;
    }
    Word w = { copy(ko), copy(en), copy(hook), 0, 0, NO_DAY, 0, NO_DAY, 0 };
    if (!w.ko || !w.en || !w.hook) { free(w.ko); free(w.en); free(w.hook); return NULL; }
    l->words[l->count] = w;
    return &l->words[l->count++];
}

Word *library_find(const Library *l, const char *ko) {
    for (int i = 0; i < l->count; i++) if (!strcmp(l->words[i].ko, ko)) return &l->words[i];
    return NULL;
}

void library_free(Library *l) {
    for (int i = 0; i < l->count; i++) { free(l->words[i].ko); free(l->words[i].en); free(l->words[i].hook); }
    free(l->words);
    memset(l, 0, sizeof *l);
}

// Reviewed at some point, perhaps long ago in the web app.
bool word_studied(const Word *w) { return w->level > 0 || w->hard > 0 || w->next > w->added; }

void library_rate(Word *w, Rating rating, Day today) {
    static const int good[] = { 1, 3, 7, 14, 30, 60, 120, 240 }, ok[] = { 1, 2, 4, 10, 15, 30, 45, 60 };
    bool returning = w->introduced == NO_DAY && word_studied(w);
    int days = 1;
    if (w->introduced == NO_DAY) w->introduced = today;
    if (rating == KNEW) {
        if (w->level < TOP_LEVEL) w->level++;
        if (w->hard > 0) w->hard--;
        days = good[w->level];
    } else if (rating == VAGUELY) {
        days = ok[w->level];
    } else {
        // A word learned long ago that's gone starts over
        w->level = returning || w->level == 0 ? 0 : w->level - 1;
        w->hard++;
    }
    w->next = today + days;
}

// Knowing a word early says little, so its review stays put; a forgotten one comes back tomorrow.
// A word that's due anyway is rated as usual.
bool library_practice(Word *w, Rating rating, Day today) {
    if (w->introduced == NO_DAY || (w->next > today && (rating != FORGOT || w->next <= today + 1))) return false;
    library_rate(w, rating, today);
    return true;
}

void library_introduce(Word *w, Day today) {
    if (w->introduced != NO_DAY) return;
    w->introduced = w->next = today;
}

int library_left_this_week(const Library *l, Day today) {
    // 1970-01-01 was a Thursday
    Day start = today - ((today + 4 - l->week_start) % 7 + 7) % 7;
    int used = 0;
    for (int i = 0; i < l->count; i++) used += l->words[i].introduced != NO_DAY && l->words[i].introduced >= start;
    return used < l->weekly ? l->weekly - used : 0;
}

void library_finish(Library *l, Day today) {
    l->sessions++;
    if (today > l->last) {
        l->streak = l->last != NO_DAY && l->last == today - 1 ? l->streak + 1 : 1;
        l->last = today;
    } else if (today == l->last - l->streak) l->streak++; // the day before the streak, heard of later
}

void library_replay(Library *l, const char *ko, const char *round, const char *result, Day day) {
    if (!strcmp(round, "done")) { library_finish(l, day); return; }
    Word *w = library_find(l, ko);
    if (!w) return;
    if (!strcmp(round, "meet")) { library_introduce(w, day); return; }
    if (strcmp(round, "see") && strcmp(round, "practice")) return;
    Rating rating;
    if (!strcmp(result, "knew")) rating = KNEW;
    else if (!strcmp(result, "vaguely")) rating = VAGUELY;
    else if (!strcmp(result, "forgot")) rating = FORGOT;
    else return;
    if (w->introduced == NO_DAY) library_rate(w, rating, day);
    else library_practice(w, rating, day);
}

// MARK: Today

static const Library *sorting;

static int by_review(const void *a, const void *b) {
    const Word *x = &sorting->words[*(const int *)a], *y = &sorting->words[*(const int *)b];
    return x->next != y->next ? (x->next < y->next ? -1 : 1) : strcmp(x->ko, y->ko);
}

static int by_turn(const void *a, const void *b) {
    const Word *x = &sorting->words[*(const int *)a], *y = &sorting->words[*(const int *)b];
    if (x->order != y->order) return x->order < y->order ? -1 : 1;
    if (x->added != y->added) return x->added < y->added ? -1 : 1;
    return strcmp(x->ko, y->ko);
}

// A week's words spread over five days, which leaves two to miss.
static int per_day(const Library *l) { return (l->weekly + 4) / 5; }

static Plan pick(const Library *l, Day today, bool reviews, int fresh) {
    Plan p = { .review_count = 0, .fresh_count = 0 };
    int *list = malloc((l->count + 1) * sizeof(int)), n = 0;
    if (!list) return p;
    sorting = l;
    if (reviews) {
        for (int i = 0; i < l->count; i++) if (l->words[i].introduced != NO_DAY && l->words[i].next <= today) list[n++] = i;
        qsort(list, n, sizeof(int), by_review);
        for (int i = 0; i < n && i < REVIEWS_PER_DAY; i++) p.reviews[p.review_count++] = list[i];
    }
    n = 0;
    for (int i = 0; i < l->count; i++) if (l->words[i].introduced == NO_DAY) list[n++] = i;
    qsort(list, n, sizeof(int), by_turn);
    for (int i = 0; i < n && i < fresh && i < 12; i++) p.fresh[p.fresh_count++] = list[i];
    free(list);
    return p;
}

Plan library_plan(const Library *l, Day today) {
    int now = 0, left = library_left_this_week(l, today);
    for (int i = 0; i < l->count; i++) now += l->words[i].introduced == today;
    int room = per_day(l) - now;
    return pick(l, today, true, room < 0 ? 0 : room < left ? room : left);
}

Plan library_extra(const Library *l, Day today) {
    int left = library_left_this_week(l, today);
    return pick(l, today, false, per_day(l) < left ? per_day(l) : left);
}

unsigned chance(unsigned *seed, unsigned below) {
    *seed = *seed * 1103515245u + 12345u;
    return (*seed >> 16) % below;
}

Plan library_practice_plan(const Library *l, unsigned seed) {
    Plan p = { .review_count = 0, .fresh_count = 0 };
    // Any of them, equally likely, if there are more than fit in one sitting
    for (int i = 0, seen = 0; i < l->count; i++) {
        if (l->words[i].introduced == NO_DAY) continue;
        if (p.review_count < REVIEWS_PER_DAY) p.reviews[p.review_count++] = i;
        else {
            unsigned at = chance(&seed, seen + 1);
            if (at < REVIEWS_PER_DAY) p.reviews[at] = i;
        }
        seen++;
    }
    return p;
}

// MARK: Session

static void put(Session *s, int at, Card card) {
    if (s->count == s->room) {
        int room = s->room ? s->room * 2 : 128;
        Card *more = realloc(s->cards, room * sizeof(Card));
        if (!more) return;
        s->cards = more;
        s->room = room;
    }
    memmove(&s->cards[at + 1], &s->cards[at], (s->count - at) * sizeof(Card));
    s->cards[at] = card;
    s->count++;
}

void session_start(Session *s, const Library *l, const Plan *p, unsigned seed) {
    session_free(s);
    s->rated = malloc(l->count + 1);
    if (!s->rated) return;
    memset(s->rated, -1, l->count + 1);
    int words[REVIEWS_PER_DAY + 12], n = 0;
    // A word studied before is tested, not shown, to find out what's left of it
    for (int i = 0; i < p->fresh_count; i++) if (!word_studied(&l->words[p->fresh[i]])) put(s, s->count, (Card){ p->fresh[i], MEET });
    for (int i = 0; i < p->review_count; i++) words[n++] = p->reviews[i];
    for (int i = 0; i < p->fresh_count; i++) words[n++] = p->fresh[i];
    for (int i = n - 1; i > 0; i--) {
        int j = chance(&seed, i + 1), t = words[i];
        words[i] = words[j];
        words[j] = t;
    }
    for (int i = 0; i < n; i++) put(s, s->count, (Card){ words[i], SEE });
    for (int i = 0; i < n; i++) put(s, s->count, (Card){ words[i], WRITE });
}

void session_only(Session *s, Round round) {
    int n = 0;
    for (int i = 0; i < s->count; i++) if (s->cards[i].round == round) s->cards[n++] = s->cards[i];
    s->count = n;
}

void session_free(Session *s) {
    free(s->cards);
    free(s->rated);
    memset(s, 0, sizeof *s);
}

const Card *session_card(const Session *s) { return s->at < s->count ? &s->cards[s->at] : NULL; }

void session_next(Session *s, bool repeat) {
    const Card *c = session_card(s);
    if (!c) return;
    if (repeat) {
        // Again at the end of its round, unless it's already coming
        Card again = *c;
        int end = s->at;
        bool coming = false;
        for (int i = s->at + 1; i < s->count; i++) {
            if (s->cards[i].round != again.round) continue;
            end = i;
            coming |= s->cards[i].word == again.word;
        }
        if (!coming) put(s, end + 1, again);
    }
    s->at++;
}

bool session_rate(Session *s, Rating rating) {
    const Card *c = session_card(s);
    if (!c || c->round != SEE) return false;
    bool first = s->rated[c->word] < 0;
    if (first) s->rated[c->word] = rating;
    session_next(s, rating == FORGOT);
    return first;
}

void session_place(const Session *s, int *at, int *of) {
    const Card *c = session_card(s);
    *at = *of = 0;
    for (int i = 0; c && i < s->count; i++) if (s->cards[i].round == c->round) { ++*of; *at += i <= s->at; }
}
