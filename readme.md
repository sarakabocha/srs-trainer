# Korean SRS Trainer

A spaced repetition vocabulary trainer for Korean, for iPhone and Nintendo DSi.

## iPhone app

`ios/` holds the app for iPhone and iPhone Duo. It introduces at most 10 new words a week (up to 12, in Settings); the rest wait in line. A weekly story to fill in and sentences to complete are written by Claude, with your own Anthropic API key.

It also has:

- **Weekly grammar** — practice one grammar pattern a week, with sentences written by Claude (requires API key). The 47-week plan shows your progress and lets you practice past weeks again. Each pattern links out to a lesson on [HowToStudyKorean](https://www.howtostudykorean.com/) for a full explanation and more learning. This project isn't affiliated with the site.
- **Trouble spots** — see the words and grammar you miss most, with your wrong answers next to the right ones.
- **Guess the word** — work out new words from Hanja you already know
- **Memory hooks** — add a sound-alike or odd picture to a word, or ask Claude for ideas (requires API key)
- **Practice all** — go through every word you've started, even when nothing is due
- **Words from Korean Lookup** — words bookmarked in the Korean Lookup app on the same phone join the waiting line by themselves
- **Home screen widget** — one of your words at a time, with its meaning a tap away
- **Meaning lookup** — fill in a word's meaning from the built-in dictionary
- **Sync with the DSi** — add the reviews made in the DSi game, and send it your latest words

Your words, progress and mistakes stay on the phone, so save a backup from Settings now and then.

To run it, open `ios/SRSTrainer.xcodeproj` in Xcode. To run the tests:

```bash
(cd ios/TrainerCore && swift test)
(cd ios/LookupCore && swift test)
```

## Nintendo DSi

`ds/` holds a game version for the Nintendo DSi. It syncs with the iPhone app through its SD card. See [ds/README.md](ds/README.md).

## The old web app

This project began as a web app, which has been taken down. Files exported from it still work: use **Import a file** in the iPhone app's Settings.

## Credits

Dictionary meanings, Hanja and the Korean example sentences in Guess the word come from the Basic Korean Dictionary (National Institute of Korean Language), shortened and adapted under [CC BY-SA 2.0 KR](https://creativecommons.org/licenses/by-sa/2.0/kr/). Details are in [ios/LookupCore/README.md](ios/LookupCore/README.md).

The fonts in the DSi game are credited in [ds/README.md](ds/README.md).
