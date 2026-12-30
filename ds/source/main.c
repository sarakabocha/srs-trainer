// The DS side: screens, stylus, buttons, lid, clock and SD card.
#include <fat.h>
#include <filesystem.h>
#include <nds.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <time.h>
#include "game.h"

static void show(const Screen *s, int background) {
    DC_FlushRange(s, sizeof *s);
    dmaCopy(s->px, bgGetGfxPtr(background), sizeof *s);
}

static void *samples[SOUNDS];
static long sizes[SOUNDS];

// One that can't be read stays silent.
static void load_sounds(void) {
    static const char *names[SOUNDS] = { "tap", "pick", "right", "soso", "wrong", "stamp", "sizzle", "bell", "tick", "streak", "finish" };
    soundEnable();
    for (int i = 0; i < SOUNDS; i++) {
        char path[48];
        snprintf(path, sizeof path, "nitro:/sound/%s.bin", names[i]);
        FILE *f = fopen(path, "rb");
        if (!f) continue;
        fseek(f, 0, SEEK_END);
        long size = ftell(f);
        rewind(f);
        void *data = size > 0 ? malloc(size) : NULL;
        if (data && fread(data, 1, size, f) == (size_t)size) {
            DC_FlushRange(data, size); // the sound chip reads the memory itself
            samples[i] = data;
            sizes[i] = size;
        } else free(data);
        fclose(f);
    }
}

static void play_sound(Sound s) { if (samples[s]) soundPlaySample(samples[s], SoundFormat_16Bit, sizes[s], 22050, 110, 64, false, 0); }

static void stop(const char *why) {
    consoleDemoInit();
    printf("\n\n  Tteokbokki stall\n\n  %s\n\n  Press START to leave.", why);
    do { swiWaitForVBlank(); scanKeys(); } while (!(keysDown() & KEY_START));
}

int main(void) {
    if (isDSiMode()) setCpuClock(true); // twice as fast
    bool card = fatInitDefault();
    if (!nitroFSInit(NULL)) { stop("The game's files can't be read."); return 1; }

    static char folder[32];
    if (card) {
        snprintf(folder, sizeof folder, "%ssrs-trainer", fatGetDefaultDrive());
        mkdir(folder, 0777);
    }

    videoSetMode(MODE_5_2D);
    videoSetModeSub(MODE_5_2D);
    vramSetBankA(VRAM_A_MAIN_BG);
    vramSetBankC(VRAM_C_SUB_BG);
    int top = bgInit(3, BgType_Bmp16, BgSize_B16_256x256, 0, 0), bottom = bgInitSub(3, BgType_Bmp16, BgSize_B16_256x256, 0, 0);
    lcdMainOnTop();

    load_sounds();
    long now = time(NULL);
    Setup setup = { .art = "nitro:", .card = card ? folder : NULL, .time = now, .seed = (unsigned)now, .play = play_sound };
    if (!game_start(&setup)) { stop("The art can't be read."); return 1; }
    show(&top_screen, top);
    show(&bottom_screen, bottom);

    bool awake = false;
    while (1) {
        swiWaitForVBlank();
        scanKeys();
        u32 down = keysDown(), held = keysHeld();
        touchPosition pen = { 0 };
        if (held & KEY_TOUCH) touchRead(&pen);
        // The first reading after the pen lands can be empty
        static bool was;
        bool touching = held & KEY_TOUCH && pen.rawx && pen.rawy;
        Input in = {
            .a = down & KEY_A, .b = down & KEY_B, .x = down & KEY_X, .y = down & KEY_Y, .start = down & KEY_START,
            .touching = touching, .touched = touching && !was, .lid = held & KEY_LID, .tx = pen.px, .ty = pen.py,
        };
        was = touching;
        Changes c = game_step(&in, time(NULL));
        if (c.top) show(&top_screen, top);
        if (c.bottom) show(&bottom_screen, bottom);
        // While you write, the closing lid is the stamp. After that it sends the DS to sleep as usual.
        if (c.stay_awake != awake) {
            awake = c.stay_awake;
            if (awake) disableSleep(); else enableSleep();
        }
        if (c.quit) return 0;
    }
}
