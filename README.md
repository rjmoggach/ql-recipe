# QLRecipe

A native macOS **Quick Look** preview for `.recipe` files — the JSON
render-provenance sidecars written by generative-cinema pipelines. Select a
`.recipe` file in Finder, press the space bar, and see the prompt, model,
lineage, and cost laid out as a readable record instead of raw JSON.

Modeled on [QLMarkdown](https://github.com/sbarex/QLMarkdown)'s architecture,
trimmed to "Quick Look, no settings."

![style: provenance record](https://img.shields.io/badge/style-provenance%20record-blue)

## What's a `.recipe` file?

A `.recipe` is a JSON sidecar that generative-cinema render pipelines write
next to a generated asset (image, frame, plate). It's the receipt: what was
asked for, which model rendered it, what it cost, and where it came from.
Typical fields include:

- **prompt** — the text sent to the model (often nested under `input.prompt`)
- **model / fal_endpoint / request_id** — which model endpoint rendered it and
  the request that produced it
- **lineage** — an ordered trail of upstream hops (parent asset, endpoint,
  request id, result URL) when the render was built on prior generations
- **cost / cost_estimate** and **submitted_at / rendered_at** — what it cost
  and when it happened
- **status** — `saved`, `in_flight`/`submitted`, or `failed`

Any other fields the pipeline recorded are preserved and shown too — a
`.recipe` is never trimmed down to only the fields this extension knows about.

## What you see

Press space on a `.recipe` file and the preview renders:

- A **hero prompt** section — the largest, first thing on the page.
- A **status badge** next to the title — saved (green), in-flight/submitted
  (amber), or failed (red).
- **Chips** for the fields you scan first: asset, kind, candidate, model,
  version.
- Grouped metadata definition lists: **Generation** (model, endpoint, request
  ID, seed, aspect ratio, format, pipeline, provider), **Files & references**
  (result URL, identity refs, input references), **Cost & time** (cost,
  cost estimate, submitted/rendered timestamps), **Context versions**, and
  **Other fields** (anything not otherwise placed).
- A numbered **lineage trail** — each hop's parent, endpoint, request ID, and
  result URL, oldest first — when the recipe records one.
- A **raw-text fallback**: if the file isn't valid JSON or isn't a JSON
  object, the preview shows an error banner plus the raw file contents rather
  than a blank pane. A `.recipe` sidecar always previews as *something*.

## Install

**From a release:** download `QLRecipe.zip` from the
[Releases](https://github.com/rjmoggach/ql-recipe/releases) page, unzip it,
drag `QLRecipe.app` to `/Applications`, and launch it once so macOS registers
the Quick Look extension. Then select any `.recipe` file in Finder and press
the space bar.

The app is ad-hoc signed (not notarized), so on first launch macOS Gatekeeper
may warn; right-click the app → **Open** to approve it, or run
`xattr -dr com.apple.quarantine /Applications/QLRecipe.app`.

**Or build and install from source** (see below), then:

```sh
./install.sh   # copies the built app to /Applications and registers it
```

**Manual install**, if you'd rather not use the script:

```sh
cp -R dist/QLRecipe.app /Applications/
qlmanage -r
```

## Build from source

Requires the Xcode toolchain (Swift + macOS SDK).

```sh
swift test          # run the RecipeKit unit tests
./build_manual.sh   # assembles + ad-hoc-signs the app with swiftc directly
./install.sh        # installs and registers it
```

`build_manual.sh` builds the three bundles (framework, app, Quick Look appex)
and ad-hoc code-signs them without needing a full `xcodebuild` invocation —
handy when the Xcode command-line tools are out of sync with `Xcode.app`.

An [XcodeGen](https://github.com/yonaskolb/XcodeGen) project is also provided:

```sh
xcodegen generate
xcodebuild -scheme QLRecipe -configuration Release build
```

(Use this once `xcodebuild` is healthy; run `sudo xcodebuild -runFirstLaunch`
if it complains about a plugin/framework version mismatch.)

## Project layout

```
Sources/
  RecipeKit/              Parser + HTML/CSS renderer (shared, unit-tested)
    RecipeModel.swift       parsed Recipe + typed field accessors
    RecipeParser.swift      JSON -> Recipe, with a raw-text fallback path
    RecipeRenderer.swift    Recipe -> preview HTML (hero, chips, dl groups, lineage)
    RecipeCSS.swift         preview stylesheet
    Resources/
      sample.recipe          demo provenance sidecar
  QLRecipe/               Container app (SwiftUI): launch-once registration host
  QLRecipeExtension/      Quick Look Preview extension (QLPreviewingController)
Tests/RecipeKitTests/     XCTest parser + renderer tests
docs/superpowers/         Design spec
```

## Identifiers

- App: `tv.dashing.QLRecipe`
- Extension: `tv.dashing.QLRecipe.extension`
- Exported UTI: `tv.dashing.recipe` (conforms to `public.json`, `public.plain-text`)

## Uninstall

```sh
rm -rf /Applications/QLRecipe.app
qlmanage -r
```

## Notes

- Signed ad-hoc for local use. It is not notarized, so distributing it to
  other Macs would trip Gatekeeper; for personal use on this machine it runs
  fine.
- `qlmanage -o <dir>` (offline render) crashes inside Apple's
  ExtensionFoundation on current macOS — that is an Apple-tooling bug,
  unrelated to this extension. The live Finder / `qlmanage -p` path works.

## License

MIT — see [LICENSE](LICENSE).

This is an unofficial, community project.
