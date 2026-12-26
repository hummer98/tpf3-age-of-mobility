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
  (the "Changes to the game" lines, the sale-end rows and the names in
  them, the amounts of the statistics tab; their keys have `__r__` in
  them). `--stale` below lists every key with its English.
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
- **Numbers**: the same numbers as the English (years, km/h, %, $). The
  separators may be your language's (`1,5 %` for `1.5%`, `1 000` for
  `1,000`), the digits have to be the same (`anni 1950`, not `anni ’50`;
  `1.000`, not `1000`). In Chinese and Korean the values are compared, so
  `44 million` is `4400万` and `2.33 million` `233만`; `October 1987` may be
  `1987年10月`, and a number may be in words on one side only (`three` = `3种`,
  `3 kinds` = `三种`). Write what the English spells out the way your language
  does, in figures where that reads best: `forty-nine years` = `49년`, `the
  billion dollars` = `10억 달러`, `a thirty-seventh` = `37분의 1`, `the nickel
  fare` = `5센트 운임`, `the 1000s digit` = `천의 자리`. In every language a
  century may be in Roman or Arabic figures (`20th century` = `siglo XX`,
  `nineteenth century` = `19. Jahrhundert`), as long as it is the same century.
  What fails in Chinese and Korean though it reads well, and what passes:
  `20世纪50年代` for `1950s`: write `1950年代`, `1950년대`; `每1个月`, `월 1회` for
  `monthly`, `1대당` for `per vehicle`: `每月`, `매월`, `每辆车`, `차량마다`; `2.5년`
  for `two and a half years`, `10배` for `tenfold`, `1년` for `a year`: `2년 반`,
  `열 배`, `일 년`; a figure
  the English does not have stays out. **Write months in figures** (`10月`,
  `10월`; not `十月`, `시월`): only then is the month compared. A month's number
  stands only for the same month, and a date keeps its day (`6 May` =
  `5月6日`). Numbers in characters are read
  whole (`十五分钟` = `15 minutes`, `3천 명` = `3,000 people`).
  In the other languages a scale word of another size is a warning (`44
  Milliarden` for `44 million`; `billion` is 10⁹ in English, 10¹² in German,
  Spanish, French, Italian, Dutch and Polish), and so is a number whose digits
  changed places (`5,3` for `3.5`).
- **Lines**: as many lines (`\n`) as the English. Some lists are matched
  line by line (the new vehicles of a decade, the game lines of an event).
- **Spaces at the edges**: keep the spaces at the start and end of a text
  as the English has them. Some texts are pieces the mod joins (`" and "`,
  a note starting with a space); without them the words run together
  (a warning).
- **Characters**: only those the game's font for your language has (Lato, or
  Noto Sans CJK for Japanese, Korean and Chinese): the game draws any other
  as `?`. The list is `tools/font_charsets.lua`, made from the game's fonts
  by `python3 tools/font_charsets.py`; run it again when a game update
  changes them (`--check` tells).
- **Nothing left in English**: a text, or one line of a longer text, that is
  still the English is an error. Where it has to be the same (a name, a word
  your language shares), add it to `tools/locale_same.lua` with the reason: a
  word spelled the same in your language as a line of your language's own
  block (`fr = { aom_window__s__kind_bus = true, -- Bus`), a name of a mod or a
  person under `keys`, one line of a longer text under `lines`. Texts without a word (`x0.5`,
  `{1} km/h`) and vehicles' names need no line there.
- **Keys**: only keys the mod has. A key it no longer has (the text was
  removed or renamed) is warned about and not used: delete the line (the
  tests fail while the repository's files have one).

A **warning** (not an error) is printed for a short text (a button, a tab,
a table cell; up to 15 characters in English) that is much longer than its
English (more than 1.8 times; CJK characters count double): it may be cut
off in the game. Look at it in the game, or shorten it.

Three more warnings, to look at one by one:

- **The glossary**: when `docs/terms_i18n.md` is there, a term of it in the
  English whose translation (any of the forms given, an ending apart) is not
  in yours. The check reads every table of that file with a column (or a
  row) for English and one for a language code.
- **Russian and Polish numbers**: a noun in the wrong form after a written
  number (`5 года`), and a whole word after an `{n}` the English counts with
  (`{1} years`): the game fills in any number and the word stays as it is, so
  put it another way (`Лет: {1}`) or shorten it (`{1} мин.`). Where the
  numbers are fixed, the text has them in it (`10 years`, `5 years`: each its
  own key), so write each as it is.
- **Months in Chinese and Korean**: a month the English names that your text
  does not have (`1973年` for `October 1973`). Write it, in figures; leave it
  only if the word is part of a name there (`Mr May`).

## Keys whose English does not say where it is shown

All begin with `hummer_age_of_mobility_`. "All" is every language.

| Key | English | Languages | When it is on the screen |
|---|---|---|---|
| `aom_window__r__money_plain` | `${1}` | all | statistics tab: an amount below the smallest unit (`$999`) |
| `aom_window__r__money_k` | `${1}K` | all but ko, zh_CN, zh_TW | statistics tab: an amount from a thousand (`$966K`) |
| `aom_window__r__money_m` | `${1}M` | all but ko, zh_CN, zh_TW | statistics tab: an amount from a million (`$15.1M`; German `{1} Mio. $`) |
| `aom_window__r__money_b` | `${1}B` | all but ko, zh_CN, zh_TW | statistics tab: an amount from a billion, 10⁹ (`$1.50B`; German `Mrd.`, not `Billion`) |
| `aom_window__r__money_e4` | `${1} ten thousand` | ko, zh_CN, zh_TW only | statistics tab: an amount from ten thousand (`1,508万`) |
| `aom_window__r__money_e8` | `${1} hundred million` | ko, zh_CN, zh_TW only | statistics tab: an amount from a hundred million (`4.12亿`); with either of the two missing, the English `$412M` is shown |
| `aom_window__r__aging_times` | `x{1}` | all | economy and pollution tabs, the ageing rows: "doubles" as a figure, put into `tab_economy_r…`'s sentence |
| `aom_window__r__aging_years_10`, `_5` | `10 years`, `5 years` | all | the same rows: the years, in the form the sentence wants after "over" |
| `aom_window__r__chart_unit` | `km/h` | all | speed tab: the unit above the chart's scale |
| `aom_window__s__unit_kmh` | `km/h` | all | extra edition and statistics tab: the unit on its own, beside or under the figure of a speed |
| `era_and_region__r__exp_value` | `{1}km/h` | all | era popup, "Changes to the game": the expected speed; `{1}` is `7.9` or `7.1 → 7.9` |
| `aom_window__r__ended_row` | `{1}: {2}` | all | era popup, the list of vehicles going off sale: year and one name |
| `aom_window__r__ended_line` | `{1}: off sale — {2}` | all | the same in one line, year and several names; also the form of those lines in `era_…_vehicles` |
| `aom_window__r__vehicle_…` | a name | all | the names in that list |
| `era_and_region__r__upgrade_lead`, `_join`, `_tail` | `From {1}, ` … | all | era popup: one sentence in pieces: lead, one or two of `upgrade_pollution_…` / `upgrade_boost_…` with join between them, tail |
| `core__r__price_levels_item`, `_sep` | `{1} {2} / {3}` | all | inflation setting: each level's name, prices and wages a year, and the mark between the levels |
| `core__r__punct_colon`, `_list` | `: `, `, ` | all (has a default) | the marks before a reason and between names in the lines the mod makes |
| `aom_window__s__step_alt_then` | ` → ` | all | levels tables: between the cargoes tried one after another |

Names of vehicles: `..._r__vehicle_<name>` are the names in the sale-end rows
of the era popups. Use the name the game itself shows in your language (the
vehicle store), and the same one in the new-vehicle lines
(`..._era_<region>_<decade>_vehicles`). The maintainer has a tool that
drafts both from the game's own translations.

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

One of the tests (`tests/core/pseudo_language_test.lua`) builds the window,
the popups, the cards and the notifications in a made-up language with every
text marked, and fails when a word of plain English is left: a text no
translation file can reach. Someone adding a text to the mod gives it a key
(`F.strings`, or `F.runtimeStrings` for a text made while the game runs).

The numbers the mod fills in (`{1}` = `12.8`, `$110,520`, `+5%`) are written
in your language's way by `content/core/number.lua`: the decimal mark, the
thousands separator and the percent sign of each language stand there, the
same as in section 3 of `docs/terms_i18n.md` (a test compares the two; change
both together). The same test as above fails when a number the code makes is
left in the English way.

`generate.lua` writes your translations into `strings.json` (one block per
language), which the game reads. Commit the translation file together with
the regenerated files (`strings.json`, `content/core/build.lua`,
`content/mod.script.lua`).

To see it in the game, switch the game's language (Settings) and restart
the game: the settings screen, the AoM window and the era introductions
should show your texts.
