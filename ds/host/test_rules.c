// Runs on the Mac. The expectations are those of TrainerCoreTests.swift.
#include "../source/cook.h"
#include "../source/store.h"
#include "../source/story.h"
#include "../source/verbs.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int failed, checked;
#define CHECK(x) (checked++, (x) ? 0 : (failed++, printf("FAILED line %d: %s\n", __LINE__, #x)))

static const char *folder;
static void file(const char *name, const char *text) { char p[300]; snprintf(p, 300, "%s/%s", folder, name); FILE *f = fopen(p, "wb"); fputs(text, f); fclose(f); }
static void gone(const char *name) { char p[300]; snprintf(p, 300, "%s/%s", folder, name); remove(p); }

static Library many(int n, int weekly, Day today) {
    Library l = { .weekly = weekly, .last = NO_DAY };
    for (int i = 0; i < n; i++) {
        char ko[32], en[32];
        snprintf(ko, 32, "단어%d", i); snprintf(en, 32, "word %d", i);
        Word *w = library_add(&l, ko, en, "");
        w->added = today; w->order = i + 1;
    }
    return l;
}

int main(int argc, char **argv) {
    folder = argv[1];
    Day sunday = day_parse("2026-12-27");
    char t[11];

    // Days
    CHECK(day_parse("1970-01-01") == 0 && day_parse("nope") == NO_DAY && day_parse("-") == NO_DAY);
    for (Day d = 0; d < 40000; d++) { day_text(d, t); if (day_parse(t) != d) { CHECK(!"day round trip"); break; } }
    day_text(day_parse("2026-12-31") + 1, t); CHECK(!strcmp(t, "2027-01-01"));
    day_text(day_parse("2028-02-28") + 1, t); CHECK(!strcmp(t, "2028-02-29"));

    // Pace: a big list still gives only the week's words
    Library l = many(200, 10, sunday);
    int want[] = { 2, 2, 2, 2, 2, 0, 0 };
    for (int d = 0; d < 7; d++) {
        Plan p = library_plan(&l, sunday + d);
        CHECK(p.fresh_count == want[d]);
        for (int i = 0; i < p.fresh_count; i++) library_rate(&l.words[p.fresh[i]], KNEW, sunday + d);
    }
    CHECK(library_plan(&l, sunday + 7).fresh_count == 2);
    library_free(&l);
    l = many(50, 12, sunday);
    int total = 0;
    for (Plan p; (p = library_extra(&l, sunday)).fresh_count;) { total += p.fresh_count; for (int i = 0; i < p.fresh_count; i++) library_introduce(&l.words[p.fresh[i]], sunday); }
    CHECK(total == 12 && library_plan(&l, sunday).fresh_count == 0);
    library_free(&l);
    l = many(60, 10, sunday);
    for (int i = 0; i < 60; i++) library_introduce(&l.words[i], day_parse("2026-11-01"));
    CHECK(library_plan(&l, sunday).review_count == 20);
    library_free(&l);

    // Schedule
    Word w = { .ko = "막상", .en = "actually", .hook = "", .added = sunday, .next = NO_DAY, .introduced = NO_DAY };
    int gaps[] = { 3, 7, 14, 30, 60, 120, 240, 240 };
    for (int i = 0; i < 8; i++) { library_rate(&w, KNEW, sunday); CHECK(w.next - sunday == gaps[i]); }
    w.level = 3; w.hard = 0; library_rate(&w, FORGOT, sunday);
    CHECK(w.level == 2 && w.hard == 1 && w.next == sunday + 1);
    w.level = 3; library_rate(&w, VAGUELY, sunday); CHECK(w.level == 3 && w.next == sunday + 10);
    Word back = { .added = 100, .next = 200, .level = 3, .introduced = NO_DAY };
    Word known = back;
    library_rate(&known, KNEW, sunday); CHECK(known.next == day_parse("2027-01-26"));
    library_rate(&back, FORGOT, sunday); CHECK(back.level == 0 && back.introduced == sunday);

    // Practice ahead of time leaves the review alone, unless the word is forgotten
    Word p1 = { .introduced = sunday - 5, .level = 3, .next = sunday + 9, .added = sunday - 5 };
    CHECK(!library_practice(&p1, KNEW, sunday) && !library_practice(&p1, VAGUELY, sunday) && p1.level == 3 && p1.next == sunday + 9);
    CHECK(library_practice(&p1, FORGOT, sunday) && p1.level == 2 && p1.next == sunday + 1);
    CHECK(!library_practice(&p1, FORGOT, sunday) && p1.level == 2 && p1.hard == 1);
    CHECK(library_practice(&p1, KNEW, sunday + 1) && p1.level == 3 && p1.next == sunday + 15);
    Word idle = { .introduced = NO_DAY, .next = NO_DAY };
    CHECK(!library_practice(&idle, FORGOT, sunday) && idle.hard == 0);
    l = many(50, 10, sunday);
    CHECK(library_practice_plan(&l, 1).review_count == 0);
    for (int i = 0; i < 45; i++) library_introduce(&l.words[i], sunday);
    bool picked[50] = { 0 };
    for (int k = 0; k < 60; k++) {
        Plan some = library_practice_plan(&l, k);
        bool now[50] = { 0 };
        CHECK(some.review_count == 20 && some.fresh_count == 0);
        for (int i = 0; i < 20; i++) { CHECK(!now[some.reviews[i]]); now[some.reviews[i]] = picked[some.reviews[i]] = true; }
    }
    for (int i = 0; i < 50; i++) CHECK(picked[i] == (i < 45));
    library_free(&l);

    // Session: a forgotten word comes back at the end of its round, and only the first rating counts
    l = many(3, 10, sunday);
    for (int i = 0; i < 2; i++) library_introduce(&l.words[i], sunday - 9);
    Plan p = library_plan(&l, sunday);
    CHECK(p.review_count == 2 && p.fresh_count == 1);
    Session s = { 0 };
    session_start(&s, &l, &p, 7);
    CHECK(s.count == 7 && s.cards[0].round == MEET && s.cards[0].word == 2);
    session_next(&s, false);
    int first = session_card(&s)->word, at, of;
    CHECK(session_rate(&s, FORGOT)); CHECK(s.count == 8 && s.cards[4].word == first && s.cards[4].round == SEE);
    session_place(&s, &at, &of); CHECK(at == 2 && of == 4);
    session_rate(&s, KNEW); session_rate(&s, KNEW);
    CHECK(!session_rate(&s, KNEW) && s.rated[first] == FORGOT);
    CHECK(session_card(&s)->round == WRITE);
    int missed = session_card(&s)->word;
    session_next(&s, true); CHECK(s.count == 9 && s.cards[8].word == missed);
    while (session_card(&s)) session_next(&s, false);
    // Practice of one kind keeps a single round
    session_start(&s, &l, &p, 7); session_only(&s, WRITE);
    CHECK(s.count == 3 && s.cards[0].round == WRITE && s.cards[2].round == WRITE);
    session_start(&s, &l, &p, 7); session_only(&s, SEE);
    CHECK(s.count == 3 && s.cards[0].round == SEE && s.cards[2].round == SEE);
    session_free(&s);
    library_finish(&l, sunday); library_finish(&l, sunday); library_finish(&l, sunday + 1); CHECK(l.streak == 2 && l.sessions == 3);
    library_finish(&l, sunday + 5); CHECK(l.streak == 1);
    library_free(&l);

    // Files
    Library a = { 0 }, b = { 0 };
    CHECK(store_load(&a, folder) == STORE_EMPTY);
    file("words.tsv", "#stall\t1\t12\t0\t14\t3\t2026-12-26\t0\n과제\tassignment\t과자\t2\t1\t2026-12-27\t2026-12-01\t2026-12-02\t1\n급식\tschool lunch\t\t0\t0\t-\t2026-12-20\t-\t2\n#end\t2\n");
    CHECK(store_load(&a, folder) == STORE_OK && a.count == 2 && a.weekly == 12 && a.sessions == 14 && a.words[1].introduced == NO_DAY);
    library_rate(&a.words[0], KNEW, sunday); a.coins = 30;
    CHECK(store_save(&a, folder) && store_save(&a, folder));
    // A newer words.tsv adds and corrects, and leaves progress alone
    file("words.tsv", "#stall\t1\t8\t0\t0\t0\t-\t0\r\n과제\thomework\t\t0\t0\t-\t2026-12-01\t-\t1\r\n갑자기\tsuddenly\t\t0\t0\t-\t2026-12-28\t-\t2\r\n#end\t2\r\n");
    CHECK(store_load(&b, folder) == STORE_OK && b.count == 3 && b.weekly == 8 && b.coins == 30 && b.sessions == 14);
    CHECK(b.words[0].level == 3 && b.words[0].next == sunday + 14 && !strcmp(b.words[0].en, "homework") && !*b.words[0].hook);
    CHECK(!strcmp(b.words[2].ko, "갑자기") && b.words[2].order == 3);
    // The power went after the old file was removed
    char x[300], y[300]; snprintf(x, 300, "%s/progress.tsv", folder); snprintf(y, 300, "%s/progress.new", folder); rename(x, y);
    CHECK(store_load(&b, folder) == STORE_OK && b.words[0].level == 3);
    // The power went while the new one was being written
    rename(y, x); file("progress.new", "#stall\t1\t8\t0\t0\t0\t-\t0\n과제\thom");
    CHECK(store_load(&b, folder) == STORE_OK && b.words[0].level == 3);
    // Damaged progress is reported, not replaced
    gone("progress.new"); file("progress.tsv", "#stall\t1\t8\t0\t0\t0\t-\t0\n과제\thom");
    CHECK(store_load(&b, folder) == STORE_BROKEN && b.count == 0);
    gone("progress.tsv"); gone("words.tsv");
    // A newer file from the iPhone app replaces progress, and answers it hadn't read are added again. 1798329600 is the 27th.
#define ROWS "\n과제\tassignment\t\t2\t0\t2026-12-27\t2026-12-01\t2026-12-02\t1\n급식\tschool lunch\t\t0\t0\t-\t2026-12-20\t-\t2\n#end\t2\n"
    file("log.tsv", "1798329600\t과제\tsee\tforgot\n1798329605\t과제\tsee\tknew\n1798329610\t급식\tmeet\t-\n1798329620\t-\tdone\t-\n17983");
    file("words.tsv", "#stall\t1\t10\t0\t5\t1\t2026-12-26\t0\t100\t1\t1798329600" ROWS);
    file("progress.tsv", "#stall\t1\t10\t0\t1\t1\t2026-12-20\t70\t50\t0\t0" ROWS);
    CHECK(store_load(&a, folder) == STORE_OK && a.made == 100 && a.coins == 70 && a.sessions == 6 && a.streak == 2 && a.last == sunday);
    CHECK(a.words[0].level == 3 && a.words[0].next == sunday + 14); // the "forgot" was already counted there
    CHECK(a.words[1].introduced == sunday);
    a.words[0].level = 7; store_save(&a, folder);
    CHECK(store_load(&b, folder) == STORE_OK && b.words[0].level == 7 && b.sessions == 6); // taken over once only
    // One that was cut off while copying is left alone
    file("words.tsv", "#stall\t1\t10\t0\t5\t1\t2026-12-26\t0\t200\t1\t1798329600\n과제\tassignment\t\t2\t0\t2026-12-27");
    CHECK(store_load(&b, folder) == STORE_OK && b.made == 100 && b.words[0].level == 7 && b.count == 2);
    gone("progress.tsv"); gone("words.tsv"); gone("log.tsv");
    library_free(&a); library_free(&b);

    // Recipes: 급 of 급식 (給 give + 食 eat) is met, so one new block at a time
    CHECK(cook_load("nitrofs"));
    Library c = { .weekly = 10, .last = NO_DAY };
    library_add(&c, "급식", "school lunch", "")->introduced = sunday;
    library_add(&c, "월급", "salary", ""); // in the list already, so never a recipe
    Block parts[8];
    CHECK(cook_blocks("급식", "school lunch", parts) == 2 && !strcmp(parts[0].character, "給") && !strcmp(parts[0].meaning, "give") && !strcmp(parts[1].sound, "식"));
    CHECK(cook_blocks("쉰", "fifty", parts) == 0);
    Recipe r[2];
    int from = 0;
    for (unsigned seed = 0; seed < 300; seed++) {
        int n = cook_recipes(&c, &from, 1, r, 2, seed);
        CHECK(n == 1 && strcmp(r[0].ko, "월급") && !strcmp(r[0].source, "급식") && !strcmp(r[0].choices[r[0].right], r[0].meaning));
        for (int i = 0; i < 4; i++) for (int k = 0; k < i; k++) CHECK(r[0].choices[i] && strcmp(r[0].choices[i], r[0].choices[k]));
    }
    // One by one, each comes only once
    int cooked = 0;
    while (cooked < 900 && cook_recipes(&c, &from, 1, r, 1, 5)) { cook_done(r[0].ko); cooked++; }
    CHECK(cooked > 0 && cooked < 900);
    c.words[0].introduced = NO_DAY; CHECK(cook_recipes(&c, &from, 0, r, 2, 1) == 0);

    // The story
    Story st;
    CHECK(!story_load(&st, folder) && !story_next(&st, &c));
    file("story.tsv", "#story\t1\nscene\tA\t1\tOld\nline\t\tx\ty\nscene\tB\t0\tNew\nline\t영호\t이 **급식**과 **월급**.\tThis.\t급식\t월급\n#end\t4\n");
    CHECK(story_load(&st, folder) && st.count == 2 && story_next(&st, &c) == &st.scenes[0]); // B has words that haven't been met
    c.words[0].introduced = c.words[1].introduced = sunday;
    CHECK(story_next(&st, &c) == &st.scenes[1]);
    const StoryLine *line = &st.scenes[1].lines[0];
    char text[64];
    story_text(line, 0, text, sizeof text); CHECK(!strcmp(text, "이 \1___\1과 ___."));
    story_text(line, 1, text, sizeof text); CHECK(!strcmp(text, "이 급식과 \1___\1."));
    story_text(line, 2, text, sizeof text); CHECK(!strcmp(text, "이 급식과 \1월급\1."));
    for (int i = 0; i < 8; i++) { char ko[16]; snprintf(ko, 16, "말%d", i); library_add(&c, ko, "word", "")->introduced = i < 5 ? sunday : NO_DAY; }
    for (unsigned n = 0; n < 100; n++) {
        const char *pick[4]; int right;
        unsigned seed = n;
        CHECK(story_choices(line, 0, &c, &seed, pick, &right) == 4 && !strcmp(pick[right], "급식"));
        for (int i = 0; i < 4; i++) { CHECK(strcmp(pick[i], "월급") && library_find(&c, pick[i])->introduced == sunday); for (int k = 0; k < i; k++) CHECK(strcmp(pick[i], pick[k])); }
    }
    // Heard here: the one heard longest ago comes again
    file("log.tsv", "50\tB\theard\t-\n60\tA\theard\t-\n70\tB\theard");
    CHECK(story_load(&st, folder) && story_next(&st, &c) == &st.scenes[1] && st.scenes[1].done);
    file("story.tsv", "#story\t1\nscene\tA\t1\tOld\nline\t\tx\ty\n#end\t4\n"); // cut off
    CHECK(!story_load(&st, folder));
    gone("story.tsv"); gone("log.tsv");
    library_free(&c);

    // The verb grill: every form is there, no wrong one is also right, and rounds hold together
    CHECK(verbs_load("nitrofs") && verbs_count() == 120);
    for (int i = 0; i < verbs_count(); i++) {
        const Verb *v = verb_at(i);
        for (int e = 0; e < ENDINGS; e++) {
            const Form *f = &v->forms[e];
            CHECK(f->wrong_count >= 3 && f->change >= -1 && f->change < 4 && (f->change < 0 || v->group != REGULAR));
            for (int w = 0; w < f->wrong_count; w++) for (int k = 0; k < ENDINGS; k++) CHECK(strcmp(f->wrong[w], v->forms[k].ko));
        }
    }
    verb_cue(verb_at(0), 1, text, sizeof text); CHECK(!strcmp(text, "“I got it”"));
    for (unsigned n = 0; n < 2000; n++) {
        unsigned seed = n * 7919;
        Skill two[2];
        Order o[ORDERS], g[ORDERS], q[ORDERS];
        round_families(two, &seed); CHECK(two[0] < two[1] && two[1] < FAMILIES);
        int each[3] = { 0 };
        CHECK(round_sort(o, two, NULL, &seed) == SORTED);
        for (int i = 0; i < SORTED; i++) {
            each[o[i].verb->family == two[0] ? 0 : o[i].verb->family == two[1] ? 1 : 2]++;
            CHECK(o[i].verb != family_example(two[0]) && o[i].verb != family_example(two[1]) && o[i].verb != family_example(REGULAR));
            for (int k = 0; k < i; k++) CHECK(o[i].verb != o[k].verb);
        }
        CHECK(each[0] == 2 && each[1] == 2 && each[2] == 2);
        CHECK(round_grill(g, two, o, n % 2 ? SORTED : 0, NULL, &seed) == GRILLED);
        CHECK(round_rush(q, g, GRILLED, &seed) == RUSHED);
        for (int i = 0; i < GRILLED; i++) for (int k = 0; k < i; k++) CHECK(g[i].verb != g[k].verb);
        for (int i = 0; i < RUSHED; i++) {
            const char *four[4];
            const Order *a = i < GRILLED ? &g[i] : &q[i];
            int at = form_choices(a, n % 2, four, &seed); CHECK(!strcmp(four[at], a->verb->forms[a->ending].ko));
            for (int k = 0; k < 4; k++) for (int m = 0; m < k; m++) CHECK(strcmp(four[k], four[m]));
            at = ending_choices(a, four, &seed); CHECK(!strcmp(four[at], ending_name(a->ending, a->verb->adjective)));
            for (int k = 0; k < 4; k++) for (int m = 0; m < k; m++) CHECK(strcmp(four[k], four[m]));
        }
    }
    // What goes badly is kept, also if the power went before the new file had its name
    verbs_note(verb_at(5), D_VERB, 2, false); CHECK(skill_score(D_VERB) == 40 && ending_score(2) == 40 && verbs_write(folder));
    CHECK(verbs_load("nitrofs") && skill_score(D_VERB) == 50 && !verb_at(5)->missed);
    snprintf(x, 300, "%s/verbs.tsv", folder); snprintf(y, 300, "%s/verbs.new", folder); rename(x, y);
    verbs_read(folder); CHECK(skill_score(D_VERB) == 40 && ending_score(2) == 40 && verb_at(5)->missed == 2);
    gone("verbs.new"); file("verbs.tsv", "#verbs\t1\nskill\t0\t90\n"); // cut off
    verbs_load("nitrofs"); verbs_read(folder); CHECK(skill_score(D_VERB) == 50);
    gone("verbs.tsv");

    printf("%d checks, %d failed\n", checked, failed);
    return failed != 0;
}
