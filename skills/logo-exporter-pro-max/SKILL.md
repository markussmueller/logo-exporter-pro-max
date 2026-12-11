---
name: logo-exporter-pro-max
description: Export a logo package with Logo Exporter Pro Max on a Mac, from SVG files the person hands over. Use when someone gives you logo SVGs and wants the files a brand hands out (every colour combination, with and without clear space, as PNG, JPG, SVG and CMYK PDF; transparent ones as PNG and SVG) or favicons, app icons, Open Graph or social images made from a logo. Not for drawing, redrawing or editing a logo, not for raster-only logos (PNG or JPG without an SVG), and not on Windows or Linux.
---

# Logo Exporter Pro Max

You write a job file, run the app's command line without a window, and check the JSON report. Walk the steps in order.

## 1. Find the app

```bash
APP=/Applications/LogoExporterProMax.app
[ -d "$APP" ] || APP=$(mdfind 'kMDItemCFBundleIdentifier == "io.github.markussmueller.LogoExporterProMax"' | head -1)
BIN="$APP/Contents/MacOS/LogoExporterProMax"; test -x "$BIN" && echo "$BIN"
```

- Nothing printed → the app has to be built first: follow the README's Install section. Ask before installing anything, since it changes the person's machine.
- Always call `"$BIN"` with `export` or `brand-file` as the first argument. Without one of them it opens the app window and never returns. `"$BIN" export --help` lists the options.
- Check `command -v inkscape gs`. Without Inkscape, PNG, JPG and PDF fail; without Ghostscript, the print PDFs fail. Leave out those formats and say so, instead of exporting a broken package.

## 2. Collect what only the person knows

Ask for anything missing. A wrong colour or a wrong logo ends up in every one of the 100+ files, so never invent one.

- **Brand name**: it goes into every file name.
- **Logo files**: one SVG per variant, with its role: `horizontal`, `vertical` or `icon`. Use them as they are. Never draw, redraw, trace or invent a missing variant: export the ones that exist and name the missing ones.
- **Brand colours**: name and hex. CMYK values if they have them.
- **Combinations**, **clear space** (a share of the logo height on every side) and **sizes** (the job's `resolutions`).
- A brand file (JSON design tokens, see the README) can supply colours, CMYK and clear space: pass it as `"brandFile"`.

When the person can't answer, use these defaults and list each one in your report:

| Missing | Default | Why |
|---|---|---|
| Brand name | the brand file's name, else the name in the logo, else the folder name | file names need one |
| Role | from the file name (`horizontal`, `vertical`, `icon`, `mark` = icon) | the person named the files |
| Combinations | each colour on each other colour, plus each colour on transparent | that is the full package |
| CMYK | none; the app converts and warns on each coloured PDF | a guessed CMYK value is worse than the app's conversion |
| Clear space | 0.25 | the app's default |
| Sizes | 1000, 2000 and 4000 px | the full package |
| Language | the language the person writes in, `english` or `german`. The example says `german`: change it | it sets the folder and file names |

Live text: run `grep -l '<text' *.svg`. A file with live text renders with whatever fonts this Mac has, so it can come out in the wrong typeface. Ask for an outlined version. If nobody can answer, export the other files, leave that one out, and say so first in the report. Never outline or retype it yourself.

## 3. Write the job

```bash
"$BIN" export --example > job.json
```

Keep `job.json` and `report.json` next to the output folder, not inside it, so they don't count as exported files. Edit that file instead of writing one from memory, so no field is misspelled.

- `clientName`: the brand's name; it goes into every file name.
- `output`: an absolute path to a new folder; the app creates it. A new folder keeps the report's count to this run only.
- `brandColors`: `name`, `hex`, and `cmyk` only when known (leave the key out otherwise).
- `logos[].path`: absolute paths. `combinations`: colour names from `brandColors` or the brand file; one without `background` gives transparent files.
- `formats`: any of `PNG`, `JPG`, `SVG`, `PDF`. `resolutions`: any of `1000`, `2000`, `4000`.
- `webAndSocialAssets: true` adds favicons, app icons, a manifest, profile and Open Graph images. Keep it on unless they said no.
- `lockForegroundColors`: `true` keeps a multicolour logo's own colours instead of recolouring it. Leave it `false` for one-colour logos.

## 4. Run, read, verify

```bash
"$BIN" export --config job.json > report.json; echo "exit $?"
```

1. Exit 0 means every planned file was written. 1 means the export failed or files are missing: read `errors`. 2 means the job is invalid: the message names the field.
2. `ok` is true and `writtenFiles` equals `plannedFiles`. The app adds black and white versions by itself (on each other and on transparent), so check against `plannedFiles`, not your own count.
3. `find "<output>" -type f | wc -l` is at least `writtenFiles`.
4. Look at one transparent PNG and one PDF (`sips -s format png file.pdf --out check.png` turns a PDF into an image). Check for a cropped logo, wrong colours and missing clear space.
5. Report the output folder, the file count, the combinations, every default you chose and every warning.

## Limits

macOS only, input must be SVG. For Claude Code, copy this folder into `~/.claude/skills/`; Codex and other agents can read the same file.
