# Logo Exporter Pro Max

A Mac app that turns a logo's SVG files into the whole package you hand over: every colour combination, with and without clear space, as PNG, JPG, SVG and print-ready CMYK PDF, plus favicons and social images.

![Logo Exporter Pro Max with the Fidelity Studio horizontal logo, vertical logo and icon loaded](docs/screenshot.png)

The logo in the screenshots is ours, [Fidelity Studio](https://www.fidelitystudio.ch). It is not part of the MIT licence.

## What it does

You drop in up to three SVGs (horizontal logo, vertical logo, icon), add the brand colours and pick which colour goes on which background. The app then writes a folder with one file per logo, colour combination, size and format, named so you can find them again:

```text
sample_studio_horizontal_logo_ink_on_cream_clearspace_2000px_rgb.png
sample_studio_horizontal_logo_ink_on_cream_clearspace_cmyk.pdf
```

- **Formats**: PNG and JPG at 1000, 2000 or 4000 px on the longest side, SVG, and PDF in CMYK for print.
- **Exact print colours**: give a colour its CMYK value and the PDF uses exactly that value. Pure black becomes black ink only.
- **Clear space**: set it as a share of the logo height. Every raster file is a whole number of pixels with the same space on each side.
- **Colours from the file or your own**: the logo is recoloured for each combination, or keeps its own colours if you tick that box.
- **Web and social pack**: favicons (SVG that follows dark mode, PNG and ICO), Apple touch and Android icons, a web manifest with the HTML to paste, Open Graph images, profile pictures and Facebook and LinkedIn covers.
- **Folder names in English or German.**
- **Command line**: the same export runs without the window, from a JSON job file.

## Install

You need macOS 15.4 or later and Xcode 16 or later to build it. The app uses two free tools for the exports Apple's frameworks can't do:

```bash
brew install --cask inkscape   # PDF, EPS and some PNG exports
brew install ghostscript       # CMYK conversion for the print PDFs
```

Without Inkscape the app still opens and makes SVGs, but PDF and some PNG exports fail. It tells you so in the export log.

Then build it:

```bash
git clone https://github.com/markussmueller/logo-exporter-pro-max.git
cd logo-exporter-pro-max
open LogoExporterProMax.xcodeproj
```

Press Run in Xcode. The project signs the app to run on your own Mac, so you don't need an Apple developer account. To keep a copy, use Product › Archive or copy `LogoExporterProMax.app` from the build folder into Applications.

## Use

1. **Logos**: drop your SVGs onto Horizontal, Vertical and Icon. One is enough.
2. **Colours**: add the brand colours (hex, and CMYK if you want exact print colours), then click a tile in the grid for each combination you need. A combination without a background gives transparent files.
3. **Clear space**: pick how much space goes around the logo.
4. **Export**: choose formats, sizes, the web and social pack and the folder language, then press Export.

Outline any text in your logo before you export the SVG (in Illustrator: Type › Create Outlines). The app warns you when a file still has live text, since a PDF then depends on fonts the printer may not have.

### Brand file

Instead of typing the colours you can load a brand file: JSON with a list of design tokens. Colours become brand colours (with their CMYK value if they have one), and a number token whose key contains `clear-space-ratio` sets the clear space.

```json
{
  "system": { "name": "Sample Studio" },
  "tokens": [
    { "key": "color.ink", "type": "color", "label": "Ink", "displayOrder": 0,
      "value": { "hex": "#1B1B1F", "cmyk": { "c": 0, "m": 0, "y": 0, "k": 95 } } },
    { "key": "color.cream", "type": "color", "label": "Cream", "displayOrder": 1,
      "value": { "hex": "#F2EFE6" } },
    { "key": "space.logo-clear-space-ratio", "type": "number", "value": 0.25 }
  ]
}
```

The same object inside a `"result"` key works too.

In a command-line job file, name it with the key `"brandFile"`: `"brandFile": "/path/to/brand.json"`.

### Command line

```bash
APP=/Applications/LogoExporterProMax.app/Contents/MacOS/LogoExporterProMax
$APP export --example > job.json   # an example job to edit
$APP export --config job.json      # run it, prints a JSON report
$APP brand-file brand.json         # show what a brand file holds
```

The exit code is 0 when every file was written, 1 when the export failed or files are missing, and 2 when the job file is invalid.

## For agents

`skills/logo-exporter-pro-max/SKILL.md` teaches a coding agent to run the export from the command line: it finds the app, asks for the brand colours and logo files it must not guess, writes the job file and checks the report. Claude Code picks it up from your skills folder; Codex and other agents can read the same file.

```bash
cp -R skills/logo-exporter-pro-max ~/.claude/skills/
```

## Limits

- Mac only, and you build it yourself: there is no signed download.
- The input has to be SVG. For the cleanest results use outlined paths and no embedded images.
- PDF and some PNG exports need Inkscape, and CMYK PDFs need Ghostscript, as above.

## Tests

```bash
xcodebuild test -project LogoExporterProMax.xcodeproj -scheme LogoExporterProMax \
  -destination 'platform=macOS' -only-testing:LogoExporterProMaxTests
```

The sample logos in `Fixtures/` are made up for the tests. Tests that need Inkscape pass without doing anything when it isn't installed.

## Problems and ideas

Open an issue on GitHub with what you did, what you expected and, if you can, the SVG and the export log (Copy Log in the export window).

## Licence

MIT, see [LICENSE](LICENSE). The MIT licence covers the code and the sample files. The Fidelity Studio logo shown in the screenshots belongs to Fidelity Studio and is not licensed for reuse. Inkscape and Ghostscript are separate programs under their own licences and are not part of this repository.
