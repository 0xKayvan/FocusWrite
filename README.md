<p align="center">
  <img src="FocusWrite/Resources/Assets.xcassets/AppIcon.appiconset/mac-256@1x.png" width="144" height="144" alt="FocusWrite app icon">
</p>

<h1 align="center">FocusWrite</h1>

<p align="center">A distraction-free note-taking app for macOS, iOS, and iPadOS, with support for Markdown formatting.</p>

<p align="center">
  <a href="#install-on-macos">Install</a> ·
  <a href="#writing-workspace">Workspace</a> ·
  <a href="#markdown-guide">Markdown guide</a> ·
  <a href="#build-from-source">Build from source</a>
</p>

## Install on macOS

The [FocusWrite tap](https://github.com/0xKayvan/homebrew-focuswrite) installs the universal app for Apple silicon and Intel Macs running macOS 15 or later.

```sh
brew tap 0xKayvan/focuswrite
brew trust --cask 0xKayvan/focuswrite/focuswrite
brew install --cask 0xKayvan/focuswrite/focuswrite
```

`brew trust` is required on Homebrew versions that enforce tap trust. The app is currently distributed without Apple notarization. If macOS blocks the first launch, follow [Apple’s instructions to open the app](https://support.apple.com/en-us/102445).

## Writing workspace

### Focus and layout

Use the toolbar to toggle the Library, Notes, and Table of Contents sidebars and choose a narrow, medium, or wide writing area. The two focus modes work independently.

- **Paragraph Focus** dims the other paragraphs.
- **Typewriter Mode** centers the current visual line, including soft-wrapped lines.

The table of contents lists the current note’s headings on the right, with indentation for deeper levels. Select a heading to jump to it. Chevron buttons in the table of contents show or hide subheadings, and chevron buttons in the editor gutter fold or expand the text.

### Notes and organization

Organize notes in nested folders and add tags such as `#writing/drafts`. Switch the Notes sidebar to a title-only compact list, or sort by title, creation date, or last edit.

Choose **Daily Notes** in the Library sidebar to see one note per day, newest first and grouped by month. The calendar button creates today’s note, or opens it if you already have one. On macOS, press Shift–Command–D to do the same from anywhere in the app, or choose **Today’s Note** from the menu bar icon to write in a mini editor. Daily notes also appear in All Notes, marked with a calendar icon, and you can rename, tag, and move them like any other note. Renaming one doesn’t change its day, which then appears before the title in the header when there’s room and always shows at the bottom of the editor. Click it at the bottom, or right-click the note and choose **Change Date…**, to move the note to another day. New daily notes use your system’s date format as their title. Pick another format under Settings → Writing.

Notes autosave as individual UTF-8 Markdown files in the app’s local Application Support folder. On macOS, they are in `~/Library/Application Support/FocusWrite/Notes/`. Notes and writing preferences are local to each device.

### Themes, fonts, and text direction

Open Settings from the bottom of the Library sidebar, or press Command-comma on macOS. Choose a theme and set separate font families, sizes, and available weights for body text, headings, and code blocks.

Under Settings → Writing, Text Direction can follow each paragraph automatically or use an explicit left-to-right or right-to-left direction. Code blocks use left-to-right layout. FocusWrite bundles Kawkab Mono for Persian writing. System Monospace uses it in paragraphs containing Arabic-script text, and it can also be selected under Fonts.

### Markdown and text files on macOS

Right-click a `.md` or `.txt` file in Finder and choose **Open With → FocusWrite** to edit it in a mini editor. To always use FocusWrite, choose **Get Info**, pick it under **Open with**, and click **Change All**. Edits save back to the file, which keeps its place, text encoding, and line endings, and isn’t added to your notes. Images you paste or drop go into an `Attachments` folder next to the file.

Select a Markdown file in Finder and press Space to preview it with your FocusWrite theme and fonts. Open FocusWrite once after installing to turn this on. If you still see the standard preview, run `killall Finder QuickLookUIService` in Terminal to restart Finder, then check that FocusWrite is on under the Quick Look extensions in System Settings. Previews work offline, so images from the web aren’t loaded. macOS always uses its own preview for `.txt` files.

### Mini editors and menu bar on macOS

Right-click a note and choose **Mini Editor** to open it in a small window. Mini editors autosave to the same note library. While FocusWrite is running, Control–Option–Command–F opens the main window and Control–Option–Command–N creates a mini note. Change either combination in Settings → Shortcuts.

The FocusWrite menu bar icon opens the main window, creates a mini note, opens today’s note, and opens Settings. In Settings → General, you can hide the Dock or menu bar icon independently and enable Launch at Login. If macOS requests approval, use the Login Items panel in System Settings. Reopening FocusWrite from Finder brings back the main window when both icons are hidden.

## Markdown guide

Markdown renders directly in the editor. Move the cursor into an element to reveal its source marks. Heading levels appear in the editor gutter. Type `/` at the start of a line to insert a Markdown element. Keep typing to filter the commands, then tap a result or use the arrow keys and Return.

### Lists, quotes, and callouts

The live preview supports nested lists and checklists, pipe tables, images, automatic and reference links, footnotes, and syntax highlighting in tagged code fences.

Consecutive `>` lines form a single quote. Start the first line with `> [!TIP]` or another callout tag to add a tinted background and a title. Text after the tag becomes the title. FocusWrite supports `NOTE`, `TIP`, `IMPORTANT`, `WARNING`, and `CAUTION`. Press Return to continue a quote, or use `/callout` to insert a template.

```markdown
> [!TIP] A writing tip
> Keep related lines in the same callout.
```

Use `>>` for nested quotes, `> - Item` for a list inside a quote or callout, and indent a code block with four spaces after a blank line. Use `==highlights==`, `x^2^`, and `H~2~O` for highlighting, superscript, and subscript in prose. To write a definition list, put a term on its own line followed by a line starting with `: `.

### Links, images, and metadata

Use `[Project](Project.md)` to open a local note by title or filename. Use `[Details](#details)` to jump to a heading within the current note, or add `#details` to a note link. Open links through the same controls used for web links.

A YAML block between `---` lines at the start of a note displays as a metadata panel. Its `title` field supplies the note title in the sidebar. Put a `<summary>Label</summary>` on the line after `<details>` and close the block with `</details>`. The gutter chevron toggles its contents. Write `<details open>` to start it expanded.

Drag an image into the editor or paste a screenshot to save a local attachment. You can also use `![alt text](path-or-URL)` to reference an image. Relative paths start in the Notes folder. Command-click a link on macOS, or use Open Link in the iPhone or iPad text menu.

### Code, diagrams, and math

The language label is right-aligned in the code block preview. While you edit, the language returns to the opening fence and both fence marks appear on the tinted background.

Mermaid fences render offline, with the source available when you move the caret into the block. The app bundles Mermaid 13.0.0 and js-yaml 5.6.1. Their licenses and Mermaid’s third-party notices are included with the app resources.

Use `$…$` for inline math and `$$…$$` for display math. The editor typesets common TeX notation including fractions, roots, Greek letters, and superscripts and subscripts.

## Build from source

Open [FocusWrite.xcodeproj](FocusWrite.xcodeproj), select the **FocusWrite** scheme and a Mac, iPhone, or iPad destination, then run. FocusWrite targets macOS 15, iOS 18, and iPadOS 18 or later. Running on a physical iPhone or iPad requires selecting your development team in Xcode.

The one app target shares its SwiftUI screens, storage, settings, and Markdown rendering. The macOS app embeds **FocusWritePreview**, a Quick Look extension that reuses the same renderer. The AppKit and UIKit text views expose the selection and wrapped caret line for the writing modes.

## License

Copyright © 2026 Kayvan. FocusWrite is licensed under the GNU Affero General Public License, version 3 only (`AGPL-3.0-only`). See [LICENSE](LICENSE) for the full text.

Bundled fonts and libraries retain their respective licenses and notices, included in [Fonts](FocusWrite/Resources/Fonts) and [MarkdownResources](FocusWrite/Resources/MarkdownResources).
