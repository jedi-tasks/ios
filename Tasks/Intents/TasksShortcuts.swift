import AppIntents

/// Фразы Siri. В каждой обязательно имя приложения.
struct TasksShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddTaskTodayIntent(),
            phrases: [
                "Добавь задачу на сегодня в \(.applicationName)",
                "Add a task for today in \(.applicationName)",
            ],
            shortTitle: "Задача на сегодня",
            systemImageName: "sun.max"
        )
        AppShortcut(
            intent: AddTaskIntent(),
            phrases: [
                "Добавь задачу в \(.applicationName)",
                "Add a task in \(.applicationName)",
            ],
            shortTitle: "Добавить задачу",
            systemImageName: "plus.circle"
        )
    }
}
