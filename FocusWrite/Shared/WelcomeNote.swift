import Foundation

enum WelcomeNote {
    static let id = UUID(uuidString: "691B465F-2C72-4561-8C36-EAEE6AA86013")!

    static let text = #"""
    # Welcome to FocusWrite

    FocusWrite is a distraction-free note-taking app. This is a regular note, so feel free to edit it, tag it, or delete it. Your changes autosave as you write.

    ## Make room to write

    - Hide the **Library**, **Notes**, or **Table of Contents** and pick a narrow, medium, or wide writing area.
    - Turn on **Paragraph Focus** to dim other paragraphs and **Typewriter Mode** to keep your current line centered. You can use either or both.
    - Choose a theme and set separate fonts for text, headings, and code in **Settings**.
    - Set the text direction in **Settings → Writing**. FocusWrite includes Kawkab Mono for Persian writing.
    - Use the **Table of Contents** to jump to a heading. Use the chevron in the editor gutter to fold its section.

    ## Keep track of your notes

    Create nested folders in the Library and add tags like `#writing/drafts`. Use the search button to find notes. In the Notes sidebar, you can sort notes or switch to a compact list. Drag in an image or paste a screenshot to attach it.

    On Mac, double-click a note to open it in a **Mini Editor**. You can also create a mini note from the FocusWrite menu bar icon. Find the keyboard shortcuts in **Settings → Shortcuts**.

    > [!TIP] Try editing this callout
    > Move your cursor into a formatted element to reveal its Markdown.
    > Type `/` at the start of a line to find a template.

    ## Markdown cheat sheet

    ### Text and links

    | To write | Type |
    | --- | --- |
    | Heading or subheading | `# Title` or `## Section` |
    | Bold, italic, or strikethrough | `**bold**`, `*italic*`, or `~~crossed out~~` |
    | Inline code | Surround the text with single backticks |
    | Highlight | `==highlight==` |
    | Subscript or superscript | `H~2~O` or `x^2^` |
    | Web link | `[Label](https://example.com)` |
    | Link to a note | `[Label](Another%20Note.md)` |
    | Jump to a heading here | `[Text and links](#text-and-links)` |
    | Image | `![Description](Attachments/image.png)` |
    | Divider | `---` on a line of its own |

    ### Lists and checkboxes

    - Start a bullet with `-` and a space.
      - Indent for a nested item.

    1. Start a numbered list with `1.` and a space.
    2. Add another item with `2.`.

    - [x] A checked item starts with `- [x]`.
    - [ ] An unchecked item starts with `- [ ]`.

    ### Quotes and code

    Start each line of a quote with `>`. Add `[!TIP]`, `[!NOTE]`, `[!IMPORTANT]`, `[!WARNING]`, or `[!CAUTION]` after the first `>` to turn it into a callout.

    Fence code with three backticks on their own lines. Add the language after the opening fence for syntax highlighting.

    ```swift
    let note = "Ideas worth keeping"
    print(note)
    ```

    ### Tables, math, and diagrams

    Make a table with pipes between columns and a row of dashes under the header. Move the cursor into the table above to see its source.

    Use `$…$` for inline math such as $x^2$ and `$$…$$` on separate lines for a display equation.

    Give a code fence the `mermaid` language to render a diagram.

    ```mermaid
    flowchart LR
        Idea --> Draft --> Note
    ```

    ### More to try

    - Add a footnote reference with `[^1]` and define it on a separate line with `[^1]: Footnote text`.
    - Put a term on its own line followed by `: Definition` for a definition list.
    - Use `/details` for a collapsible section and `/metadata` for YAML at the top of a note.

    See the [FocusWrite README](https://github.com/0xKayvan/FocusWrite) for more examples.
    """#
}
