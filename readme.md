# Korean SRS Trainer

A spaced repetition vocabulary trainer for Korean. No accounts, no install — runs entirely in the browser.

## How it works

Add Korean words with their meanings. Each day, words that are due come back for review across 3–4 rounds:

1. **See it** — see the Korean word, reveal the meaning, rate how well you remembered
2. **Say it** — see the English, speak or type the Korean word
3. **Pair it** — spot the odd one out among 4 word pairings (requires API key)
4. **Use it** — write a sentence using the word with a creative prompt

Words you know well appear less often. Words you struggle with come back sooner.

## AI features (optional)

Add an Anthropic API key in the `···` menu to unlock:

- **Collocation quiz** — spot the unnatural word pairing among 3 correct ones
- **Sentence feedback** — scores your writing and suggests improvements
- **Story generation** — turns your sentences into a short funny Korean story at the end of each session
- **Theme grouping** — automatically organizes your word bank by topic

## Adding words

- **One at a time** — type the Korean word and meaning, click "add word"
- **Bulk paste** — paste a list with one word per line, e.g. `갑자기 suddenly`

## Syncing across devices

Your data lives in the browser. Use **export/import** in the `···` menu to move your progress between devices.

## Nintendo DSi

`ds/` holds a game version for the Nintendo DSi, set at a tteokbokki stall. It syncs with the iPhone app through its SD card. See [ds/README.md](ds/README.md).

## iPhone app

`ios/` holds a native version for iPhone and iPhone Duo. It introduces at most 10 new words a week (up to 12, in Settings); the rest wait in line. In place of **Pair it** and **Use it**, it has a weekly story to fill in and sentences to complete, both written by Claude with your API key.

It also has:

- **Weekly grammar** — practice one grammar pattern a week, with sentences written by Claude (requires API key). Each pattern links out to a lesson on [HowToStudyKorean](https://www.howtostudykorean.com/) for a full explanation and more learning. This project isn't affiliated with the site.
- **Guess the word** — work out new words from Hanja you already know
- **Memory hooks** — add a sound-alike or odd picture to a word, or ask Claude for ideas (requires API key)
- **Practice all** — go through every word you've started, even when nothing is due
- **Sync with the DSi** — add the reviews made in the DSi game, and send it your latest words
- **Meaning lookup** — fill in a word's meaning from the built-in dictionary

To move over: use **export progress** (and **export stories**) in the web app's `···` menu, get the files onto the phone (AirDrop or iCloud Drive), then use **Import a file** in the app for each one. The two don't sync after that.

To run it, open `ios/SRSTrainer.xcodeproj` in Xcode. To run the tests:

```bash
(cd ios/TrainerCore && swift test)
(cd ios/LookupCore && swift test)
```

Dictionary meanings, Hanja and the Korean example sentences in Guess the word come from the Basic Korean Dictionary (National Institute of Korean Language), shortened and adapted under [CC BY-SA 2.0 KR](https://creativecommons.org/licenses/by-sa/2.0/kr/). Details are in [ios/LookupCore/README.md](ios/LookupCore/README.md).

## Running locally

```bash
python3 -m http.server 8000
# open http://localhost:8000
```

Deployed via GitHub Pages — push to `main` to deploy.
