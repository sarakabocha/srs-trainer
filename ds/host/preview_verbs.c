// Plays the verb grill, right and wrong, with the pen and the buttons, and saves pictures.
#include "../source/stall.h"
#include <stdio.h>
#include <string.h>

static int shots, failed;
static bool quiet;
static const char *out;
static long now;

static void shoot(const char *name) {
    if (quiet) return;
    char path[300];
    snprintf(path, sizeof path, "%s/verbs-%02d-%s.ppm", out, shots++, name);
    FILE *f = fopen(path, "wb");
    if (!f) return;
    fprintf(f, "P6 %d %d 255\n", WIDTH, HEIGHT * 2);
    for (int i = 0; i < WIDTH * HEIGHT * 2; i++) {
        Color c = i < WIDTH * HEIGHT ? top_screen.px[i] : bottom_screen.px[i - WIDTH * HEIGHT];
        unsigned char p[3] = { (c & 31) * 255 / 31, (c >> 5 & 31) * 255 / 31, (c >> 10 & 31) * 255 / 31 };
        fwrite(p, 1, 3, f);
    }
    fclose(f);
}

static Changes step(Input in) { return game_step(&in, now); }
static void tap(int x, int y) { step((Input){ .touched = true, .touching = true, .tx = x, .ty = y }); step((Input){ 0 }); }
static bool at(const char *view) { return !strcmp(game_view(), view); }
static void expect(bool ok, const char *what) { if (!ok) { failed++; printf("FAILED: %s (at %s)\n", what, game_view()); } }


static int heard[SOUNDS];
static Sound last;
static void listen(Sound s) { heard[s]++; last = s; }

static void rest(int n) { while (n--) step((Input){ 0 }); }

static void answer(bool ok) {
    static const int four[4][2] = { { 60, 96 }, { 190, 96 }, { 60, 140 }, { 190, 140 } };
    int i = (grill_right() + !ok) % 4;
    tap(four[i][0], four[i][1]);
}

static void drag(int tray) {
    for (int i = 0; i <= 10; i++) step((Input){ .touched = !i, .touching = true, .tx = 128 + (46 + tray * 82 - 128) * i / 10, .ty = 42 + i * 8 });
    step((Input){ 0 });
}

static void sort_all(int wrong) {
    for (int guard = 0; guard < 30 && at("sorting"); guard++) {
        bool ok = guard != wrong;
        if (guard < 2) shoot("sorting");
        drag((grill_right() + !ok) % 3); expect(at("sorted") && last == (ok ? RIGHT : WRONG_ONE), "A verb lands on a tray, and sounds like it");
        if (guard < 2 || !ok) shoot(ok ? "sorted" : "sorted-wrong");
        tap(128, 34);
    }
}

static void grill_all(int wrong) {
    for (int guard = 0, slips = 0; guard < 200 && (at("grilling") || at("verb-writing")); guard++) {
        bool ok = true;
        if (at("verb-writing")) {
            shoot("write");
            for (int i = 0; i < 9; i++) step((Input){ .touched = !i, .touching = true, .tx = 40 + i * 6, .ty = 60 + i * 4 });
            expect(step((Input){ 0 }).stay_awake, "The lid can stamp");
            if (wrong >= 0) step((Input){ .lid = true }); else { tap(190, 165); expect(at("verb-stamping"), "The stamp"); rest(31); }
            expect(at("verb-checking"), "Then the answer shows"); shoot("check");
            tap(190, 165);
        } else {
            ok = slips++ != wrong;
            if (guard < 8) shoot("grilling");
            answer(ok);
            expect(at("grilled-step") || at("grilled"), "Every answer stops to say why");
        }
        const char *here = game_view();
        shoot(ok ? here : "grilled-wrong");
        rest(200); expect(at(here), "It waits for Next");
        tap(128, 165); expect(!at(here), "Next goes on");
    }
}

static void rush_all(int wrong, int slow) {
    for (int guard = 0; guard < 40 && at("rushing"); guard++) {
        if (guard < 2) { rest(60); shoot("rushing"); }
        if (guard == slow) { rest(500); expect(at("rushed"), "Patience runs out"); } else answer(guard != wrong);
        expect(at("rushed"), "An order is over");
        if (guard < 6) shoot("rushed");
        rest(46); if (at("rushed")) tap(128, 165);
    }
}

int main(int argc, char **argv) {
    if (argc < 5) return 1;
    out = argv[4];
    Setup s = { .art = argv[1], .card = argv[2], .time = now = day_parse(argv[3]) * 86400L + 36000, .seed = 3, .play = listen };
    if (!game_start(&s)) return puts("The art can't be read"), 1;
    const Library *l = game_library();
    int sessions = l->sessions, coins = l->coins;
    Day next = l->words[0].next;
    #define OPEN_GRILL() do { tap(190, 166); expect(at("verbs"), "The menu opens"); } while (0)
    shoot("home");
    OPEN_GRILL(); shoot("menu");
    expect(!step((Input){ .start = true }).quit && at("open"), "START goes back without leaving the game");
    OPEN_GRILL(); tap(128, 166); expect(at("open"), "So does Back");

    // A whole round without a mistake
    OPEN_GRILL(); tap(128, 60); expect(at("verbs-intro") && last == TAP, "Sorting has a title screen"); shoot("intro-sort");
    tap(128, 60); sort_all(-1);
    expect(at("verbs-intro") && l->coins == coins + 60, "Six sorted, and saved"); shoot("intro-grill");
    tap(128, 60); grill_all(-1);
    expect(at("verbs-intro") && l->coins == coins + 110, "Five grilled"); shoot("intro-rush");
    tap(128, 60); rush_all(-1, -1);
    expect(at("verbs-end") && l->coins == coins + 230 && last == FINISH && heard[STREAK] == 2 && !heard[WRONG_ONE], "Ten served, with two streaks of five"); shoot("end");
    tap(128, 160); expect(at("verbs"), "Back to the menu");

    // Only one part, with mistakes: what's missed comes again once and earns nothing then
    coins = l->coins; tap(46, 130); expect(at("sorting"), "Sort alone starts at once");
    sort_all(0); expect(at("verbs-end") && l->coins == coins + 50, "One missed, sorted again"); shoot("end-sort"); tap(128, 160);
    coins = l->coins; tap(128, 130); expect(at("grilling"), "Grill alone starts at once");
    grill_all(1); expect(at("verbs-end") && l->coins == coins + 40, "One slipped"); shoot("end-grill"); tap(128, 160);
    coins = l->coins; tap(210, 130); expect(at("verbs-intro"), "Rush hour is announced"); tap(128, 60);
    rush_all(1, 3); expect(at("verbs-end") && l->coins == coins + 90, "Two missed, one streak of five"); shoot("end-rush"); tap(128, 160);

    // Skipping, putting a verb back, and leaving halfway
    tap(128, 60); tap(128, 165); tap(128, 165); tap(128, 165); expect(at("verbs"), "Skipping all of it leads to the menu");
    tap(46, 130);
    static Screen kept;
    kept = bottom_screen;
    for (int i = 0; i < 6; i++) step((Input){ .touched = !i, .touching = true, .tx = 128 + i, .ty = 42 });
    step((Input){ 0 }); expect(at("sorting") && !memcmp(&kept, &bottom_screen, sizeof kept), "Let go beside the trays, it goes back");
    coins = l->coins; drag(grill_right()); tap(128, 34); kept = bottom_screen;
    expect(!step((Input){ .start = true }).quit && at("leaving"), "START asks first"); shoot("leaving");
    step((Input){ .a = true }); expect(at("sorting") && !memcmp(&kept, &bottom_screen, sizeof kept), "And can go on");
    step((Input){ .start = true }); tap(60, 165); expect(at("open") && l->coins == coins + 10, "Leaving keeps the coins");
    expect(l->sessions == sessions && l->words[0].next == next, "It's no session, and no review moved");
    static Library saved;
    expect(store_load(&saved, argv[2]) == STORE_OK && saved.coins == l->coins, "It's saved");

    // Many rounds with other seeds, for whatever only comes up now and then
    OPEN_GRILL();
    quiet = true;
    for (int i = 0; i < 60; i++) {
        rest(i * 7 % 13);
        tap(128, 60); tap(128, 60); sort_all(i % 7); tap(128, 60); grill_all(i % 9); tap(128, 60); rush_all(i % 11, i % 5);
        expect(at("verbs-end"), "Another round"); tap(128, 160);
    }
    int before = heard[TAP];
    for (int i = 0; i < 5; i++) tap(4, 4);
    expect(heard[TAP] == before, "Touching nothing makes no sound");
    for (int i = 0; i < SOUNDS; i++) expect(heard[i], "Every sound is heard");
    printf("verbs: %d failed\n", failed);
    return failed != 0;
}
