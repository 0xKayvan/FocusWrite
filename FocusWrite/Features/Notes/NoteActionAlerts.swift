import SwiftUI

extension View {
    /// Asks before notes are deleted, and reports what went wrong with an action.
    func noteActionAlerts(_ actions: NoteActions) -> some View {
        modifier(NoteActionAlerts(actions: actions))
    }
}

private struct NoteActionAlerts: ViewModifier {
    let actions: NoteActions

    func body(content: Content) -> some View {
        content
            .alert((actions.removal?.title ?? "Delete Note") + "?", isPresented: Binding(
                get: { actions.removal != nil },
                set: { if !$0 { actions.removal = nil } }
            ), presenting: actions.removal) { removal in
                Button(removal.title, role: .destructive) { actions.confirm(removal) }
                Button("Cancel", role: .cancel) {}
            } message: { removal in
                Text(removal.message)
            }
            .alert("Couldn’t Update Note", isPresented: Binding(
                get: { actions.error != nil },
                set: { if !$0 { actions.error = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(actions.error ?? "")
            }
    }
}
