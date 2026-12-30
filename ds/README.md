# Tteokbokki stall

The trainer as a Nintendo DSi game. Every word is a customer: first you remember what it means, then you write it on an order ticket with the stylus. It follows the same review rules as the iPhone app.

## Put it on the DSi

You need a DSi that starts homebrew from its SD card (TWiLight Menu++).

1. Copy `stall.nds` to the SD card.
2. Export your words from the iPhone app, then run `python3 tools/prepare_words.py export.json words.tsv`.
3. Make a folder `srs-trainer` at the top of the SD card and put `words.tsv` in it.

Without `words.tsv` the game uses four sample words and saves nothing.

To keep `srs-trainer` out of the DSi menu, run `chflags hidden /Volumes/CARD/srs-trainer` on the Mac, with your card's name for CARD. In Finder, Cmd+Shift+. shows hidden folders.

## Sync with the iPhone

In the iPhone app, open Settings and choose **Sync with the DSi**. Then pick the SD card in a card reader, or a copy of its `srs-trainer` folder in iCloud Drive. The app adds the reviews made on the DSi and writes a new `words.tsv` and `story.tsv`. If you used a copy, put both back on the card.

The next time the game starts, it takes over the words and progress from the iPhone, and keeps any answers given since. Your coins stay on the DSi. A word deleted on the iPhone also goes from the DSi.

`prepare_words.py` does the second half with a backup from the iPhone app. The iPhone learns nothing about the DSi that way.

With an old export from the web app, `words.tsv` only adds words, and the ones the DSi already has keep their progress.

## Practice

**Practice** on the opening screen works any day, also when nothing is due. It takes up to 20 words you've already started. Remembering a word early leaves its review date alone, and a forgotten word comes back tomorrow, as in the iPhone app.

When there's nothing else to do, **Practice everything** goes through it all, and the buttons below it practice one kind:

- **Remember** and **Write** take the same words, for one round only. Each earns 10 coins a word and counts as a session. Writing leaves review dates alone.
- **Gossip** and **Hanja** are the two parts described below. Each is only there when it has something to play.
- **Verbs** is the verb grill, which isn't part of **Practice everything**.

## The verb grill

Conjugation practice with 120 verbs and adjectives and six endings. A round has three parts, which can also be played on their own:

- **Sort the skewers**: drag six verbs to the tray that says what happens to them before 아/어요. Each round has two kinds of irregular verbs, and some that only look irregular.
- **Grill the verb**: build five forms step by step: the ending, the stem, then the two together. After every step you see why it's right or wrong. The last one you write yourself.
- **Rush hour**: ten quick orders with the verbs from before. A customer waits eight seconds, and a little less when you're on a streak.

A missed verb comes again at the end of its part. After that it comes up more often, as do the kinds of verbs and the endings that go badly, and words from your own list. A right answer earns 10 coins, and every fifth in a row during rush hour 10 more. None of it changes a review date or counts as a session.

## After the last customer

- **Overheard gossip** is a part of the week's story from the iPhone app. Two customers tell it, and you choose the words that are missing. It comes once all its words have been met. When you've heard every part, the one heard longest ago comes again. New parts need a sync, or `prepare_words.py` with a new backup.
- **Cook up a word** starts with a title screen, where you can skip it, and gives you two new words made of Hanja from words you've met, such as 월급 from the 급 in 급식. One you solve doesn't come back, here or in the iPhone app. This works without a sync.

A right answer earns 10 coins, in the story only at the first try. Neither changes when a word is reviewed. Both can be skipped, as the day is already saved.

## Controls

Everything works with the stylus. The buttons:

- **A** goes on, and means "Knew it" or "Got it"
- **B** is "Vaguely"
- **Y** is "Forgot" or "Missed it", and clears the ticket while writing
- **X** gives a hint, and starts practice from the opening screen while customers are waiting
- **Y**, **X**, **B** and **A** choose one of four answers, from the upper left to the lower right
- **Y**, **X** and **A** put a verb on the left, middle or right tray
- **START** leaves a lesson, after asking. The answers so far are saved, 10 coins for each customer served are yours, and the rest keep waiting, but it doesn't count as a session.
- **START** also skips the story, a recipe or the title screen before the recipes, and leaves the game from the opening screen
- **Closing the lid** while writing stamps the order

## Files on the SD card, in `srs-trainer`

- `words.tsv` comes from the Mac. The game only reads it.
- `story.tsv` is the week's story and the words already solved in "Guess the word". The game only reads it, and does without if it's missing.
- `progress.tsv` is the progress made on the DSi, saved after every new word and rating.
- `verbs.tsv` is how the verb grill is going. The iPhone app doesn't read it.
- `log.tsv` has every answer with its time, for the iPhone app. Don't delete it before you've synced.

## Build it

Needs [BlocksDS](https://blocksds.skylyrac.net) in `/opt/wonderful`.

- `make` builds `stall.nds`
- `make test` checks the review rules, the save files and the word converter
- `make preview` plays a day on the Mac and saves pictures of the screens, then checks practice of each kind and the verb grill
- `python3 tools/bake_recipes.py` after a change to the iPhone app's Hanja lists
- `python3 tools/bake_verbs.py` after adding a verb to the list in it. The iPhone app's tests compare the forms with its own rules.
- `python3 tools/bake_sounds.py` after changing a sound effect. They're all made in there, not recorded.
- `python3 tools/bake_art.py` after changing a picture in `art/`

The lettering is [Jua](https://fonts.google.com/specimen/Jua) by Woowahan Brothers, under the SIL Open Font License. The Hanja are from [Noto Sans KR](https://fonts.google.com/noto/specimen/Noto+Sans+KR), under the same license. Both are converted to small pictures for the game. The license texts are [OFL-Jua.txt](nitrofs/font/OFL-Jua.txt) and [OFL-NotoSansKR.txt](nitrofs/font/OFL-NotoSansKR.txt), and are also inside `stall.nds`.

The Hanja, meanings and sentences in `nitrofs/recipes` come from the Basic Korean Dictionary by the National Institute of Korean Language, shortened, under CC BY-SA 2.0 KR. The English of those sentences was written for the iPhone app.
