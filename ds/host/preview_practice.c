// Practices one kind at a time on a day without customers, checking where each ends, and saves pictures.
#include "../source/game.h"
#include <stdio.h>
#include <string.h>

static int shots, failed;
static const char *out;
static long now;

static void shoot(const char *name) {
    char path[300];
    snprintf(path, sizeof path, "%s/practice-%02d-%s.ppm", out, shots++, name);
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

// Presses A until the view comes, and notes whether another one was passed on the way.
static bool go_to(const char *view, const char *never) {
    bool passed = false;
    for (int i = 0; i < 9000 && !at(view); i++) { step((Input){ .a = i % 2 == 0 }); passed |= at(never); }
    expect(at(view), view);
    return passed;
}

int main(int argc, char **argv) {
    // art folder, card folder, today, picture folder
    if (argc < 5) return 1;
    out = argv[4];
    Setup s = { .art = argv[1], .card = argv[2], .time = now = day_parse(argv[3]) * 86400L + 36000, .seed = 3 };
    if (!game_start(&s)) return puts("The art can't be read"), 1;
    const Library *l = game_library();
    int sessions = l->sessions;
    Day next = l->words[0].next;
    shoot("open");

    tap(60, 130); expect(at("asking"), "Remember starts with a word");
    expect(!go_to("closed", "writing"), "Remember has no writing");
    shoot("remembered"); tap(128, 160);
    expect(at("open") && l->sessions == sessions + 1, "Remember counts as a session");

    tap(190, 130); expect(at("writing"), "Write starts with a ticket");
    int coins = l->coins;
    step((Input){ .a = true }); while (!at("comparing")) step((Input){ 0 });
    step((Input){ .y = true }); // missed once, so it comes again but counts once
    expect(!go_to("closed", "asking"), "Write asks for no meaning");
    shoot("wrote"); tap(128, 160);
    expect(at("open") && l->sessions == sessions + 2 && l->coins == coins + 10 * l->count, "Write counts every word once");

    tap(60, 166); expect(at("gossip"), "Gossip starts"); shoot("gossip");
    expect(!step((Input){ .start = true }).quit && at("open"), "START skips back without leaving the game");
    tap(60, 166);
    for (int i = 0; i < 400 && at("gossip"); i++) step((Input){ .a = i % 4 == 0, .b = i % 4 == 1, .x = i % 4 == 2, .y = i % 4 == 3 });
    expect(at("open"), "Gossip ends on the opening screen");

    tap(190, 166); expect(at("cooking"), "Hanja starts without a title"); shoot("hanja");
    step((Input){ .a = true }); expect(at("cooked"), "One is cooked");
    step((Input){ .a = true }); expect(at("cooking"), "Then the next");
    step((Input){ .start = true }); expect(at("open"), "Hanja ends on the opening screen");
    expect(l->sessions == sessions + 2 && l->words[0].next == next, "Gossip and Hanja are no sessions, and no review moved");

    tap(128, 60); expect(at("asking"), "Everything starts with a word");
    expect(go_to("gossip", "writing"), "Everything has writing");
    step((Input){ .start = true }); expect(at("kitchen"), "Hanja has a title screen"); shoot("kitchen");
    tap(128, 165); expect(at("closed"), "Skip passes over both words");
    shoot("closed"); tap(128, 160);
    tap(128, 60); go_to("gossip", ""); step((Input){ .start = true });
    tap(128, 60); expect(at("cooking"), "Start cooking");
    printf("practice: %d failed\n", failed);
    return failed != 0;
}
