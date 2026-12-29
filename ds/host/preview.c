// Plays a whole day on the Mac with made-up touches, saving a picture of each screen.
#include "../source/game.h"
#include <stdio.h>
#include <string.h>

static int shots, lids;
static const char *out;

static void shoot(const char *name) {
    char path[300];
    snprintf(path, sizeof path, "%s/%02d-%s.ppm", out, shots++, name);
    FILE *f = fopen(path, "wb");
    fprintf(f, "P6 %d %d 255\n", WIDTH, HEIGHT * 2 + 12);
    for (int y = 0; y < HEIGHT * 2 + 12; y++) for (int x = 0; x < WIDTH; x++) {
        Color c = y < HEIGHT ? top_screen.px[y * WIDTH + x] : y < HEIGHT + 12 ? 0x8842 : bottom_screen.px[(y - HEIGHT - 12) * WIDTH + x];
        unsigned char p[3] = { (c & 31) * 255 / 31, (c >> 5 & 31) * 255 / 31, (c >> 10 & 31) * 255 / 31 };
        fwrite(p, 1, 3, f);
    }
    fclose(f);
}

static long now;
static Changes step(Input in) { return game_step(&in, now); }
static void rest(int n) { while (n--) step((Input){ 0 }); }
static void tap(int x, int y) { step((Input){ .touched = true, .touching = true, .tx = x, .ty = y }); step((Input){ 0 }); }
static void stroke(int x1, int y1, int x2, int y2) {
    for (int i = 0; i <= 8; i++) step((Input){ .touched = i == 0, .touching = true, .tx = x1 + (x2 - x1) * i / 8, .ty = y1 + (y2 - y1) * i / 8 });
    step((Input){ 0 });
}
static void scribble(void) { stroke(40, 60, 74, 58); stroke(74, 58, 70, 84); stroke(55, 78, 54, 98); stroke(34, 102, 80, 98); stroke(92, 50, 91, 126); stroke(92, 84, 106, 83); }

int main(int argc, char **argv) {
    // art folder, card folder or "-", today, picture folder
    out = argv[4];
    Setup s = { .art = argv[1], .card = strcmp(argv[2], "-") ? argv[2] : NULL, .time = now = day_parse(argv[3]) * 86400L + 36000, .seed = 3 };
    if (!game_start(&s)) return puts("The art can't be read"), 1;
    shoot("open");
    int before = game_library()->sessions;
    // Any fifth word: choose Practice under the main button
    tap(128, argc > 5 ? 165 : 90);
    shoot("first");
    for (int guard = 0; guard < 80 && game_library()->sessions == before; guard++) {
        // The game doesn't say where it is, so this follows what a person would do: the order of rounds is known
        tap(128, 80);  shoot("tap-middle");
        scribble();
        if (guard % 3 == 0) tap(128, 165);
        shoot("wrote-or-hint");
        // Every other time the lid does the stamping
        if (guard % 2) { bool wrote = step((Input){ 0 }).stay_awake; step((Input){ .lid = true }); step((Input){ 0 }); if (wrote) lids += !step((Input){ 0 }).stay_awake; shoot("lid"); }
        else { tap(210, 165); shoot("tap-right"); }
        rest(31);      shoot("after-stamp");
        tap(guard == 1 ? 40 : 210, 165); shoot("judged");
        rest(80);
    }
    // Then the story and the cooking, choosing from the upper left on until it's right
    static const int at[4][2] = { { 60, 90 }, { 190, 90 }, { 60, 130 }, { 190, 130 } };
    int told = 0, cooked = 0;
    for (int guard = 0; guard < 200 && strcmp(game_view(), "closed"); guard++) {
        char name[32];
        snprintf(name, sizeof name, "%s", game_view());
        shoot(name);
        told += !strcmp(name, "gossip");
        cooked += !strcmp(name, "cooked");
        if (strcmp(name, "cooked")) for (int i = 0; i < 4 && !strcmp(game_view(), name); i++) { tap(at[i][0], at[i][1]); if (!i) shoot("tried"); }
        else tap(128, 165);
        if (!strcmp(game_view(), "gossip")) { shoot("told"); tap(200, 165); }
    }
    shoot("closed");
    tap(128, 160);
    shoot("reopened");
    const Library *l = game_library();
    printf("%d story screens, %d cooked\n", told, cooked);
    printf("%d words, %d sessions, %d coins, %d stamped with the lid\n", l->count, l->sessions, l->coins, lids);
    return l->sessions != before + 1 || !lids || !cooked;
}
