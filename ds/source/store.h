// The files on the SD card. words.tsv comes from the Mac and is only read. progress.tsv is the DS's own.
#pragma once
#include "srs.h"

typedef enum { STORE_OK, STORE_EMPTY, STORE_BROKEN } StoreResult;

// A newer words.tsv from the iPhone app replaces what's here, and the answers in log.tsv that it didn't have yet are
// added again on top. One without a date, made from a web app export, only adds words and updates meanings and hooks.
StoreResult store_load(Library *l, const char *folder);
bool store_read(Library *l, const char *path); // a single word file, such as the samples
bool store_save(const Library *l, const char *folder);
// One line for each answer, which the iPhone app reads.
bool store_log(const char *folder, long time, const char *ko, const char *round, const char *result);
