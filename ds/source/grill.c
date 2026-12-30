#include "stall.h"
#include "verbs.h"
#include <stdio.h>
#include <string.h>

typedef enum { MENU, INTRO, SORTING, SORTED_ONE, GRILLING, STEP_DONE, SERVED_ONE, WRITING_ONE, FLASH, CHECKING, RUSHING, RUSHED_ONE, FINISHED } State;
typedef enum { SORT, GRILL, RUSH, PARTS } Part;
static State state;
static Part part;
static bool whole_round; // or just one part
static const char *folder;
static const Library *library;
static unsigned seed;

static Skill pair[2];
static Order orders[ORDERS];
static int order_count, order_at;
static Order used[SORTED + GRILLED]; // for the rush, once the other parts are over
static int used_count;

static bool right;       // the last answer
static bool slipped;     // a wrong choice on the way to this form
static int choice;       // the last one while grilling, or -1 for a form that was written
static const char *choices[4];
static int right_choice;
typedef enum { CHOOSE_ENDING, CHANGE_STEM, JOIN } Stage;
static Stage stage;

static int all_right, coins, unsettled, streak;
static struct { int right, all; } tally[SKILLS];
static const Verb *missed[3];
static int missed_count;

static int timer, patience, patience_full;
static int chip_x, chip_y, grab_x, grab_y;
static bool dragging;
static Screen aside; // the tray table without the verb on it, or the ticket under the red flash

static const Area start_all = { 8, 8, 240, 104 }, back = { 8, 151, 240, 33 };
static const Area parts[3] = { { 8, 115, 76, 33 }, { 90, 115, 76, 33 }, { 172, 115, 76, 33 } };
static const Area upper = { 8, 8, 240, 132 }, lower = { 8, 146, 240, 38 };
static const Area chip = { 78, 26, 100, 33 }, next_one = { 68, 14, 120, 40 };
static const Area trays[3] = { { 8, 62, 76, 122 }, { 90, 62, 76, 122 }, { 172, 62, 76, 122 } };
static const Area steps[4] = { { 8, 80, 117, 34 }, { 131, 80, 117, 34 }, { 8, 117, 117, 34 }, { 131, 117, 117, 34 } };
static const Area quick[4] = { { 8, 76, 117, 50 }, { 131, 76, 117, 50 }, { 8, 132, 117, 50 }, { 131, 132, 117, 50 } };
static const Area skip = { 78, 156, 100, 28 };
static const Area pair_row[2] = { { 8, 150, 117, 34 }, { 131, 150, 117, 34 } };
static const Area closing = { 8, 134, 240, 50 };

static const Order *order(void) { return &orders[order_at]; }
static const Verb *verb(void) { return order()->verb; }
static const Form *form(void) { return &verb()->forms[order()->ending]; }

// MARK: Answers

static void answer(Skill s, int ending, bool ok) {
    const Verb *v = verb();
    verbs_note(v, s, ending, ok);
    tally[s].all++;
    tally[s].right += ok;
    if (ok) return;
    for (int i = 0; i < missed_count; i++) if (missed[i] == v) return;
    if (missed_count < 3) missed[missed_count++] = v;
}

// One verb is through. A missed one comes again at the end of its part, once, and only the first time earns coins.
static void finish_order(bool ok) {
    right = ok;
    if (ok && !order()->again) { all_right++; coins += 10; unsettled += 10; }
    if (ok) {
        for (int i = 0; i < verbs_count(); i++) if (verb_at(i) == verb() && verb_at(i)->missed && !order()->again) verb_at(i)->missed--;
    } else if (!order()->again && order_count < ORDERS) {
        orders[order_count] = *order();
        orders[order_count++].again = true;
    }
}

static int tray_of(const Verb *v) { return v->family == pair[0] ? 0 : v->family == pair[1] ? 1 : 2; }

// MARK: From one to the next

static void open_stage(Stage s) {
    stage = s;
    if (s == CHOOSE_ENDING) right_choice = ending_choices(order(), choices, &seed);
    else if (s == JOIN) right_choice = form_choices(order(), false, choices, &seed);
    else {
        memcpy(choices, changes_of(verb()->group), sizeof choices);
        right_choice = form()->change;
    }
}

static void open_order(void) {
    slipped = false;
    if (part == SORT) {
        state = SORTING;
        chip_x = chip.x;
        chip_y = chip.y;
        dragging = false;
    } else if (part == GRILL) {
        // The last of them is written, without any help
        if (order_at == GRILLED - 1) state = WRITING_ONE;
        else { state = GRILLING; open_stage(CHOOSE_ENDING); }
    } else {
        state = RUSHING;
        right_choice = form_choices(order(), true, choices, &seed);
        // Eight seconds, and a little less with every order in a row
        patience = patience_full = 480 - (streak < 9 ? streak : 9) * 20;
    }
}

static void open_part(Part p) {
    part = p;
    order_at = 0;
    if (p == SORT) order_count = round_sort(orders, pair, library, &seed);
    else if (p == GRILL) order_count = round_grill(orders, pair, used, used_count, library, &seed);
    else {
        // On its own, or after skipping the others, it needs verbs, too
        if (!used_count) used_count = round_grill(used, pair, NULL, 0, library, &seed);
        order_count = round_rush(orders, used, used_count, &seed);
        streak = 0;
        state = INTRO; // nobody's patience runs out unannounced
        return;
    }
    for (int i = 0; i < order_count; i++) {
        bool there = false;
        for (int k = 0; k < used_count; k++) there |= used[k].verb == orders[i].verb;
        if (!there && used_count < SORTED + GRILLED) used[used_count++] = orders[i];
    }
    if (whole_round) state = INTRO; else open_order();
}

// Returns true if that was the last part.
static bool next_part(void) {
    if (whole_round && part < RUSH) { open_part(part + 1); return false; }
    state = FINISHED;
    return true;
}

static bool next_order(void) {
    if (++order_at >= order_count) return next_part();
    open_order();
    return false;
}

static void start_round(bool whole, Part first) {
    whole_round = whole;
    used_count = all_right = coins = missed_count = 0;
    memset(tally, 0, sizeof tally);
    open_part(first);
}

static void open_menu(void) {
    state = MENU;
    round_families(pair, &seed);
}

bool grill_load(const char *art, const char *card) {
    folder = card;
    if (!verbs_load(art)) return false;
    if (card) verbs_read(card);
    return true;
}

void grill_open(const Library *l, unsigned s) {
    library = l;
    seed = s;
    unsettled = 0;
    open_menu();
}

int grill_settle(void) {
    int earned = unsettled;
    unsettled = 0;
    if (folder && !verbs_write(folder)) save_failed = true;
    return earned;
}

bool grill_can_leave(void) { return state > INTRO && state != FLASH && state != FINISHED; }
bool grill_is_writing(void) { return state == WRITING_ONE; }

// MARK: Top screen

static void three(Mood mood) {
    static const int who[3] = { 4, 2, 3 };
    for (int i = 0; i < 3; i++) draw_picture(&top_screen, &animal[who[i]][mood], -4 + i * 84, 56);
}

static void customer(Mood mood, const Line *lines, int count) {
    draw_picture(&top_screen, &animal[number_of(verb()->ko) % ANIMALS][mood], 4, 52);
    draw_box(&top_screen, 106, 45, 142, 104, WHITE, EDGE);
    draw_tail(&top_screen, 106, 117, WHITE, EDGE);
    draw_lines(&top_screen, 111, 48, 132, 98, lines, count);
}

static void bar(Screen *s, int x, int y, int w, int part_, int all, Color c) {
    draw_fill(s, x - 1, y - 1, w + 2, 8, INK);
    draw_fill(s, x, y, w, 6, WHITE);
    draw_fill(s, x, y, all ? w * part_ / all : 0, 6, c);
}

static void draw_patience(void) {
    bool short_ = patience * 4 < patience_full;
    bar(&top_screen, 22, 158, 60, patience, patience_full, short_ ? RED : RGB(0x5FA55A));
}

static void draw_rush_top(void) {
    char cue[96], t[48];
    verb_cue(verb(), order()->ending, cue, sizeof cue);
    bool over = state == RUSHED_ONE;
    for (int i = 0; i < 3 && order_at + i < order_count; i++) {
        int who = number_of(orders[order_at + i].verb->ko) % ANIMALS;
        draw_picture(&top_screen, &animal[who][i || !over ? NORMAL : right ? HAPPY : PUZZLED], -4 + i * 84, 56);
        if (i) bar(&top_screen, 22 + i * 84, 158, 60, 1, 1, RGB(0x5FA55A));
    }
    draw_patience();
    draw_box(&top_screen, 20, 4, 216, 48, WHITE, EDGE);
    const Line lines[2] = { { over ? form()->ko : cue, over ? TITLE : LARGE, over ? INK : RED }, { cue, SMALL, RED } };
    draw_lines(&top_screen, 26, 6, 204, 43, lines, over ? 2 : 1);
    if (!over) snprintf(t, sizeof t, streak ? "Order %d of %d, streak %d" : "Order %d of %d", order_at + 1, order_count, streak);
    else if (!right) snprintf(t, sizeof t, patience > 0 ? "Not this one" : "Out of time");
    else snprintf(t, sizeof t, streak && streak % 5 == 0 ? "Streak %d: 10 extra coins!" : "Streak %d", streak);
    sign(t);
}

void grill_draw_top(void) {
    static const char *short_names[FAMILIES] = { "ㄷ", "ㅂ", "ㅅ", "르", "ㅡ", "ㅎ" };
    static const char *titles[PARTS] = { "Sort the skewers", "Grill the verb", "Rush hour" };
    char a[96], b[96];
    draw_picture(&top_screen, &street, 0, 0);
    draw_picture(&top_screen, &counter, 0, 159);
    Line lines[3];
    int n = 0;
    switch (state) {
    case MENU:
        draw_title(&top_screen, 128, 33, "Verb grill", RED);
        three(HAPPY);
        snprintf(a, sizeof a, "Today: %s and %s verbs", short_names[pair[0]], short_names[pair[1]]);
        sign(a);
        return;
    case INTRO:
        draw_title(&top_screen, 128, 33, titles[part], RED);
        three(part == RUSH ? PUZZLED : NORMAL);
        sign(part == SORT ? "Which ones change?" : part == GRILL ? "Build it step by step" : "Be quick, they’re hungry!");
        return;
    case FINISHED:
        draw_title(&top_screen, 128, 33, "All grilled!", RED);
        three(HAPPY);
        if (save_failed) sign("This couldn’t be saved");
        else { snprintf(a, sizeof a, "%d right, %d coins earned", all_right, coins); sign(a); }
        return;
    case RUSHING: case RUSHED_ONE: draw_rush_top(); return;
    case SORTING:
        verb_meaning(verb(), a, sizeof a);
        lines[n++] = (Line){ verb()->ko, HUGE_TEXT, INK };
        lines[n++] = (Line){ a, LARGE, RED };
        customer(NORMAL, lines, n);
        break;
    case SORTED_ONE:
        lines[n++] = (Line){ form()->ko, HUGE_TEXT, INK };
        lines[n++] = (Line){ form()->rule, SMALL, SOFT };
        customer(right ? HAPPY : PUZZLED, lines, n);
        break;
    case SERVED_ONE:
        verb_cue(verb(), order()->ending, b, sizeof b);
        lines[n++] = (Line){ form()->ko, HUGE_TEXT, INK };
        lines[n++] = (Line){ b, BUTTON, RED };
        lines[n++] = (Line){ form()->rule, SMALL, SOFT };
        customer(right ? HAPPY : PUZZLED, lines, n);
        break;
    default:
        verb_cue(verb(), order()->ending, b, sizeof b);
        lines[n++] = (Line){ b, LARGE, RED };
        lines[n++] = (Line){ verb()->ko, HUGE_TEXT, INK };
        customer(state != STEP_DONE ? NORMAL : choice == right_choice ? HAPPY : PUZZLED, lines, n);
    }
    if (state == SORTED_ONE || state == SERVED_ONE) sign(right ? "맛있어요! Delicious!" : order()->again ? "Now you know this one" : "This one comes back later");
    else if (state == WRITING_ONE) sign("Close the lid to stamp it");
    else { snprintf(a, sizeof a, "%s %d of %d", part == SORT ? "Skewer" : "Order", order_at + 1, order_count); sign(a); }
}

// MARK: Bottom screen

static void label(Area a, const char *t, Font f, bool main) {
    draw_button(&bottom_screen, a.x, a.y, a.w, a.h, main);
    const Line line = { t, f, INK };
    draw_lines(&bottom_screen, a.x + 4, a.y + 1, a.w - 8, a.h - 4, &line, 1);
}

static void draw_chip(void) {
    draw_button(&bottom_screen, chip_x, chip_y, chip.w, chip.h, true);
    draw_center(&bottom_screen, LARGE, chip_x + chip.w / 2, chip_y + 4, verb()->ko, INK);
}

static void draw_trays(void) {
    static const char *names[FAMILIES] = { "ㄷ → ㄹ", "ㅂ → 오/우", "ㅅ drops", "르 → ㄹㄹ", "ㅡ drops", "ㅎ → ㅐ" };
    int here = state == SORTED_ONE ? tray_of(verb()) : -1;
    for (int i = 0; i < 3; i++) {
        char t[32];
        Area a = trays[i];
        draw_button(&bottom_screen, a.x, a.y, a.w, a.h, i == here);
        draw_center(&bottom_screen, BUTTON, a.x + 38, 70, i < 2 ? names[pair[i]] : "No change", INK);
        draw_picture(&bottom_screen, &plate[0][0], a.x + 14, 96);
        if (i == here) {
            draw_box(&bottom_screen, a.x + 4, 102, 68, 28, WHITE, RGB(0xE0A92F));
            const Line line = { verb()->ko, BUTTON, INK };
            draw_lines(&bottom_screen, a.x + 6, 103, 64, 25, &line, 1);
        }
        snprintf(t, sizeof t, "like %s", family_example(i < 2 ? pair[i] : REGULAR)->ko);
        draw_center(&bottom_screen, SMALL, a.x + 38, 154, t, SOFT);
    }
}

// Which of the six endings was chosen; the last has two names.
static int ending_of(const char *name) {
    for (int i = 0; i < ENDINGS; i++) if (!strcmp(name, ending_name(i, false)) || !strcmp(name, ending_name(i, true))) return i;
    return 0;
}

// Under the grill between two steps: the right answer, why, and what was chosen instead.
static void draw_step_done(void) {
    char why[128], instead[128];
    const char *mine = choices[choice];
    Line lines[3];
    int n = 0;
    lines[n++] = (Line){ choices[right_choice], LARGE, INK };
    if (stage == CHANGE_STEM) {
        stem_reason(verb(), order()->ending, why, sizeof why);
        snprintf(instead, sizeof instead, "You chose “%s”", mine);
    } else {
        int e = ending_of(mine);
        // Between 는데 and (으)ㄴ데 it's not the meaning that decides
        if (e == order()->ending && choice != right_choice) snprintf(why, sizeof why, verb()->adjective ? "A description takes this, an action takes 는데" : "An action takes this, a description takes (으)ㄴ데");
        else snprintf(why, sizeof why, "It %s", ending_meaning(order()->ending));
        if (e == order()->ending) snprintf(instead, sizeof instead, "You chose %s", mine);
        else snprintf(instead, sizeof instead, "You chose %s, which %s", mine, ending_meaning(e));
    }
    lines[n++] = (Line){ why, SMALL, SOFT };
    if (choice != right_choice) lines[n++] = (Line){ instead, SMALL, RED };
    draw_box(&bottom_screen, 8, 62, 240, 80, WHITE, EDGE);
    draw_lines(&bottom_screen, 14, 64, 228, 75, lines, n);
    button(lower, "Next", true);
}

static void draw_grill(void) {
    Screen *s = &bottom_screen;
    const Color bars = RGB(0x7B6866), gold = RGB(0xE0A92F);
    draw_box(s, 8, 6, 240, 52, RGB(0x5B4A48), RGB(0x3E302F));
    for (int x = 22; x < 240; x += 12) draw_fill(s, x, 12, 3, 40, bars);
    // What's being asked for has a red edge until it's there
    bool done = state == STEP_DONE, no_ending = stage == CHOOSE_ENDING && !done;
    draw_box(s, 18, 14, 90, 36, WHITE, stage == CHANGE_STEM && !done ? RED : gold);
    draw_box(s, 130, 14, 108, 36, WHITE, no_ending ? RED : gold);
    draw_center(s, LARGE, 119, 20, "+", WHITE);
    char stem[32];
    snprintf(stem, sizeof stem, "%.*s", (int)strlen(verb()->ko) - 3, verb()->ko); // without 다
    const Line left = { stage == JOIN || (stage == CHANGE_STEM && done) ? form()->stem : stem, LARGE, INK }, end = { no_ending ? "?" : ending_name(order()->ending, verb()->adjective), LARGE, no_ending ? RED : INK };
    draw_lines(s, 20, 16, 86, 32, &left, 1);
    draw_lines(s, 132, 16, 104, 32, &end, 1);
    if (done) { draw_step_done(); return; }
    draw_center(s, SMALL, 128, 62, stage == CHOOSE_ENDING ? "Which ending does it need?" : stage == CHANGE_STEM ? "What happens to the stem?" : "How do they join?", INK);
    for (int i = 0; i < 4; i++) label(steps[i], choices[i], stage == JOIN ? LARGE : BUTTON, false);
    button(skip, "Skip", false);
}

static void draw_paper(void) {
    draw_box(&bottom_screen, 8, 8, 240, 136, WHITE, EDGE);
    draw_text(&bottom_screen, SMALL, 18, 16, "Write the whole form", SOFT);
    for (int x = 18; x < 238; x += 6) draw_fill(&bottom_screen, x, 37, 4, 1, RGB(0xC9C2C6));
    button(pair_row[0], "Clear", false);
    button(pair_row[1], "Stamp", true);
}

// What was written stays, with the answer stamped above it.
static void draw_stamped(void) {
    const char *ko = form()->ko;
    int w = text_width(LARGE, ko);
    draw_fill(&bottom_screen, 16, 14, 224, 22, WHITE);
    draw_box(&bottom_screen, 236 - w, 11, w + 8, 25, RED, RED);
    draw_text(&bottom_screen, LARGE, 240 - w, 11 + (25 - font_line(LARGE)) / 2 + 1, ko, WHITE);
    button(pair_row[0], "Missed it", false);
    button(pair_row[1], "Got it", true);
}

static void draw_finished(void) {
    static const char *names[SKILLS] = { "ㄷ → ㄹ", "ㅂ → 오/우", "ㅅ drops", "르 → ㄹㄹ", "ㅡ drops", "ㅎ → ㅐ", "ㄹ drops", "아 or 어", "Regular", "Endings" };
    const Skill rows[4] = { pair[0], pair[1], VOWEL, ENDING };
    Screen *s = &bottom_screen;
    draw_box(s, 8, 8, 240, 120, WHITE, EDGE);
    for (int i = 0, y = 15; i < 4; i++) {
        int all = tally[rows[i]].all, ok = tally[rows[i]].right;
        if (!all) continue;
        draw_text(s, BUTTON, 20, y, names[rows[i]], INK);
        bar(s, 112, y + 6, 120, ok, all, ok * 10 < all * 7 ? RGB(0xE0A92F) : RGB(0x5FA55A));
        y += 22;
    }
    char t[128] = "Nothing missed!";
    if (missed_count) snprintf(t, sizeof t, "More often now: %s%s%s%s%s", missed[0]->ko, missed_count > 1 ? ", " : "", missed_count > 1 ? missed[1]->ko : "", missed_count > 2 ? ", " : "", missed_count > 2 ? missed[2]->ko : "");
    const Line line = { t, SMALL, missed_count ? RED : SOFT };
    draw_lines(s, 14, 103, 228, 22, &line, 1);
    button(closing, "Close up", true);
}

void grill_draw_bottom(void) {
    Screen *s = &bottom_screen;
    if (state == CHECKING) { *s = aside; draw_stamped(); return; }
    if (state == FLASH) {
        draw_fill(s, 0, 0, WIDTH, HEIGHT, RED);
        draw_center(s, TITLE, 128, 80, "Stamp!", WHITE);
        return;
    }
    draw_picture(s, &worktop, 0, 0);
    switch (state) {
    case MENU:
        button_with(start_all, &pan_open, "Fire up the grill", true);
        button(parts[0], "Sort", false);
        button(parts[1], "Grill", false);
        button(parts[2], "Rush", false);
        button(back, "Back", false);
        break;
    case INTRO:
        button_with(upper, &big[part + 1][2], part == RUSH ? "Open the counter" : "Start", true);
        button(lower, "Skip", false);
        break;
    case SORTING:
        draw_trays();
        draw_center(s, SMALL, 128, 8, "What happens before 아/어요?", INK);
        aside = *s;
        draw_chip();
        break;
    case SORTED_ONE: draw_trays(); button(next_one, "Next", true); break;
    case GRILLING: case STEP_DONE: draw_grill(); break;
    case WRITING_ONE: draw_paper(); break;
    case RUSHING: {
        draw_box(s, 8, 6, 240, 62, WHITE, EDGE);
        const Line line = { verb()->ko, HUGE_TEXT, INK };
        draw_lines(s, 15, 8, 226, 56, &line, 1);
        for (int i = 0; i < 4; i++) label(quick[i], choices[i], TITLE, false);
        break;
    }
    case SERVED_ONE: case RUSHED_ONE: {
        // Only a right one in the rush goes on by itself
        bool stays = !right || state == SERVED_ONE;
        draw_picture(s, &big[number_of(verb()->ko) / ANIMALS % DISHES][right ? 2 : 0], 64, stays ? -3 : 26);
        draw_center(s, LARGE, 128, stays ? 91 : 132, right ? "Order up!" : order()->again ? "Next time, then" : "One more try later", INK);
        if (!stays) break;
        char t[192] = "", why[128];
        bool mistake = state == SERVED_ONE && choice >= 0 && choice != right_choice;
        if (state == RUSHED_ONE) snprintf(t, sizeof t, "%s", form()->rule);
        else if (choice >= 0 && stage == CHANGE_STEM && !form()->change) {
            // Only why it stays: the rule of a change is on the top screen already
            stem_reason(verb(), order()->ending, why, sizeof why);
            if (mistake) snprintf(t, sizeof t, "Not “%s”: %s", choices[choice], why); else snprintf(t, sizeof t, "%s", why);
        } else if (mistake) snprintf(t, sizeof t, stage == CHANGE_STEM ? "You chose “%s”" : "You chose %s", choices[choice]);
        const Line line = { t, SMALL, mistake ? RED : SOFT };
        if (*t) draw_lines(s, 14, 110, 228, 35, &line, 1);
        button(lower, state == RUSHED_ONE ? "Next customer" : "Next", true);
        break;
    }
    case FINISHED: draw_finished(); break;
    default: break;
    }
}

// MARK: Steps

static int chosen(const Input *in, const Area at[4]) {
    const bool keys[4] = { in->y, in->x, in->b, in->a };
    for (int i = 0; i < 4; i++) if (keys[i] || hit(in, at[i])) return i;
    return -1;
}

static void serve(bool ok) {
    finish_order(ok);
    state = SERVED_ONE;
}

static void put_on_tray(int i) {
    bool ok = i == tray_of(verb());
    Skill s = verb()->family < FAMILIES ? verb()->family : verb()->group == pair[0] || verb()->group == pair[1] ? verb()->group : i < 2 ? pair[i] : REGULAR;
    play(ok ? RIGHT : WRONG_ONE);
    answer(s, -1, ok);
    finish_order(ok);
    state = SORTED_ONE;
}

// Returns true if everything has to be drawn.
static bool step_sorting(const Input *in, GrillStep *r) {
    if (in->y || in->x || in->a) { put_on_tray(in->y ? 0 : in->x ? 1 : 2); return true; }
    if (in->touched) {
        // A tap on a tray does as well
        for (int i = 0; i < 3; i++) if (hit(in, trays[i])) { put_on_tray(i); return true; }
        dragging = in->tx >= chip_x && in->tx < chip_x + chip.w && in->ty >= chip_y && in->ty < chip_y + chip.h;
        grab_x = in->tx - chip_x;
        grab_y = in->ty - chip_y;
    }
    if (in->touched && dragging) play(PICK_UP);
    if (!dragging) return false;
    int x = in->tx - grab_x, y = in->ty - grab_y;
    if (!in->touching) {
        // Let go: the tray under the middle of it, or back to where it was
        dragging = false;
        int mx = chip_x + chip.w / 2, my = chip_y + chip.h / 2;
        for (int i = 0; i < 3; i++) if (my >= trays[i].y && mx >= trays[i].x - 3 && mx < trays[i].x + trays[i].w + 3) { put_on_tray(i); return true; }
        x = chip.x;
        y = chip.y;
    }
    x = x < 0 ? 0 : x > WIDTH - chip.w ? WIDTH - chip.w : x;
    y = y < 0 ? 0 : y > HEIGHT - chip.h ? HEIGHT - chip.h : y;
    if (x == chip_x && y == chip_y) return false;
    // Only where it was is drawn again, to keep up with the pen
    for (int j = chip_y; j < chip_y + chip.h; j++) memcpy(&bottom_screen.px[j * WIDTH + chip_x], &aside.px[j * WIDTH + chip_x], chip.w * sizeof(Color));
    chip_x = x;
    chip_y = y;
    draw_chip();
    r->bottom = true;
    return false;
}

static bool step_grilling(const Input *in, GrillStep *r) {
    if (hit(in, skip)) { r->settle = true; next_part(); return true; }
    int c = chosen(in, steps);
    if (c < 0) return false;
    bool ok = c == right_choice;
    int ending = order()->ending;
    choice = c;
    if (!ok) slipped = true;
    // After the stem, 아 or 어 is still to be found
    bool last = stage == JOIN || (stage == CHANGE_STEM && ending > 1);
    play(!ok ? WRONG_ONE : !last ? SIZZLE : slipped ? SO_SO : RIGHT);
    answer(stage == CHOOSE_ENDING ? ENDING : stage == CHANGE_STEM ? verb()->group : ending < 2 ? VOWEL : ENDING, stage == CHOOSE_ENDING ? ending : -1, ok);
    if (last) serve(!slipped); else state = STEP_DONE;
    return true;
}

static void rush_over(bool ok) {
    Skill s = verb()->family < FAMILIES || verb()->family == L_VERB ? verb()->family : order()->ending < 2 ? VOWEL : ENDING;
    answer(s, order()->ending, ok);
    finish_order(ok);
    streak = ok ? streak + 1 : 0;
    if (ok && streak % 5 == 0) { coins += 10; unsettled += 10; }
    play(!ok ? WRONG_ONE : streak % 5 ? RIGHT : STREAK);
    state = RUSHED_ONE;
    timer = 45;
}

GrillStep grill_step(const Input *in) {
    GrillStep r = { 0 };
    State before = state;
    switch (state) {
    case MENU:
        if (in->start || in->b || hit(in, back)) { r.closed = true; break; }
        if (in->a || hit(in, start_all)) { start_round(true, SORT); r.draw = true; break; }
        for (int i = 0; i < 3; i++) if (hit(in, parts[i])) { start_round(false, i); r.draw = true; break; }
        break;
    case INTRO:
        if (in->start || hit(in, lower)) {
            r.draw = true;
            // Skipping all there was leads back to the menu
            if (next_part()) { if (all_right || missed_count) r.settle = true; else open_menu(); }
        } else if (in->a || hit(in, upper)) { play(BELL); open_order(); r.draw = true; }
        break;
    case SORTING: r.draw = step_sorting(in, &r); break;
    case SORTED_ONE:
        if (in->a || hit(in, next_one)) { next_order(); r.draw = true; r.settle = state == INTRO || state == FINISHED; }
        break;
    case GRILLING: r.draw = step_grilling(in, &r); break;
    case STEP_DONE:
        if (!in->a && !hit(in, lower)) break;
        state = GRILLING;
        open_stage(stage == CHOOSE_ENDING && form()->change >= 0 ? CHANGE_STEM : JOIN);
        r.draw = true;
        break;
    case SERVED_ONE:
        if (in->a || hit(in, lower)) { next_order(); r.draw = true; r.settle = state == INTRO || state == FINISHED; }
        break;
    case WRITING_ONE:
        if (in->lid) { play(STAMP); aside = bottom_screen; state = CHECKING; r.draw = true; }
        else if (in->a || hit(in, pair_row[1])) { play(STAMP); aside = bottom_screen; state = FLASH; timer = 30; r.draw = true; }
        else if (in->y || hit(in, pair_row[0])) r.draw = true;
        else r.bottom = ink(in);
        break;
    case FLASH: if (--timer <= 0) { state = CHECKING; r.draw = true; } break;
    case CHECKING: {
        bool no = in->y || hit(in, pair_row[0]), yes = in->a || hit(in, pair_row[1]);
        if (!no && !yes) break;
        play(yes ? RIGHT : WRONG_ONE);
        Skill s = verb()->family < FAMILIES || verb()->family == L_VERB ? verb()->family : order()->ending < 2 ? VOWEL : ENDING;
        answer(s, order()->ending, yes);
        choice = -1;
        serve(yes);
        r.draw = true;
        break;
    }
    case RUSHING: {
        int c = chosen(in, quick);
        patience--;
        if (c >= 0 || patience <= 0) { rush_over(c == right_choice); r.draw = true; }
        else {
            if (patience * 4 < patience_full && patience % 30 == 0) play(TICK);
            if (patience % 6 == 0) { draw_patience(); r.top = true; }
        }
        break;
    }
    case RUSHED_ONE:
        if (right ? --timer <= 0 : in->a || hit(in, lower)) { next_order(); r.draw = true; r.settle = state == FINISHED; }
        break;
    case FINISHED: if (in->a || in->start || hit(in, closing)) { open_menu(); r.draw = true; } break;
    }
    if (state == FINISHED && before != FINISHED) play(FINISH);
    if (r.draw) ink_lift();
    return r;
}

int grill_right(void) { return state == SORTING ? tray_of(verb()) : right_choice; }

const char *grill_view(void) {
    static const char *names[] = { "verbs", "verbs-intro", "sorting", "sorted", "grilling", "grilled-step", "grilled", "verb-writing", "verb-stamping", "verb-checking", "rushing", "rushed", "verbs-end" };
    return names[state];
}
