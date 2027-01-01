enum TagIconSuggestions {
    static func icon(for tag: NoteTag) -> String {
        iconsByName[tag.name.lowercased()] ?? Lucide.defaultTagIcon
    }

    private static let iconsByName: [String: String] = {
        let matches: [(icon: String, names: [String])] = [
            // Work & projects
            ("briefcase-business", ["work", "office"]),
            ("folder-kanban", ["projects", "project"]),
            ("presentation", ["meetings", "meeting", "standup"]),
            ("handshake", ["clients", "client", "customers", "customer"]),
            ("users-round", ["team", "colleagues"]),
            ("route", ["planning", "roadmap"]),
            ("signpost", ["decisions", "decision"]),
            ("message-square-text", ["feedback", "critique"]),
            ("timer", ["deadlines", "deadline"]),

            // Writing & learning
            ("lightbulb", ["ideas", "idea", "brainstorm"]),
            ("file-pen-line", ["drafts", "draft"]),
            ("notebook-pen", ["writing", "essays"]),
            ("search", ["research", "investigation"]),
            ("library-big", ["reference", "resources"]),
            ("book-open", ["reading", "book", "books"]),
            ("graduation-cap", ["learning", "study", "courses"]),
            ("quote", ["quotes", "quote"]),
            ("circle-question-mark", ["questions", "question"]),
            ("book-heart", ["journal", "diary"]),

            // Tasks & status
            ("inbox", ["inbox", "capture"]),
            ("list-todo", ["todo", "to-do", "tasks", "task"]),
            ("loader-circle", ["in-progress", "wip"]),
            ("hourglass", ["waiting", "pending"]),
            ("circle-check", ["done", "completed"]),
            ("ban", ["blocked", "blocker"]),
            ("clipboard-check", ["review", "to-review"]),
            ("flag", ["important", "priority", "urgent"]),
            ("star", ["favorites", "favourites", "starred"]),

            // Personal & daily life
            ("user-round", ["personal"]),
            ("house", ["home", "household"]),
            ("heart-handshake", ["family"]),
            ("heart-pulse", ["health", "wellness"]),
            ("dumbbell", ["fitness", "workout", "exercise"]),
            ("wallet", ["finance", "budget", "expenses"]),
            ("shopping-cart", ["shopping", "groceries"]),
            ("cooking-pot", ["food", "recipe", "recipes", "cooking"]),
            ("plane", ["travel", "trip", "trips"]),
            ("map-pin", ["places", "locations"]),

            // Technology & media
            ("code-xml", ["code", "programming", "development"]),
            ("bug", ["bugs", "bug"]),
            ("palette", ["design", "ui", "ux"]),
            ("package", ["product", "features"]),
            ("file-text", ["docs", "documentation"]),
            ("globe", ["web", "websites"]),
            ("sparkles", ["ai", "llm"]),
            ("camera", ["photos", "photography"]),
            ("headphones", ["music", "songs", "albums"]),
            ("mic", ["podcasts", "podcast"]),
            ("video", ["video", "videos", "film"]),

            // Time & routines
            ("calendar-days", ["daily", "daily-notes"]),
            ("calendar-range", ["weekly", "weekly-review"]),
            ("repeat-2", ["habits", "habit", "routines"]),
            ("bell-ring", ["reminders", "reminder"]),
            ("calendar", ["events", "event"]),
            ("target", ["goals", "goal", "objectives"]),
        ]
        return Dictionary(uniqueKeysWithValues: matches.flatMap { icon, names in
            names.map { ($0, icon) }
        })
    }()
}
