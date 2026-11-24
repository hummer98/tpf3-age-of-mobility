# Translating Age of Mobility Rework

The mod is written in Japanese and English. Every other language Transport
Fever 3 offers has a translation file of its own, and a language grows by
adding lines to that file: nothing else in the mod needs to change. A text
without a translation shows in English.

## The languages

TF3's codes, as the game names its own folders (`base/strings/<code>/`):

`de`, `es`, `fr`, `it`, `nl`, `pl`, `pt_BR`, `ru`, `ko`, `zh_CN`, `zh_TW`

(plus `en` and `ja`, which live in the mod's own files and have no
translation file). The case matters: `pt_BR`, not `pt_br` or `pt-BR`.

## The file

`content/translations/<code>.lua`, for example `content/translations/de.lua`:

```lua
return {
	["hummer_age_of_mobility_on"] = { text = "Ein", src = "005974e2" },
	["hummer_age_of_mobility_era_and_region__s__title_era"] = { text = "Die {1}er Jahre ({2})", src = "32e016dd" },
}
```

- The key is the text's key: a key of `strings.json` (the settings, the
  windows, the era introductions) or of a text the mod makes while it runs
  (the "Changes to the game" lines, the sale-end rows; their keys have
  `__r__` in them). `--stale` below lists every key with its English.
- `text` is the translation.
- `src` is the hash of the English the translation was made from (8 hex
  digits). It is how the mod knows a translation is out of date: when the
  English changes, its hash changes, and the old translation is "stale".
  Take it from the `src` field of the `--stale` list; never make it up.
- Only these two fields. The file is data: no code, no globals.

## What happens to a missing or stale translation

- Missing: the English is shown (the game never shows the bare key).
- Stale (the English changed since): the English is shown for short texts
  (settings, buttons, headings, table cells), and the old translation is
  kept for the main texts of the era introductions, so a small edit of the
  English does not send them all back to English. Which keys keep their
  old text is one setting, `KEEP_STALE` in `content/core/l10n.lua`.

## Finding what to translate: `--stale`

From the mod's folder:

```sh
luajit tools/generate.lua --stale              # every language: counts, stale keys
luajit tools/generate.lua --stale de fr        # only these
luajit tools/generate.lua --stale --json out de
```

`--json DIR` writes `DIR/<code>.json`: a list of the texts the language
lacks, each as

```json
{"key": "...", "state": "missing", "src": "005974e2", "en": "On", "ja": "オン"}
```

(`state` is `missing` or `stale`; a stale one also has `old`, the
translation it had). Translate from `en`, with `ja` as a second reference
(the English was written from the Japanese), and put each result into the
file as `["<key>"] = { text = "<translation>", src = "<src>" }`. This is
also the form to hand to a translation tool or an AI: give it the JSON and
ask for the same list with a `text` field added.

## The rules a translation must keep

`luajit tools/generate.lua` checks every file and stops (writing nothing)
when one breaks them:

- **Placeholders**: `{1}`, `{2}`, ... are filled in by the mod (a year, a
  name, a number). Keep each of them, as many times as the English has
  them; the order may change (`{2} … {1}` is fine). Do not translate them
  and do not add new ones.
- **Numbers**: the same numbers as the English (years, km/h, %, $). Write
  them the way your language does (`1,5 %` for `1.5%` is fine: only the
  digits are compared).
- **Lines**: as many lines (`\n`) as the English. Some lists are matched
  line by line (the new vehicles of a decade, the game lines of an event).
- **Spaces at the edges**: keep the spaces at the start and end of a text
  as the English has them. Some texts are pieces the mod joins (`" and "`,
  a note starting with a space); without them the words run together
  (a warning).
- **Keys**: only keys the mod has. A key it no longer has (the text was
  removed or renamed) is warned about and not used: delete the line (the
  tests fail while the repository's files have one).

A **warning** (not an error) is printed for a short text (a button, a tab,
a table cell; up to 15 characters in English) that is much longer than its
English (more than 1.8 times; CJK characters count double): it may be cut
off in the game. Look at it in the game, or shorten it.

Joining marks: the lines the mod puts together while running use `： ` and
`、` in Japanese and Chinese and `: ` and `, ` elsewhere. A language that
wants its own (French ` : `, say) sets
`hummer_age_of_mobility_core__r__punct_colon` or `..._punct_list` in its
file like any other text.

## Checking your file

```sh
luajit tools/generate.lua          # checks the files, then writes strings.json
luajit tools/generate.lua --check  # the generated files are up to date
luajit tests/run.lua               # every test; must end in "0 failed"
```

`generate.lua` writes your translations into `strings.json` (one block per
language), which the game reads. Commit the translation file together with
the regenerated files (`strings.json`, `content/core/build.lua`,
`content/mod.script.lua`).

To see it in the game, switch the game's language (Settings) and restart
the game: the settings screen, the AoM window and the era introductions
should show your texts.
