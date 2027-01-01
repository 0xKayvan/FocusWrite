#if os(macOS)
import AppKit

typealias EditorFont = NSFont
typealias EditorColor = NSColor
#else
import UIKit

typealias EditorFont = UIFont
typealias EditorColor = UIColor
#endif
