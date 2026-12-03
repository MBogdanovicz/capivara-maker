# Localization

The game ships in English (`en`) and Brazilian Portuguese (`pt_BR`). More
languages can be added later without code changes.

## Files

| File | Purpose |
|---|---|
| `locale/messages.pot` | Template with every message id (no translations) |
| `locale/en.po` | English text |
| `locale/pt_BR.po` | Brazilian Portuguese text |

Translations use gettext `.po` files, which Godot loads directly (listed under
**Project Settings > Localization > Translations**). They work with standard
translation tools such as Poedit, Weblate or Crowdin.

## Rules

- Never hard-code player-facing text. Use a message id and `tr()`:
  ```gdscript
  label.text = tr(&"HUD_STATE") % tr(&"STATE_RUN")
  ```
  Controls whose text is a message id are translated automatically by Godot.
- Message ids are stable `UPPER_SNAKE_CASE` keys grouped by prefix
  (`HUD_`, `STATE_`, `MENU_`, `EDITOR_` ...).
- When adding a message, add it to **all three** files (`messages.pot`,
  `en.po`, `pt_BR.po`). English is the fallback when a translation is missing.
- Use `%s` / `%d` / `%.1f` placeholders instead of concatenating strings, since
  word order differs between languages.
- Leave room for longer text: Portuguese strings are often 20-30% longer than
  English.

## Choosing the language

`GameSettings` (autoload) picks the language on startup:

1. The language saved in `user://settings.cfg`, if any.
2. Otherwise the operating system language (`pt*` maps to `pt_BR`).
3. Otherwise English.

`GameSettings.set_locale()` changes and saves it; the **L** key cycles through
the supported languages in the prototype.

## Adding a language

1. Copy `locale/messages.pot` to `locale/<locale>.po` and set the `Language`
   header (for example `es`).
2. Translate every `msgstr`.
3. Add the file to `internationalization/locale/translations` in
   `project.godot` and the locale to `GameSettings.SUPPORTED_LOCALES`.
