// The review rules, the same as in the iPhone app's TrainerCore. Nothing here depends on the DS.
#pragma once
#include <stdbool.h>
#include <stddef.h>

// A day as a number, counted from 1970-01-01.
typedef int Day;
#define NO_DAY (-1)

Day day_from(int year, int month, int day);
Day day_parse(const char *text); // "2026-12-29"; NO_DAY if it isn't one
void day_text(Day day, char out[11]);

typedef enum { FORGOT, VAGUELY, KNEW } Rating;

typedef struct {
    char *ko, *en, *hook; // the hook is "" if there is none
    int level, hard;
    Day next, added;
    Day introduced; // NO_DAY while the word waits its turn
    int order;      // place in the waiting line, lowest first
} Word;

typedef struct {
    Word *words;
    int count, room;
    int weekly;     // new words a week
    int week_start; // 0 is Sunday
    int sessions, streak, coins;
    Day last;
    // Which words.tsv from the iPhone this grew from, and how much of the log was in it
    long made, read, read_time;
} Library;

enum { TOP_LEVEL = 7, REVIEWS_PER_DAY = 20 };

unsigned chance(unsigned *seed, unsigned below); // a random number from 0

Word *library_add(Library *l, const char *ko, const char *en, const char *hook);
Word *library_find(const Library *l, const char *ko);
void library_free(Library *l);

bool word_studied(const Word *w);
void library_rate(Word *w, Rating rating, Day today);
// Ahead of time: true if it changed the word's review.
bool library_practice(Word *w, Rating rating, Day today);
void library_introduce(Word *w, Day today);
int library_left_this_week(const Library *l, Day today);
void library_finish(Library *l, Day today);
// An answer from the log, as the iPhone app reads it too (DSi.swift).
void library_replay(Library *l, const char *ko, const char *round, const char *result, Day day);

typedef struct {
    int reviews[REVIEWS_PER_DAY], fresh[12]; // places in Library.words
    int review_count, fresh_count;
} Plan;

Plan library_plan(const Library *l, Day today);
Plan library_extra(const Library *l, Day today); // another day's worth, inside the week's limit
Plan library_practice_plan(const Library *l, unsigned seed); // words already started, whenever they're due

// One sitting: every word goes through one round before the next round starts.
typedef enum { MEET, SEE, WRITE } Round;
typedef struct { int word; Round round; } Card;
typedef struct {
    Card *cards;
    int count, room, at;
    signed char *rated; // by word: the first rating, or -1
} Session;

void session_start(Session *s, const Library *l, const Plan *plan, unsigned seed);
void session_only(Session *s, Round round); // leaves out the other rounds, before it begins
void session_free(Session *s);
const Card *session_card(const Session *s); // NULL when finished
bool session_rate(Session *s, Rating rating); // true if it counts for the schedule
void session_next(Session *s, bool repeat);
void session_place(const Session *s, int *at, int *of); // within the round
