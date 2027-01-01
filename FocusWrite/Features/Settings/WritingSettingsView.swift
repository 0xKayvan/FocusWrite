import SwiftUI

struct WritingSettingsView: View {
    @Bindable var preferences: EditorPreferences

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Width").accessibilityHidden(true)
            Picker("Width", selection: $preferences.width) {
                ForEach(WritingWidth.allCases) { width in
                    Text(width.rawValue).tag(width)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            Divider().padding(.vertical, 4)

            Picker("Text Direction", selection: $preferences.writingDirection) {
                ForEach(WritingDirection.allCases) { direction in
                    Text(direction.rawValue).tag(direction)
                }
            }

            Divider().padding(.vertical, 4)

            Picker("Daily Note Title", selection: $preferences.dailyNoteDateFormat) {
                ForEach(DailyNoteDateFormat.allCases) { format in
                    Text(format.example()).tag(format)
                }
            }
        }
    }
}
