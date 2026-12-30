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

    tap(46, 130); expect(at("asking"), "Remember starts with a word");
    expect(!go_to("closed", "writing"), "Remember has no writing");
    shoot("remembered"); tap(128, 160);
    expect(at("open") && l->sessions == sessions + 1, "Remember counts as a session");

    tap(128, 130); expect(at("writing"), "Write starts with a ticket");
    int coins = l->coins;
    step((Input){ .a = true }); while (!at("comparing")) step((Input){ 0 });
    step((Input){ .y = true }); // missed once, so it comes again but counts once
    expect(!go_to("closed", "asking"), "Write asks for no meaning");
    shoot("wrote"); tap(128, 160);
    expect(at("open") && l->sessions == sessions + 2 && l->coins == coins + 10 * l->count, "Write counts every word once");

    tap(210, 130); expect(at("gossip"), "Gossip starts"); shoot("gossip");
    expect(!step((Input){ .start = true }).quit && at("open"), "START skips back without leaving the game");
    tap(210, 130);
    for (int i = 0; i < 400 && at("gossip"); i++) step((Input){ .a = i % 4 == 0, .b = i % 4 == 1, .x = i % 4 == 2, .y = i % 4 == 3 });
    expect(at("open"), "Gossip ends on the opening screen");

    tap(60, 166); expect(at("cooking"), "Hanja starts without a title"); shoot("hanja");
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

    // Leaving halfway, on a day with customers
    step((Input){ .start = true }); step((Input){ .start = true }); tap(128, 160); expect(at("open"), "Back at the start");
    now += 40 * 86400L; step((Input){ 0 });
    int today = now / 86400, due = 0, left = 0;
    for (int i = 0; i < l->count; i++) due += l->words[i].next <= today;
    sessions = l->sessions; coins = l->coins;
    expect(due > 1, "Several customers are waiting");
    tap(128, 60); expect(at("asking"), "The day starts");
    static Screen kept;
    kept = bottom_screen;
    expect(!step((Input){ .start = true }).quit && at("leaving"), "START asks first"); shoot("leaving");
    expect(!step((Input){ .start = true }).quit && at("asking"), "START again goes back");
    step((Input){ .start = true }); tap(190, 165);
    expect(at("asking") && !memcmp(&kept, &bottom_screen, sizeof kept), "Keep going brings the same screen back");
    step((Input){ .a = true }); step((Input){ .a = true }); expect(at("served"), "One is served");
    step((Input){ .start = true }); expect(at("leaving"), "START asks while serving, too");
    expect(l->coins == coins && l->sessions == sessions, "Nothing is settled before the answer");
    tap(60, 165); expect(at("open"), "Leave goes to the opening screen"); shoot("left");
    for (int i = 0; i < l->count; i++) left += l->words[i].next <= today;
    expect(left == due - 1, "Only the one served has a new date");
    expect(l->sessions == sessions && l->coins == coins + 10, "It counts as no session, and the one served has paid");
    static Library saved;
    expect(store_load(&saved, argv[2]) == STORE_OK && saved.coins == l->coins && saved.sessions == l->sessions, "It's saved");
    for (int i = 0; i < l->count; i++) { const Word *w = library_find(&saved, l->words[i].ko); expect(w && w->next == l->words[i].next, "Every date is saved"); }
    // The ink is still there after changing one's mind, and still belongs to the ticket
    tap(128, 60); go_to("writing", "");
    for (int i = 0; i < 9; i++) step((Input){ .touched = !i, .touching = true, .tx = 40 + i * 6, .ty = 60 + i * 4 });
    step((Input){ 0 }); kept = bottom_screen;
    step((Input){ .start = true }); expect(!step((Input){ 0 }).stay_awake, "The lid is no stamp while it asks");
    step((Input){ .lid = true }); expect(at("leaving"), "Closing the lid answers nothing");
    step((Input){ .b = true }); expect(at("writing") && !memcmp(&kept, &bottom_screen, sizeof kept), "What was written is still there"); shoot("ink");
    step((Input){ .a = true }); expect(at("stamping"), "Then it can be stamped");
    step((Input){ .start = true }); expect(at("stamping"), "Not during the stamp");
    while (at("stamping")) step((Input){ 0 });
    step((Input){ .start = true }); step((Input){ .y = true }); expect(at("open"), "Leaving from the ticket");
    tap(128, 60); expect(!at("open"), "And a new lesson can start");
    printf("practice: %d failed\n", failed);
    return failed != 0;
}
