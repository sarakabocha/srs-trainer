#include "stall.h"
#include "cook.h"
#include "story.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

Screen top_screen, bottom_screen;

Picture street, counter, worktop, pan_open, plate[DISHES][3], big[DISHES][3], animal[ANIMALS][3];
static Picture pan;

typedef enum { OPEN, MEETING, ASKING, RATING, SERVED, WRITING, STAMPING, COMPARING, GOSSIP, KITCHEN, COOKING, COOKED, CLOSED, LEAVING, VERBS } View; // VERBS is all of grill.c
static View view, paused; // `paused` is what LEAVING goes back to
static Library library;
static Session session;
static Plan day, practice; // `day` is what the stall opens for
static Setup setup;
static StoreResult loaded;
// What this practice is made of. On a day with customers it's always EVERYTHING.
typedef enum { EVERYTHING, REMEMBER, WRITE_ONLY, GOSSIP_ONLY, HANJA_ONLY, VERBS_ONLY } Kind;
static Kind kind;
static bool has_gossip, has_recipes; // for the opening screen
bool save_failed;
static bool samples, hinted, extra, practicing;
static int timer, frame, served;     // served: 0 to 2, how full the plate is
static char served_text[32];
static int served_count[3], customers; // for the end of the day
static int ink_x, ink_y;
static bool inked;
static int earned; // coins

// After the last customer: a part of the week's story, then two new words
static Story story;
static Scene *scene;
static int line_at, solved;             // the line, or -1 for the title, and how many of its blanks are filled in
static const char *choices[4];
static int choice_count, right_choice;
static bool tried[4], missed;
static Recipe recipes[2];
static int recipe_count, recipe_at;
static bool cooked_right;

static bool played, drawn; // in this step

void play(Sound sound) {
    played = true;
    if (setup.play) setup.play(sound);
}

// MARK: Customers

unsigned number_of(const char *ko) {
    unsigned h = 2166136261u;
    for (const char *c = ko; *c; c++) h = (h ^ (unsigned char)*c) * 16777619u;
    return h ^ h >> 15;
}

static int animal_of(const Word *w) { return number_of(w->ko) % ANIMALS; }
// A word always orders the same dish, whichever animal brings it
static int dish_of(const Word *w) { return number_of(w->ko) / ANIMALS % DISHES; }

static const Word *current(void) {
    const Card *c = session_card(&session);
    return c ? &library.words[c->word] : NULL;
}

// The hook without the answer in it.
static const char *blanked(const Word *w) {
    static char out[256];
    size_t n = 0, long_ = strlen(w->ko);
    for (const char *t = w->hook; *t && n < sizeof out - 8;) {
        if (!strncmp(t, w->ko, long_)) { strcpy(out + n, "___"); n += 3; t += long_; }
        else out[n++] = *t++;
    }
    out[n] = 0;
    return out;
}

// MARK: Top screen

void sign(const char *t) { draw_center(&top_screen, SMALL, 128, 171, t, INK); }

static bool has_day(void) { return day.review_count + day.fresh_count; }

static void three(Mood mood) {
    const Plan plan = view == CLOSED || has_day() ? day : practice;
    int list[32], n = 0, shown[3], count = 0;
    for (int i = 0; i < plan.review_count; i++) list[n++] = plan.reviews[i];
    for (int i = 0; i < plan.fresh_count; i++) list[n++] = plan.fresh[i];
    // Different ones first, so there aren't three bears if it can be helped
    for (int pass = 0; pass < 2; pass++) for (int i = 0; i < n && count < 3; i++) {
        int a = animal_of(&library.words[list[i]]);
        bool twice = false;
        for (int k = 0; k < count; k++) twice |= shown[k] == a;
        if (twice == (pass == 1) && count < n) shown[count++] = a;
    }
    static const int from[4] = { 0, 80, 38, -4 };
    for (int i = 0; i < count; i++) draw_picture(&top_screen, &animal[shown[i]][mood], from[count] + i * 84, 56);
}

static const StoryLine *story_line(void) { return &scene->lines[line_at]; }
static bool is_asking(void) { return line_at >= 0 && solved < story_line()->blanks; }

// Everyone in the story keeps the same animal in every part.
static int animal_named(const char *name) {
    const char *names[24];
    int n = 0;
    for (int i = 0; i < story.count; i++) for (int k = 0; k < story.scenes[i].count; k++) {
        const char *who = story.scenes[i].lines[k].speaker;
        int at = 0;
        if (!*who) continue;
        while (at < n && strcmp(names[at], who)) at++;
        if (!strcmp(who, name)) return at % ANIMALS;
        if (at == n && n < 24) names[n++] = who;
    }
    return 0;
}

static void draw_gossip(void) {
    Screen *s = &top_screen;
    if (line_at < 0) {
        const char *who[2] = { "", "" };
        for (int i = 0; i < scene->count && !*who[1]; i++) {
            const char *name = scene->lines[i].speaker;
            if (*name && strcmp(name, who[0])) who[*who[0] != 0] = name;
        }
        draw_title(s, 128, 33, "Overheard gossip", RED);
        for (int i = 0; i < 2; i++) if (*who[i]) draw_picture(s, &animal[animal_named(who[i])][HAPPY], *who[1] ? 28 + i * 104 : 80, 56);
        sign(text_width(SMALL, scene->title) > 190 ? "This week’s story" : scene->title);
        return;
    }
    // Whoever is speaking, and the last other one who did, or the next
    const char *who[2] = { story_line()->speaker, "" };
    for (int step = 1; step < scene->count * 2; step++) {
        int i = step < scene->count ? line_at - step : line_at + step - scene->count + 1;
        if (i < 0 || i >= scene->count) continue;
        const char *name = scene->lines[i].speaker;
        if (!*name || !strcmp(name, who[0])) continue;
        if (!*who[0] && !*who[1]) who[1] = name;
        else if (!*who[0] && strcmp(name, who[1])) { who[0] = name; break; }
        else if (*who[0]) { who[1] = name; break; }
    }
    bool narrated = !*story_line()->speaker;
    int a = *who[0] ? animal_named(who[0]) : -1, b = *who[1] ? animal_named(who[1]) : -1;
    // They keep their places while they talk
    bool swap = b >= 0 && a > b;
    int left = swap ? b : a, right = swap ? a : b;
    const char *names[2] = { swap ? who[1] : who[0], swap ? who[0] : who[1] };
    Mood mood = tried[0] || tried[1] || tried[2] || tried[3] ? PUZZLED : is_asking() ? NORMAL : HAPPY;
    int bob = frame / 30 % 2;
    if (left >= 0) draw_picture(s, &animal[left][!narrated && !swap ? mood : NORMAL], 16, 87 - (narrated || swap ? 0 : bob));
    if (right >= 0) draw_picture(s, &animal[right][!narrated && swap ? mood : NORMAL], 144, 87 - (!narrated && swap ? bob : 0));
    draw_picture(s, &counter, 0, 159);
    for (int i = 0; i < 2; i++) if (*names[i]) {
        // On the counter in front of them
        bool speaks = !narrated && i == swap;
        draw_center(s, SMALL, i ? 184 : 72, 171, names[i], speaks ? RED : SOFT);
    }
    draw_box(s, 6, 4, 244, 84, WHITE, EDGE);
    if (!narrated) for (int j = 0; j < 8; j++) {
        int x = swap ? 192 : 64;
        draw_fill(s, x - 8 + j, 86 + j, 17 - j * 2, 1, EDGE);
        draw_fill(s, x - 6 + j, 86 + j, 13 - j * 2 > 0 ? 13 - j * 2 : 0, 1, WHITE);
    }
    char text[512];
    story_text(story_line(), solved, text, sizeof text);
    const Line line = { text, LARGE, INK };
    draw_lines(s, 13, 7, 230, 78, &line, 1);
}

static void draw_kitchen(void) {
    char t[48];
    draw_title(&top_screen, 128, 33, "Cook up a word", RED);
    draw_picture(&top_screen, &pan_open, 72, 78);
    snprintf(t, sizeof t, recipe_count == 1 ? "1 new word from Hanja" : "%d new words from Hanja", recipe_count);
    sign(save_failed ? "This couldn’t be saved" : t);
}

static void draw_cooking(void) {
    Screen *s = &top_screen;
    const Recipe *r = &recipes[recipe_at];
    char t[96];
    bool done = view == COOKED;
    draw_picture(s, &pan_open, 72, 80);
    draw_box(s, done ? 28 : 68, 6, done ? 200 : 120, done ? 62 : 52, WHITE, EDGE);
    Line lines[2] = { { r->ko, done ? TITLE : HUGE_TEXT, INK }, { r->meaning, SMALL, RED } };
    draw_lines(s, done ? 34 : 72, 8, done ? 188 : 112, done ? 57 : 48, lines, done ? 2 : 1);
    // Two ingredients stand beside the pan, more of them in front of it
    int w = r->count > 3 ? 58 : 66, gap = r->count > 2 ? 4 : 256 - 8 - w * 2, x = (256 - r->count * w - (r->count - 1) * gap) / 2;
    for (int i = 0; i < r->count; i++, x += w + gap) {
        const Block *b = &r->blocks[i];
        draw_box(s, x, 84, w, 72, WHITE, i == r->known ? RGB(0xE0A92F) : EDGE);
        snprintf(t, sizeof t, "%s %s", b->sound, b->character);
        draw_center(s, LARGE, x + w / 2, 88, t, INK);
        const Line meaning = { b->meaning, SMALL, RED };
        draw_lines(s, x + 3, 109, w - 6, 45, &meaning, 1);
    }
    snprintf(t, sizeof t, "You know %s from %s", r->blocks[r->known].sound, r->source);
    sign(save_failed ? "This couldn’t be saved" : t);
}

static void bubble(const Line *lines, int count) {
    draw_box(&top_screen, 106, 61, 142, 88, WHITE, EDGE);
    draw_tail(&top_screen, 106, 117, WHITE, EDGE);
    draw_lines(&top_screen, 111, 64, 132, 82, lines, count);
}

static void draw_top(void) {
    Screen *s = &top_screen;
    char t[64];
    if (view == VERBS) { grill_draw_top(); return; }
    draw_picture(s, &street, 0, 0);
    draw_picture(s, &counter, 0, 159);
    if (view == OPEN) {
        draw_title(s, 128, 33, "Tteokbokki stall", RED);
        three(NORMAL);
        int n = day.review_count + day.fresh_count;
        if (loaded == STORE_BROKEN) sign("Your progress can’t be read");
        else if (loaded == STORE_EMPTY) sign("There are no words yet");
        else if (samples) sign("Trying it out with sample words");
        else if (library.last != NO_DAY && setup.today < library.last) sign("Is the date on this DS right?");
        else if (!n) sign(practice.review_count ? "Nobody’s due today" : "No customers right now");
        else { snprintf(t, sizeof t, n == 1 ? "1 customer is waiting" : "%d customers are waiting", n); sign(t); }
        return;
    }
    if (view == CLOSED) {
        draw_title(s, 128, 33, "Sold out for today!", RED);
        three(HAPPY);
        if (save_failed) sign("This couldn’t be saved");
        else { snprintf(t, sizeof t, "%d served, %d coins earned", customers, earned); sign(t); }
        return;
    }
    if (view == GOSSIP) { draw_gossip(); return; }
    if (view == KITCHEN) { draw_kitchen(); return; }
    if (view == COOKING || view == COOKED) { draw_cooking(); return; }
    const Word *w = current();
    if (!w) return;
    Mood mood = view == SERVED ? (served == 2 ? HAPPY : served == 1 ? NORMAL : PUZZLED) : view == MEETING ? HAPPY : NORMAL;
    draw_picture(s, &animal[animal_of(w)][mood], 4, 52 - frame / 30 % 2);
    int at, of;
    session_place(&session, &at, &of);
    if (save_failed) strcpy(t, "This couldn’t be saved");
    else if (view == WRITING && at == 1) strcpy(t, "Close the lid to stamp it");
    else snprintf(t, sizeof t, "%s %d of %d", view == MEETING ? "New customer" : session_card(&session)->round == SEE ? "Customer" : "Order", at, of);
    sign(t);

    Line lines[3];
    int n = 0;
    if (view == SERVED) {
        lines[n++] = (Line){ served == 2 ? "맛있어요!" : served == 1 ? "음, 괜찮아요" : "이거 아닌데…", LARGE, INK };
        lines[n++] = (Line){ served == 2 ? "Delicious!" : served == 1 ? "Mm, not bad" : "This isn’t it…", SMALL, SOFT };
    } else {
        bool ko = view != WRITING && view != STAMPING, en = view != ASKING;
        if (ko) lines[n++] = (Line){ w->ko, HUGE_TEXT, INK };
        if (en) lines[n++] = (Line){ w->en, LARGE, RED };
        if (*w->hook && (view == MEETING || view == RATING)) lines[n++] = (Line){ w->hook, SMALL, SOFT };
        else if (*w->hook && hinted && (view == ASKING || view == WRITING)) lines[n++] = (Line){ view == WRITING ? blanked(w) : w->hook, SMALL, SOFT };
    }
    bubble(lines, n);
}

// MARK: Bottom screen

static const Area whole = { 8, 8, 240, 176 }, upper = { 8, 8, 240, 132 }, lower = { 8, 146, 240, 38 };
static const Area thirds[3] = { { 8, 34, 76, 150 }, { 90, 34, 76, 150 }, { 172, 34, 76, 150 } };
static const Area row3[3] = { { 8, 150, 76, 34 }, { 90, 150, 76, 34 }, { 172, 150, 76, 34 } };
static const Area row2[2] = { { 8, 150, 117, 34 }, { 131, 150, 117, 34 } };
static const Area closing_row = { 8, 150, 240, 34 };
static const Area closing = { 8, 134, 240, 50 };
static const Area four[4] = { { 8, 76, 117, 36 }, { 131, 76, 117, 36 }, { 8, 115, 117, 36 }, { 131, 115, 117, 36 } };
static const Area skip = { 78, 154, 100, 30 };
static const Area paper = { 10, 40, 236, 102 };

// Practice of one kind, under the button for all of it. Returns how many there are.
static int kinds(Kind out[5], Area at[5], Area *all) {
    int n = 0;
    out[n++] = REMEMBER;
    out[n++] = WRITE_ONLY;
    if (has_gossip) out[n++] = GOSSIP_ONLY;
    if (has_recipes) out[n++] = HANJA_ONLY;
    out[n++] = VERBS_ONLY;
    // Three in a row, or two rows with the longer one first
    int first = n > 3 ? (n + 1) / 2 : n;
    *all = n > 3 ? (Area){ 8, 8, 240, 104 } : upper;
    for (int i = 0; i < n; i++) {
        bool second = i >= first;
        int in_row = second ? n - first : first, k = second ? i - first : i;
        at[i] = (Area){ 8 + k * (in_row == 3 ? 82 : 123), n > 3 ? second ? 151 : 115 : lower.y, in_row == 3 ? 76 : 117, n > 3 ? 33 : lower.h };
    }
    return n;
}

static bool can_hint(void) { const Word *w = current(); return w && *w->hook && !hinted; }

void button(Area a, const char *t, bool main) {
    draw_button(&bottom_screen, a.x, a.y, a.w, a.h, main);
    draw_center(&bottom_screen, BUTTON, a.x + a.w / 2, a.y + (a.h - 3 - font_line(BUTTON)) / 2 + 1, t, INK);
}

void button_with(Area a, const Picture *p, const char *t, bool main) {
    draw_button(&bottom_screen, a.x, a.y, a.w, a.h, main);
    int y = a.y + (a.h - p->h - 5 - font_line(BUTTON)) / 2, gap = 5;
    if (y < a.y + 4) { y -= 4; gap = 1; } // a tight fit: the pictures have some air around them
    draw_picture(&bottom_screen, p, a.x + (a.w - p->w) / 2, y);
    draw_center(&bottom_screen, BUTTON, a.x + a.w / 2, y + p->h + gap, t, INK);
}

static void card(int height, const Line *lines, int count) {
    draw_box(&bottom_screen, 8, 6, 240, height, WHITE, EDGE);
    draw_lines(&bottom_screen, 15, 8, 226, height - 4, lines, count);
}

static void draw_choices(void) {
    for (int i = 0; i < choice_count; i++) {
        Area a = four[i];
        if (tried[i]) continue; // it wasn't this one
        draw_button(&bottom_screen, a.x, a.y, a.w, a.h, false);
        const Line line = { choices[i], BUTTON, INK };
        draw_lines(&bottom_screen, a.x + 5, a.y + 2, a.w - 10, a.h - 5, &line, 1);
    }
    button(skip, "Skip", false);
}

static void ticket(bool stamped) {
    Screen *s = &bottom_screen;
    char t[32];
    int at, of;
    session_place(&session, &at, &of);
    snprintf(t, sizeof t, "Order %d of %d", at, of);
    draw_text(s, SMALL, 18, 16, t, SOFT);
    for (int x = 18; x < 238; x += 6) draw_fill(s, x, 37, 4, 1, RGB(0xC9C2C6));
    if (!stamped) return;
    const char *ko = current()->ko;
    int w = text_width(LARGE, ko);
    Font f = w > 140 ? SMALL : LARGE;
    w = text_width(f, ko);
    draw_box(s, 236 - w, 11, w + 8, 25, RED, RED);
    draw_text(s, f, 240 - w, 11 + (25 - font_line(f)) / 2 + 1, ko, WHITE);
}

static void draw_bottom(bool keep_ink) {
    drawn = true;
    Screen *s = &bottom_screen;
    static Color saved[236 * 102];
    if (view == VERBS) { grill_draw_bottom(); return; }
    if (keep_ink) for (int y = 0; y < paper.h; y++) memcpy(&saved[y * paper.w], &s->px[(paper.y + y) * WIDTH + paper.x], paper.w * 2);
    draw_picture(s, &worktop, 0, 0);
    switch (view) {
    case OPEN:
        if (loaded == STORE_BROKEN) {
            const Line l[] = { { "Nothing was changed.", BUTTON, INK }, { "Look at progress.tsv in the srs-trainer folder on your SD card.", SMALL, SOFT } };
            draw_lines(s, 20, 20, 216, 150, l, 2);
        } else if (loaded == STORE_EMPTY) {
            const Line l[] = { { "Put words.tsv in the srs-trainer folder on your SD card.", BUTTON, INK } };
            draw_lines(s, 20, 20, 216, 150, l, 1);
        } else if (has_day()) {
            button_with(practice.review_count ? upper : whole, &pan_open, extra ? "Meet new customers" : "Open the stall", true);
            if (practice.review_count) button(lower, "Practice", false);
        } else if (practice.review_count) {
            static const char *names[] = { [REMEMBER] = "Remember", [WRITE_ONLY] = "Write", [GOSSIP_ONLY] = "Gossip", [HANJA_ONLY] = "Hanja", [VERBS_ONLY] = "Verbs" };
            Kind which[5];
            Area at[5], all;
            int n = kinds(which, at, &all);
            button_with(all, &pan_open, "Practice everything", true);
            for (int i = 0; i < n; i++) button(at[i], names[which[i]], false);
        } else {
            const Line l[] = { { "All done for today", LARGE, INK }, { "Press START to leave", SMALL, SOFT } };
            draw_lines(s, 20, 20, 216, 150, l, 2);
        }
        break;
    case MEETING: button_with(whole, &big[dish_of(current())][2], "Nice to meet you", true); break;
    case ASKING:
        button_with(can_hint() ? upper : whole, &pan, "Lift the lid", true);
        if (can_hint()) button(lower, "Hint", false);
        break;
    case RATING:
        draw_center(s, SMALL, 128, 13, "How well did you remember it?", INK);
        button_with(thirds[0], &plate[dish_of(current())][0], "Forgot", false);
        button_with(thirds[1], &plate[dish_of(current())][1], "Vaguely", false);
        button_with(thirds[2], &plate[dish_of(current())][2], "Knew it", true);
        break;
    case SERVED:
        draw_picture(s, &big[dish_of(current())][served], 64, 26);
        draw_center(s, LARGE, 128, 132, served_text, INK);
        break;
    case WRITING: case STAMPING: case COMPARING:
        draw_box(s, 8, 8, 240, 136, WHITE, EDGE);
        ticket(view == COMPARING);
        if (keep_ink) for (int y = 0; y < paper.h; y++) {
            // The corners of the ticket are round, so its last lines keep their edges
            int in = y < paper.h - 10 ? 0 : 8;
            memcpy(&s->px[(paper.y + y) * WIDTH + paper.x + in], &saved[y * paper.w + in], (paper.w - in * 2) * 2);
        }
        if (view == COMPARING) { button(row2[0], "Missed it", false); button(row2[1], "Got it", true); }
        else if (can_hint()) { button(row3[0], "Clear", false); button(row3[1], "Hint", false); button(row3[2], "Stamp", true); }
        else { button(row2[0], "Clear", false); button(row2[1], "Stamp", true); }
        break;
    case GOSSIP: {
        if (line_at < 0) { button_with(upper, &pan_open, "Listen in", true); button(lower, "Skip", false); break; }
        const Line line = { story_line()->en, BUTTON, SOFT };
        if (is_asking()) { card(67, &line, 1); draw_choices(); }
        else { card(136, &line, 1); button(row2[0], "Skip", false); button(row2[1], line_at + 1 < scene->count ? "Go on" : "The end", true); }
        break;
    }
    case KITCHEN: button_with(upper, &big[0][2], "Start cooking", true); button(lower, "Skip", false); break;
    case COOKING: {
        const Line line = { "What are you cooking up?", LARGE, INK };
        card(67, &line, 1);
        draw_choices();
        break;
    }
    case COOKED: {
        const Recipe *r = &recipes[recipe_at];
        draw_box(s, 8, 6, 240, 136, WHITE, EDGE);
        draw_center(s, LARGE, 128, 13, cooked_right ? "맛있어요! That’s it!" : "Now you know this one", INK);
        const Line ko = { r->sentence, BUTTON, INK }, en = { r->translation, SMALL, SOFT };
        if (*r->sentence) { draw_lines(s, 15, 36, 226, 54, &ko, 1); draw_lines(s, 15, 90, 226, 48, &en, 1); }
        else draw_picture(s, &big[0][cooked_right ? 2 : 1], 64, 38);
        button(closing_row, "Go on", true);
        break;
    }
    case CLOSED: {
        static const char *names[3] = { "Forgot", "Vaguely", "Knew it" };
        // Writing is only right or not
        for (int i = 0; i < 3; i++) {
            if (kind == WRITE_ONLY && i == 1) continue;
            char t[16];
            Area a = { kind == WRITE_ONLY ? 49 + i / 2 * 82 : thirds[i].x, 8, 76, 120 };
            draw_box(s, a.x, a.y, a.w, a.h, WHITE, EDGE);
            draw_picture(s, &plate[0][i], a.x + 14, 14);
            snprintf(t, sizeof t, "%d", served_count[i]);
            draw_center(s, TITLE, a.x + 38, 65, t, INK);
            draw_center(s, SMALL, a.x + 38, 100, kind == WRITE_ONLY ? (i ? "Got it" : "Missed it") : names[i], SOFT);
        }
        button(closing, "Close up", true);
        break;
    }
    case LEAVING: {
        const Line l[] = { { "Leave this lesson?", LARGE, INK }, { "Your answers so far are saved.", SMALL, SOFT } };
        card(136, l, 2);
        button(row2[0], "Leave", false);
        button(row2[1], "Keep going", true);
        break;
    }
    case VERBS: break;
    }
    if (view == STAMPING) {
        draw_fill(s, 0, 0, WIDTH, HEIGHT, RED);
        draw_center(s, TITLE, 128, 80, "Stamp!", WHITE);
    }
}

// MARK: Writing

static bool on_paper(int x, int y) { return x >= paper.x + 1 && x < paper.x + paper.w - 1 && y >= paper.y + 1 && y < paper.y + paper.h - 2; }

static void ink_to(int x, int y) {
    int dx = x - ink_x, dy = y - ink_y, n = abs(dx) > abs(dy) ? abs(dx) : abs(dy);
    for (int i = 0; i <= n; i++) {
        int px = ink_x + (n ? dx * i / n : 0), py = ink_y + (n ? dy * i / n : 0);
        if (on_paper(px, py)) draw_fill(&bottom_screen, px - 1, py - 1, 3, 3, RGB(0x000000));
    }
    ink_x = x;
    ink_y = y;
}

bool ink(const Input *in) {
    if (!in->touching) { inked = false; return false; }
    if (in->touched) { inked = on_paper(in->tx, in->ty); ink_x = in->tx; ink_y = in->ty; }
    if (inked) ink_to(in->tx, in->ty);
    return inked;
}

void ink_lift(void) { inked = false; }

// MARK: The day

static bool log_failed;

static void save(void) {
    if (samples || !setup.card) return;
    save_failed = !store_save(&library, setup.card) || log_failed;
}

static void note_about(const char *what, const char *round, const char *result) {
    if (!samples && setup.card) log_failed = !store_log(setup.card, setup.time, what, round, result);
}

static void note(const char *round, const char *result) {
    const Word *w = current();
    note_about(w ? w->ko : "-", round, result);
}

static void earn(int coins) {
    library.coins += coins;
    earned += coins;
    save();
}

static void plan_day(void) {
    day = library_plan(&library, setup.today);
    extra = !day.review_count && !day.fresh_count;
    if (extra) day = library_extra(&library, setup.today);
    practice = library_practice_plan(&library, setup.seed + library.sessions);
    has_gossip = has_recipes = false;
    if (has_day() || !practice.review_count) return; // only asked for when there's nothing but practice
    Recipe any;
    has_gossip = story_next(&story, &library);
    has_recipes = cook_recipes(&library, NULL, 0, &any, 1, setup.seed);
}

// MARK: After the last customer

bool hit(const Input *in, Area a) { return in->touched && in->tx >= a.x && in->tx < a.x + a.w && in->ty >= a.y && in->ty < a.y + a.h; }

static void choose_again(void) { memset(tried, 0, sizeof tried); missed = false; }

static void open_blank(void) {
    choose_again();
    unsigned seed = setup.seed + frame;
    if (is_asking()) choice_count = story_choices(story_line(), solved, &library, &seed, choices, &right_choice);
}

// The end of the day, or back to choosing what to practice.
static void leave(void) {
    if (kind == EVERYTHING) { view = CLOSED; return; }
    plan_day();
    view = OPEN;
}

static void open_recipe(void) {
    choose_again();
    if (recipe_at >= recipe_count) { leave(); return; }
    const Recipe *r = &recipes[recipe_at];
    view = COOKING;
    right_choice = r->right;
    memcpy(choices, r->choices, sizeof choices);
    for (choice_count = 0; choice_count < 4 && choices[choice_count]; choice_count++);
}

static void start_cooking(void) {
    // Words from this session come first
    int first[REVIEWS_PER_DAY + 12], n = 0;
    for (int i = 0; i < library.count && n < REVIEWS_PER_DAY + 12; i++) if (session.rated && session.rated[i] >= 0) first[n++] = i;
    unsigned seed = setup.seed + frame;
    for (int i = n - 1; i > 0; i--) { int j = chance(&seed, i + 1), t = first[i]; first[i] = first[j]; first[j] = t; }
    recipe_count = cook_recipes(&library, first, n, recipes, 2, seed);
    recipe_at = 0;
    // Someone who chose Hanja on the opening screen needn't be asked again
    if (recipe_count && kind == EVERYTHING) view = KITCHEN; else open_recipe();
}

static void after_gossip(void) { if (kind == GOSSIP_ONLY) leave(); else start_cooking(); }

static void start_gossip(void) {
    scene = story_next(&story, &library);
    if (!scene) { after_gossip(); return; }
    line_at = -1;
    view = GOSSIP;
}

// Which of the four was chosen, or -1.
static int chosen(const Input *in) {
    const bool keys[4] = { in->y, in->x, in->b, in->a };
    for (int i = 0; i < choice_count; i++) if (!tried[i] && (keys[i] || hit(in, four[i]))) return i;
    return -1;
}

static bool step_gossip(const Input *in) {
    if (in->start || hit(in, line_at < 0 ? lower : is_asking() ? skip : row2[0])) { after_gossip(); return true; }
    if (is_asking()) {
        int c = chosen(in);
        if (c < 0) return false;
        play(c == right_choice ? RIGHT : WRONG_ONE);
        if (c != right_choice) { tried[c] = missed = true; return true; }
        if (!missed) earn(10);
        solved++;
        open_blank();
        return true;
    }
    if (!in->a && !hit(in, line_at < 0 ? upper : row2[1])) return false;
    solved = 0;
    if (++line_at < scene->count) { open_blank(); return true; }
    scene->done = true;
    scene->heard = setup.time;
    note_about(scene->id, "heard", "-");
    save();
    after_gossip();
    return true;
}

static bool step_cooking(const Input *in) {
    if (in->start || hit(in, skip)) { recipe_at++; open_recipe(); return true; }
    int c = chosen(in);
    if (c < 0) return false;
    cooked_right = c == right_choice;
    play(cooked_right ? RIGHT : WRONG_ONE);
    note_about(recipes[recipe_at].ko, "cook", cooked_right ? "right" : "missed");
    // One that wasn't known may come again another day
    if (cooked_right) { cook_done(recipes[recipe_at].ko); earn(10); } else save();
    view = COOKED;
    return true;
}

static void show_card(void) {
    const Card *c = session_card(&session);
    hinted = false;
    if (c) { view = c->round == MEET ? MEETING : c->round == SEE ? ASKING : WRITING; return; }
    library_finish(&library, setup.today);
    note("done", "-");
    earned = 0;
    earn(customers * 10);
    if (kind != EVERYTHING) { view = CLOSED; return; }
    // The day is saved, so whatever comes now can be left at any time
    start_gossip();
}

static void serve(int full, const char *text) {
    served = full;
    snprintf(served_text, sizeof served_text, "%s", text);
    view = SERVED;
    timer = 75;
}

static Rating rated;
static bool again;

static void rate(Rating r) {
    static const char *names[3] = { "forgot", "vaguely", "knew" };
    const Card *c = session_card(&session);
    Word *w = &library.words[c->word];
    bool first = session.rated[c->word] < 0;
    char t[32];
    rated = r;
    play(r == KNEW ? RIGHT : r == VAGUELY ? SO_SO : WRONG_ONE);
    note(practicing ? "practice" : "see", names[r]);
    if (first) {
        bool moved = true;
        if (practicing) moved = library_practice(w, r, setup.today); else library_rate(w, r, setup.today);
        served_count[r]++;
        customers++;
        save();
        int days = w->next - setup.today;
        if (!moved) strcpy(t, r == FORGOT ? "One more try later" : "Order up!");
        else if (days == 1) strcpy(t, "Back tomorrow"); else snprintf(t, sizeof t, "Back in %d days", days);
    } else strcpy(t, r == FORGOT ? "One more try later" : "Order up!");
    serve(r, t);
}

static void judge(bool right) {
    again = !right;
    play(right ? RIGHT : WRONG_ONE);
    note("write", right ? "right" : "missed");
    signed char *first = &session.rated[session_card(&session)->word];
    if (kind == WRITE_ONLY && *first < 0) {
        // Nobody asked how well it was remembered, so this is what counts at the end
        *first = right ? KNEW : FORGOT;
        served_count[*first]++;
        customers++;
    }
    serve(right ? 2 : 0, right ? "Order up!" : "One more try later");
}

static void after_serving(void) {
    if (session_card(&session)->round == SEE) session_rate(&session, rated);
    else session_next(&session, again);
    show_card();
}

static void start_session(void) {
    play(BELL);
    if (practicing) day = practice;
    customers = 0;
    memset(served_count, 0, sizeof served_count);
    session_start(&session, &library, &day, setup.seed + library.sessions * 977 + frame);
    if (kind == REMEMBER) session_only(&session, SEE);
    if (kind == WRITE_ONLY) session_only(&session, WRITE);
    show_card();
}

// Every answer was saved as it was given. Without its end the lesson counts for no session, and whoever wasn't served is still waiting.
static void leave_lesson(void) {
    earn(paused == VERBS ? grill_settle() : customers * 10);
    session_free(&session);
    plan_day();
    view = OPEN;
}

static void step_open(const Input *in) {
    if (loaded != STORE_OK) return;
    kind = EVERYTHING;
    if (has_day()) {
        practicing = practice.review_count && (in->x || hit(in, lower));
        if (practicing || in->a || hit(in, practice.review_count ? upper : whole)) start_session();
        return;
    }
    if (!practice.review_count) return;
    Kind which[5];
    Area at[5], all;
    int n = kinds(which, at, &all);
    practicing = true;
    if (in->a || hit(in, all)) { start_session(); return; }
    for (int i = 0; i < n; i++) if (hit(in, at[i])) {
        kind = which[i];
        if (kind == GOSSIP_ONLY) start_gossip(); else if (kind == HANJA_ONLY) start_cooking();
        else if (kind == VERBS_ONLY) { grill_open(&library, setup.seed + frame); view = VERBS; }
        else start_session();
        return;
    }
}

bool game_start(const Setup *s) {
    static const char *animals[ANIMALS] = { "bear", "mabubu", "potatoboy", "bober", "cat", "rabbit" }, *moods[3] = { "normal", "happy", "puzzled" };
    static const char *dishes[DISHES] = { "", "-kimbap", "-sundae", "-eomuk" }; // the first is tteokbokki
    setup = *s;
    if (!draw_load(s->art)) return false;
    bool ok = picture_load(&street, s->art, "street") && picture_load(&counter, s->art, "counter") && picture_load(&worktop, s->art, "worktop")
        && picture_load(&pan, s->art, "pot") && picture_load(&pan_open, s->art, "pot-open");
    char name[32];
    for (int i = 0; ok && i < DISHES * 3; i++) {
        int d = i / 3, full = i % 3;
        if (d && !full) { plate[d][0] = plate[0][0]; big[d][0] = big[0][0]; continue; } // an empty plate is an empty plate
        snprintf(name, sizeof name, "plate%d%s", full, dishes[d]); ok = picture_load(&plate[d][full], s->art, name);
        snprintf(name, sizeof name, "big%d%s", full, dishes[d]); ok = ok && picture_load(&big[d][full], s->art, name);
    }
    for (int i = 0; ok && i < ANIMALS * 3; i++) { snprintf(name, sizeof name, "%s-%s", animals[i / 3], moods[i % 3]); ok = picture_load(&animal[i / 3][i % 3], s->art, name); }
    if (!ok || !cook_load(s->art)) return false;

    loaded = s->card ? store_load(&library, s->card) : STORE_EMPTY;
    if (loaded == STORE_EMPTY) {
        char path[128];
        snprintf(path, sizeof path, "%s/samples.tsv", s->art);
        samples = store_read(&library, path) && library.count;
        if (samples) loaded = STORE_OK;
    }
    else if (loaded == STORE_OK) story_load(&story, s->card);
    if (!grill_load(s->art, samples ? NULL : s->card)) return false;
    setup.today = s->time / 86400;
    if (loaded == STORE_OK) plan_day();
    view = OPEN;
    draw_top();
    draw_bottom(false);
    return true;
}

static Changes step(const Input *in, long time) {
    Changes c = { 0 };
    View before = view;
    const Card *card = session_card(&session);
    bool hint = false, keep = false, clear = false;
    setup.time = time;
    if (view == OPEN && time / 86400 != setup.today) {
        setup.today = time / 86400;
        if (loaded == STORE_OK) plan_day();
        c.top = c.bottom = true;
    }
    frame++;
    // The bottom screen is kept while something covers it: the question whether to leave, or the red flash of the stamp
    static Screen aside;
    if (in->start && ((view >= MEETING && view <= COMPARING && view != STAMPING) || (view == VERBS && grill_can_leave()))) {
        aside = bottom_screen;
        paused = view;
        view = LEAVING;
        draw_bottom(false);
        c.bottom = true;
        inked = false;
        return c;
    }
    switch (view) {
    case OPEN:
        step_open(in);
        break;
    case LEAVING:
        if (in->y || hit(in, row2[0])) { leave_lesson(); break; }
        if (!in->a && !in->b && !in->start && !hit(in, row2[1])) return c;
        view = paused;
        bottom_screen = aside;
        c.bottom = true;
        c.stay_awake = view == WRITING || (view == VERBS && grill_is_writing());
        return c;
    case MEETING:
        if (in->a || hit(in, whole)) {
            library_introduce(&library.words[card->word], setup.today);
            note("meet", "-");
            save();
            session_next(&session, false);
            show_card();
        }
        break;
    case ASKING:
        hint = can_hint() && (in->x || hit(in, lower));
        if (!hint && (in->a || hit(in, can_hint() ? upper : whole))) view = RATING;
        break;
    case RATING:
        if (in->y || hit(in, thirds[0])) rate(FORGOT);
        else if (in->b || hit(in, thirds[1])) rate(VAGUELY);
        else if (in->a || hit(in, thirds[2])) rate(KNEW);
        break;
    case SERVED:
        if (--timer <= 0 || (timer < 60 && (in->a || in->touched))) after_serving();
        break;
    case WRITING:
        hint = can_hint() && (in->x || hit(in, row3[1]));
        clear = in->y || hit(in, can_hint() ? row3[0] : row2[0]);
        // The lid closes over the ticket, and the answer above is pressed onto it
        if (in->lid) { play(STAMP); view = COMPARING; keep = true; }
        else if (in->a || hit(in, can_hint() ? row3[2] : row2[1])) { play(STAMP); view = STAMPING; timer = 30; keep = true; }
        else if (!hint && !clear) c.bottom = ink(in);
        else ink_lift();
        break;
    case STAMPING:
        if (--timer <= 0) view = COMPARING;
        break;
    case COMPARING:
        if (in->y || hit(in, row2[0])) judge(false);
        else if (in->a || hit(in, row2[1])) judge(true);
        break;
    case GOSSIP: c.top = step_gossip(in); break;
    case KITCHEN:
        if (in->start || hit(in, lower)) leave();
        else if (in->a || hit(in, upper)) open_recipe();
        break;
    case COOKING: c.top = step_cooking(in); break;
    case COOKED: if (in->a || hit(in, closing_row)) { recipe_at++; open_recipe(); } break;
    case VERBS: {
        GrillStep r = grill_step(in);
        if (r.settle) earn(grill_settle());
        if (r.closed) { plan_day(); view = OPEN; break; }
        c.top = r.top;
        c.bottom = r.bottom;
        if (!r.draw) { c.stay_awake = grill_is_writing(); return c; }
        c.top = true;
        break;
    }
    case CLOSED:
        if (in->a || hit(in, closing)) { session_free(&session); plan_day(); view = OPEN; }
        break;
    }
    if (hint) hinted = true;
    if (view == CLOSED && before != CLOSED) play(FINISH);

    // The red flash covers the ink
    if (view == STAMPING && before == WRITING) aside = bottom_screen;
    if (view == COMPARING && before == STAMPING) { bottom_screen = aside; keep = true; }

    if (c.top || view != before || hint || clear || (before == SERVED && session_card(&session) != card)) {
        draw_top();
        draw_bottom(keep || (hint && view == WRITING));
        c.top = c.bottom = true;
        inked = false;
    } else if (frame % 30 == 0 && !in->touching && view != OPEN && view != KITCHEN && view != CLOSED && view != VERBS) {
        // Not while the pen is down: drawing the top screen costs a frame, which would leave a corner in the line.
        // The title takes too long to draw this often.
        draw_top();
        c.top = true;
    }
    c.stay_awake = view == WRITING || (view == VERBS && grill_is_writing());
    c.quit = before == OPEN && view == OPEN && in->start; // not when START has just skipped back to it
    return c;
}

Changes game_step(const Input *in, long time) {
    const char *before = game_view();
    played = drawn = false;
    Changes c = step(in, time);
    if ((in->touched || in->a || in->b || in->x || in->y || in->start) && !played && !c.quit && (drawn || game_view() != before)) play(TAP);
    return c;
}

const Library *game_library(void) { return &library; }

const char *game_view(void) {
    static const char *names[] = { "open", "meeting", "asking", "rating", "served", "writing", "stamping", "comparing", "gossip", "kitchen", "cooking", "cooked", "closed", "leaving" };
    return view == VERBS ? grill_view() : names[view];
}
