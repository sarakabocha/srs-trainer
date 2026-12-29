# LookupCore

A copy of the dictionary package from the Korean Lookup app, without its history. `Flashcard.swift`, `Hanja.swift`, their tests and `Tools/` are new here.

`dictionary.tsv` is made from the Basic Korean Dictionary (Krdict), National Institute of Korean Language, [CC BY-SA 2.0 KR](https://creativecommons.org/licenses/by-sa/2.0/kr/). It was shortened and reordered, and is shared under the same license.

`hanja.tsv` (the characters behind each word) and the example sentences in `guesses.tsv` come from the same dictionary, under the same license. `Tools/build_hanja.py` makes them from its official XML download. The English label for each character, the English of the example sentences and the choice of words to guess were written for this app; words whose characters differ from the dictionary's are left out.
