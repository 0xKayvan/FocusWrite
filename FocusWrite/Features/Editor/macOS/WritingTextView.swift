#if os(macOS)
import AppKit
import SwiftUI
import UniformTypeIdentifiers

final class WritingTextView: NSTextView {
    private let noteUndoManager = UndoManager()
    var palette = EditorTheme.system.palette
    var slashMenu: SlashCommandMenu?
    var followLink: ((MarkdownLink) -> Void)?
    var onShortcut: ((WritingShortcut) -> Bool)?

    override var undoManager: UndoManager? { noteUndoManager }

    @objc func undo(_ sender: Any?) {
        breakUndoCoalescing()
        noteUndoManager.undo()
    }

    @objc func redo(_ sender: Any?) {
        breakUndoCoalescing()
        noteUndoManager.redo()
    }

    override func viewDidEndLiveResize() {
        // AppKit scrolls to its own idea of the reading position here. `WritingScrollView` has already kept the right one.
        let origin = enclosingScrollView?.contentView.bounds.origin
        super.viewDidEndLiveResize()
        guard let scrollView = enclosingScrollView, let origin, scrollView.contentView.bounds.origin != origin else { return }
        scrollView.contentView.scroll(to: origin)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.firstResponder === self, handleUndoShortcut(event) || handleWritingShortcut(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if !handleUndoShortcut(event), !handleWritingShortcut(event) { super.keyDown(with: event) }
    }

    private func handleWritingShortcut(_ event: NSEvent) -> Bool {
        guard let characters = event.charactersIgnoringModifiers, characters.count == 1 else { return false }
        let modifiers = shortcutModifiers(event.modifierFlags)
        let key = characters == "\u{19}" ? "\t" : characters.lowercased()
        guard let binding = WritingShortcut.bindings.first(where: { String($0.key.character) == key && $0.modifiers == modifiers }) else {
            return false
        }
        return onShortcut?(binding.action) ?? false
    }

    private func handleUndoShortcut(_ event: NSEvent) -> Bool {
        guard isEditable else { return false }
        let modifiers = shortcutModifiers(event.modifierFlags)
        let keys = [event.charactersIgnoringModifiers?.lowercased(), event.characters?.lowercased()]
        let undoShortcut = KeyboardShortcut.noteUndo
        let redoShortcut = KeyboardShortcut.noteRedo
        if modifiers == undoShortcut.modifiers, keys.contains(String(undoShortcut.key.character)) {
            undo(nil)
        } else if modifiers == redoShortcut.modifiers, keys.contains(String(redoShortcut.key.character)) {
            redo(nil)
        } else {
            return false
        }
        return true
    }

    private func shortcutModifiers(_ flags: NSEvent.ModifierFlags) -> EventModifiers {
        var modifiers: EventModifiers = []
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        return modifiers
    }

    override func doCommand(by selector: Selector) {
        if let slashMenu, slashMenu.query != nil {
            switch selector {
            case #selector(moveUp(_:)):
                slashMenu.moveSelection(by: -1)
                return
            case #selector(moveDown(_:)):
                slashMenu.moveSelection(by: 1)
                return
            case #selector(insertNewline(_:)), #selector(insertTab(_:)):
                if slashMenu.chooseSelected() { return }
            case #selector(cancelOperation(_:)):
                slashMenu.dismiss()
                return
            default:
                break
            }
        }
        super.doCommand(by: selector)
    }

    override func moveToRightEndOfLine(_ sender: Any?) {
        let selection = selectedRange()
        guard selection.length == 0, selection.location != NSNotFound, !hasMarkedText() else {
            super.moveToRightEndOfLine(sender)
            return
        }
        var lineEnd = selection.location
        (string as NSString).getLineStart(nil, end: nil, contentsEnd: &lineEnd, for: selection)
        super.moveToRightEndOfLine(sender)
        if selectedRange().location > lineEnd {
            // TextKit can skip concealed Markdown at the next line's start when choosing an insertion point.
            let end = NSRange(location: lineEnd, length: 0)
            setSelectedRange(end)
            scrollRangeToVisible(end)
        }
    }

    override func insertNewline(_ sender: Any?) {
        if !hasMarkedText(), selectedRanges.count == 1,
           let edit = (layoutManager as? MarkdownLayoutManager)?.returnEdit(at: selectedRange()) {
            insertText(edit.replacement, replacementRange: edit.range)
        } else {
            super.insertNewline(sender)
        }
    }

    override func insertText(_ text: Any, replacementRange: NSRange) {
        let range = replacementRange.location == NSNotFound ? selectedRange() : replacementRange
        if text as? String == "`", !hasMarkedText(), selectedRanges.count == 1,
           let edit = (layoutManager as? MarkdownLayoutManager)?.fenceInsertion(at: range) {
            super.insertText(edit.text, replacementRange: range)
            if selectedRange().location == range.location + edit.text.utf16.count {
                setSelectedRange(edit.caret)
            }
        } else {
            super.insertText(text, replacementRange: replacementRange)
        }
    }

    func insert(_ command: SlashCommand, replacing range: NSRange) {
        guard NSMaxRange(range) <= string.utf16.count else { return }
        let snippet = command.snippet
        insertText(snippet.text, replacementRange: range)
        setSelectedRange(NSRange(location: range.location + snippet.selection.location, length: snippet.selection.length))
        window?.makeFirstResponder(self)
    }

    override var acceptableDragTypes: [NSPasteboard.PasteboardType] {
        super.acceptableDragTypes + [.fileURL, .png, .tiff] +
            NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let operation = super.draggingEntered(sender)
        return acceptsImageDrop(sender.draggingPasteboard) ? .copy : operation
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let operation = super.draggingUpdated(sender)
        return acceptsImageDrop(sender.draggingPasteboard) ? .copy : operation
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        acceptsImageDrop(sender.draggingPasteboard) || super.prepareForDragOperation(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let clipboard = sender.draggingPasteboard
        guard acceptsImageDrop(clipboard), let layout = layoutManager as? MarkdownLayoutManager else {
            return super.performDragOperation(sender)
        }
        let point = convert(sender.draggingLocation, from: nil)
        let range = NSRange(location: characterIndexForInsertion(at: point), length: 0)
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: [UTType.image.identifier]
        ]
        let files = clipboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        let markdown = files.compactMap { try? layout.images.importImage(from: $0) }
        if !markdown.isEmpty {
            insertText(markdown.joined(separator: "\n") + "\n", replacementRange: range)
            return true
        }
        if let png = imageData(from: clipboard), let markdown = try? layout.images.savePNG(png) {
            insertText(markdown + "\n", replacementRange: range)
            return true
        }
        let promises = imagePromises(on: clipboard)
        guard !promises.isEmpty else { return false }
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            return false
        }
        setSelectedRange(range)
        for promise in promises {
            promise.receivePromisedFiles(atDestination: directory, options: [:], operationQueue: .main) { [weak self] url, error in
                MainActor.assumeIsolated {
                    guard error == nil else { return }
                    defer { try? FileManager.default.removeItem(at: url) }
                    guard let self, self.window != nil,
                          let markdown = try? layout.images.importImage(from: url) else { return }
                    self.insertText(markdown + "\n", replacementRange: self.selectedRange())
                }
            }
        }
        return true
    }

    private func acceptsImageDrop(_ clipboard: NSPasteboard) -> Bool {
        guard isEditable else { return false }
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: [UTType.image.identifier]
        ]
        return clipboard.canReadObject(forClasses: [NSURL.self], options: options) ||
            clipboard.availableType(from: [.png, .tiff]) != nil || !imagePromises(on: clipboard).isEmpty
    }

    private func imagePromises(on clipboard: NSPasteboard) -> [NSFilePromiseReceiver] {
        let promises = clipboard.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil) as? [NSFilePromiseReceiver] ?? []
        return promises.filter { promise in
            promise.fileTypes.contains { UTType($0)?.conforms(to: .image) == true }
        }
    }

    private func imageData(from clipboard: NSPasteboard) -> Data? {
        guard let image = NSImage(pasteboard: clipboard), let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let menu = super.menu(for: event) else { return nil }
        addContextMenuIcons(to: menu)
        return menu
    }

    private static let contextMenuSymbols: [String: String] = [
        "undo:": "undo-2",
        "redo:": "redo-2",
        "cut:": "scissors",
        "copy:": "copy",
        "paste:": "clipboard",
        "pasteAsPlainText:": "clipboard-list",
        "selectAll:": "scan",
        "orderFrontFontPanel:": "type",
        "orderFrontColorPanel:": "palette",
        "showGuessPanel:": "whole-word",
        "checkSpelling:": "circle-check",
        "toggleContinuousSpellChecking:": "text-cursor",
        "toggleGrammarChecking:": "file-search",
        "toggleAutomaticSpellingCorrection:": "spell-check",
        "replaceQuotesInSelection:": "quote",
        "replaceDashesInSelection:": "minus",
        "replaceTextInSelection:": "arrow-left-right",
        "orderFrontSubstitutionsPanel:": "list-tree",
        "toggleSmartInsertDelete:": "clipboard-list",
        "toggleAutomaticQuoteSubstitution:": "quote",
        "toggleAutomaticDashSubstitution:": "minus",
        "toggleAutomaticLinkDetection:": "link",
        "toggleAutomaticDataDetection:": "scan-eye",
        "toggleAutomaticTextReplacement:": "arrow-left-right",
        "uppercaseWord:": "case-upper",
        "lowercaseWord:": "case-lower",
        "capitalizeWord:": "type",
        "startSpeaking:": "volume-2",
        "stopSpeaking:": "volume-x"
    ]

    private func addContextMenuIcons(to menu: NSMenu) {
        for item in menu.items {
            if let action = item.action {
                let name = NSStringFromSelector(action)
                let symbol = name == "changeLayoutOrientation:"
                    ? (item.tag == NSLayoutManager.TextLayoutOrientation.vertical.rawValue ? "move-vertical" : "move-horizontal")
                    : Self.contextMenuSymbols[name]
                if let symbol { item.image = Lucide.nativeImage(symbol) }
            }
            if let submenu = item.submenu { addContextMenuIcons(to: submenu) }
        }
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command), let layout = layoutManager as? MarkdownLayoutManager {
            let position = characterIndexForInsertion(at: convert(event.locationInWindow, from: nil))
            if let link = layout.link(at: position), let followLink {
                followLink(link)
                return
            }
        }
        super.mouseDown(with: event)
    }

    override func paste(_ sender: Any?) {
        let clipboard = NSPasteboard.general
        if clipboard.string(forType: .string) == nil,
           let layout = layoutManager as? MarkdownLayoutManager,
           let png = imageData(from: clipboard),
           let markdown = try? layout.images.savePNG(png) {
            insertText(markdown + "\n", replacementRange: selectedRange())
        } else {
            super.paste(sender)
        }
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(undo(_:)) { return isEditable && noteUndoManager.canUndo }
        if item.action == #selector(redo(_:)) { return isEditable && noteUndoManager.canRedo }
        if item.action == #selector(paste(_:)), isEditable,
           NSPasteboard.general.canReadObject(forClasses: [NSImage.self], options: nil) {
            return true
        }
        return super.validateUserInterfaceItem(item)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isEditable, string.isEmpty, let font else { return }

        let direction = (typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.baseWritingDirection ?? .leftToRight
        let area = CGRect(origin: textContainerOrigin, size: CGSize(width: textContainer?.size.width ?? bounds.width, height: bounds.height))
        ("Start writing in Markdown…" as NSString).draw(in: area, withAttributes: [
            .font: font, .foregroundColor: palette.secondaryColor,
            .paragraphStyle: MarkdownLayoutManager.paragraphStyle(direction: direction)
        ])
    }
}
#endif
