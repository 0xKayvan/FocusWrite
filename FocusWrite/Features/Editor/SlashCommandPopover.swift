import SwiftUI

struct SlashCommandPopover: View {
    let menu: SlashCommandMenu
    let palette: EditorPalette

    var body: some View {
        GeometryReader { geometry in
            let commands = menu.matches
            let width = min(236, max(1, geometry.size.width - 14))
            let height = CGFloat(max(1, min(6, commands.count))) * 34 + 10
            let x = min(max(7, menu.anchor.minX), max(7, geometry.size.width - width - 7))
            let below = menu.anchor.maxY + 6
            let y = below + height <= geometry.size.height
                ? below
                : max(6, menu.anchor.minY - height - 6)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        if commands.isEmpty {
                            Text("No matching commands")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.secondary)
                                .frame(height: 34)
                        }
                        ForEach(Array(commands.enumerated()), id: \.element) { index, command in
                            let selected = index == menu.selectedIndex
                            Button {
                                menu.choose(command)
                            } label: {
                                Lucide.label(command.rawValue, command.symbol)
                                    .font(.system(size: 13, weight: selected ? .medium : .regular))
                                    .foregroundStyle(selected ? palette.accent : palette.ink)
                                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                                    .padding(.leading, 7)
                                    .background(
                                        selected ? palette.selected : .clear,
                                        in: RoundedRectangle(cornerRadius: 9)
                                    )
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .id(command)
                        }
                    }
                    .padding(5)
                }
                .scrollIndicators(.hidden)
                .onChange(of: menu.selectedIndex) { _, index in
                    if commands.indices.contains(index) { proxy.scrollTo(commands[index]) }
                }
            }
            .frame(width: width, height: height)
            .floatingSurface(palette)
            .position(x: x + width / 2, y: y + height / 2)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Markdown commands")
        }
    }
}
