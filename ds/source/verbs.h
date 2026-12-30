// The verbs of the verb grill, how well each kind goes, and which ones a round takes. Nothing here draws.
#pragma once
#include "srs.h"

// The families that change, in the order of their trays, and the other things to get right.
typedef enum { D_VERB, B_VERB, S_VERB, REU_VERB, EU_VERB, H_VERB, FAMILIES, L_VERB = FAMILIES, VOWEL, REGULAR, ENDING, SKILLS } Skill;
enum { ENDINGS = 6, WRONG = 4, SORTED = 6, GRILLED = 5, RUSHED = 10, ORDERS = 24 };

typedef struct {
    const char *ko, *stem, *rule; // the form, the stem as it is in there, and why
    int change;                   // its place among changes_of(), or -1 if that isn't asked
    const char *wrong[WRONG];
    int wrong_count;
} Form;

typedef struct {
    const char *ko, *present, *past, *base;
    Skill family, group;          // the group is what it looks like: 닫다 belongs with 듣다. REGULAR if it's like none.
    bool adjective, me;           // about me, or about it
    Form forms[ENDINGS];
    int missed;                   // comes up more often until it's 0 again
} Verb;

typedef struct { const Verb *verb; int ending; bool again; } Order;

bool verbs_load(const char *root); // the folder with verbs.tsv
int verbs_count(void);
Verb *verb_at(int i);
// How it went so far, in verbs.tsv on the SD card. The iPhone app doesn't read it.
void verbs_read(const char *folder);
bool verbs_write(const char *folder);
int skill_score(Skill s);  // 0 to 100
int ending_score(int ending);
void verbs_note(const Verb *v, Skill skill, int ending, bool right); // the ending is -1 if it wasn't about one

const char *const *changes_of(Skill group); // four things that can happen to a stem
const char *ending_name(int ending, bool adjective);
const char *ending_meaning(int ending);
void stem_reason(const Verb *v, int ending, char *out, size_t size); // why the stem changes there, or doesn't
void verb_meaning(const Verb *v, char *out, size_t size);       // to listen
void verb_cue(const Verb *v, int ending, char *out, size_t size); // if I listen

// Two families, more often those that go badly.
void round_families(Skill pair[2], unsigned *seed);
const Verb *family_example(Skill family); // on its tray, so it's never one to sort
int round_sort(Order out[], const Skill pair[2], const Library *l, unsigned *seed);
// After sorting, two of the verbs from there come back.
int round_grill(Order out[], const Skill pair[2], const Order *sorted, int sorted_count, const Library *l, unsigned *seed);
int round_rush(Order out[], const Order *used, int used_count, unsigned *seed);
// The right form among three others: one with another ending if `mixed`. Returns its place.
int form_choices(const Order *o, bool mixed, const char *out[4], unsigned *seed);
int ending_choices(const Order *o, const char *out[4], unsigned *seed);
