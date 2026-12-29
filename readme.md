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

## iPhone app

`ios/` holds a native version for iPhone and iPhone Duo. It introduces at most 10 new words a week (up to 12, in Settings); the rest wait in line. In place of **Pair it** and **Use it**, it has a weekly story to fill in and sentences to complete, both written by Claude with your API key.

To move over: use **export progress** (and **export stories**) in the web app's `···` menu, get the files onto the phone (AirDrop or iCloud Drive), then use **Import a file** in the app for each one. The two don't sync after that.

To run it, open `ios/SRSTrainer.xcodeproj` in Xcode. Tests: `cd ios/TrainerCore && swift test`.

## Running locally

```bash
python3 -m http.server 8000
# open http://localhost:8000
```

Deployed via GitHub Pages — push to `main` to deploy.
