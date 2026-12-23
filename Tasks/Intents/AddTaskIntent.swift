import AppIntents
import Foundation

/// «Добавь задачу в Tasks»: название, необязательные список (по умолчанию Inbox) и планируемый день.
struct AddTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Добавить задачу"
    static let description = IntentDescription("Добавляет задачу в Tasks. Без списка — в Inbox.")

    @Parameter(title: "Название", requestValueDialog: "Какую задачу добавить?")
    var title: String

    @Parameter(title: "Список")
    var list: TaskListAppEntity?

    @Parameter(title: "Планируемый день")
    var plannedDay: Date?

    @Dependency private var database: AppDatabase
    @Dependency private var sync: SyncEngine

    static var parameterSummary: some ParameterSummary {
        Summary("Добавить \(\.$title) в \(\.$list)") {
            \.$plannedDay
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let result = try AddTaskAction.perform(database: database, signedIn: sync.isSignedIn,
                                               title: title, listId: list?.id, plannedDay: plannedDay)
        await AddTaskIntentEffects.after(database: database, sync: sync)
        return .result(dialog: "\(result.localizedMessage)")
    }
}

/// «Добавь задачу на сегодня в Tasks»: Inbox, планируемый день — сегодня.
struct AddTaskTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Добавить задачу на сегодня"
    static let description = IntentDescription("Добавляет задачу в Inbox с планируемым днём «сегодня».")

    @Parameter(title: "Название", requestValueDialog: "Какую задачу добавить на сегодня?")
    var title: String

    @Dependency private var database: AppDatabase
    @Dependency private var sync: SyncEngine

    static var parameterSummary: some ParameterSummary {
        Summary("Добавить \(\.$title) на сегодня")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let result = try AddTaskAction.performToday(database: database, signedIn: sync.isSignedIn, title: title)
        await AddTaskIntentEffects.after(database: database, sync: sync)
        return .result(dialog: "\(result.localizedMessage)")
    }
}

/// После записи: попытка отправить Outbox и обновить виджет. Неудача не мешает ответу — запись уже в очереди.
private enum AddTaskIntentEffects {
    @MainActor
    static func after(database: AppDatabase, sync: SyncEngine) async {
        await sync.run()
        WidgetExport.refresh(database: database)
    }
}
