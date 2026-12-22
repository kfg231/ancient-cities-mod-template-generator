# Ancient Cities Mod Template Generator

Two standalone Windows batch files that create mod templates for [Ancient Cities](https://store.steampowered.com/app/667610/).

They are a workaround for the in-game **Mods > Create** buttons, which can fail silently: you confirm the dialog, but nothing appears in the `Mod` folder. This was seen on game version 1.9.5.

> **Status:** File generation has been tested against the 1.9.5 game data. Loading the generated mods in the game has not been confirmed yet. Please open an issue to report whether it works for you.

## Requirements

- Windows with Windows PowerShell 5.1 (included in Windows 10 and 11)
- Ancient Cities installed through Steam

## Usage

1. Download the batch file you need:
   - `CreateGenericMod.bat` for a generic mod
   - `CreateLanguageMod.bat` for a translation mod
2. Double-click it and answer the prompts. Press Enter to accept a default shown in `[brackets]`.
3. Restart the game and enable the mod in the mod list.
4. For a translation mod, restart again, then select the language in the options.

The game is located through your Steam libraries. If it is not found, you are asked for its folder. Mods are created in:

```
Documents\Uncasual Games\Ancient Cities\Mod\<mod title>
```

An existing mod with the same name is never overwritten. The game's own files are not modified.

Prompts are in Japanese on Japanese systems and in English everywhere else.

## What is generated

### Generic mod

```
<mod title>\
  Index.art
  Thumbnail.jpg
  Ancient\          Put replacement files here, using the same paths as the game data
```

### Translation mod

Enter a two-letter [ISO 639-1](https://en.wikipedia.org/wiki/List_of_ISO_639_language_codes) code, such as `ja`, `ko` or `ru`.

```
<mod title>\
  Index.art
  Thumbnail.jpg
  Ancient\
    Language\<code>\Index.art
    Language\<code>\Language.h      Grammar rules, copied from English
    ...\*.<code>.loc                Copies of the English text files
```

Tutorial voice audio is not included.

## Translating

Each entry in a `.loc` file starts with a heading. `##` marks it as untranslated:

```
##./Localization/Menu/Continue
CONTINUE
```

Translate the text and change `##` to `#`:

```
#./Localization/Menu/Continue
Your translation
```

- Some entries contain code, such as `StrAdd(sOut, L"From ");`. Translate only the text inside the quotes.
- Keep the files encoded as **UTF-16 LE with BOM**.
- You may need to adapt `Language.h` to your language's grammar.

## Notes

- Generated translation mods contain the game's original English text and artwork, which belong to Uncasual Games. This repository contains no game files.
- This is an unofficial project, not affiliated with or endorsed by Uncasual Games.

## License

[MIT](LICENSE). This covers the scripts in this repository, not the game content in generated mods.
