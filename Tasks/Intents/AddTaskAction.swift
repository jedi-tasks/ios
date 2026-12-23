import Foundation
import GRDB

/// Логика добавления задачи из Siri и «Команд» без AppIntents: проверки, запись через `addTask` (очередь синка),
/// фраза для ответа. Интенты только вызывают её, поэтому она целиком покрыта тестами.
enum AddTaskAction {
    struct Result {
        var task: TaskItem
        /// Имя списка, куда попала задача.
        var listName: String
        /// Готовая фраза для Siri.
        var message: String
        /// Та же фраза по-английски.
        var englishMessage: String

        /// Фраза на языке устройства: русский — для ru, иначе английский. Тесты проверяют `message`,
        /// поэтому выбор вынесен сюда, а не в String Catalog (на симуляторе с en сломал бы проверки).
        var localizedMessage: String {
            Locale.preferredLanguages.first?.hasPrefix("ru") == true ? message : englishMessage
        }
    }

    enum Failure: LocalizedError, Equatable {
        case notSignedIn
        case noInbox
        case listMissing
        case emptyTitle

        var errorDescription: String? {
            switch self {
            case .notSignedIn: "Войдите в Tasks"
            case .noInbox: "Откройте Tasks и дождитесь синхронизации"
            case .listMissing: "Этого списка больше нет"
            case .emptyTitle: "Название задачи пустое"
            }
        }
    }

    /// Новая задача; без списка — в Inbox. `plannedDay` — планируемый день, не дедлайн.
    static func perform(database: AppDatabase, signedIn: Bool, title: String, listId: UUID?, plannedDay: Date?) throws -> Result {
        guard signedIn else { throw Failure.notSignedIn }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw Failure.emptyTitle }
        let list = try database.writer.read { db -> TaskList? in
            if let listId {
                return try TaskList.filter(Column("id") == listId && Column("deletedAt") == nil).fetchOne(db)
            }
            return try TaskList.filter(Column("isInbox") == true && Column("deletedAt") == nil).fetchOne(db)
        }
        guard let list else { throw listId == nil ? Failure.noInbox : Failure.listMissing }
        let task = try database.addTask(title: title, listId: list.id, plannedDay: plannedDay.map { DayKey.string(from: $0) })
        let place = list.isInbox ? "во Входящие" : "в \(list.name)"
        let englishPlace = list.isInbox ? "Inbox" : list.name
        return Result(task: task, listName: list.name, message: "Добавил «\(title)» \(place)",
                      englishMessage: "Added “\(title)” to \(englishPlace)")
    }

    /// Вариант «на сегодня»: Inbox и планируемый день — сегодня.
    static func performToday(database: AppDatabase, signedIn: Bool, title: String) throws -> Result {
        try perform(database: database, signedIn: signedIn, title: title, listId: nil, plannedDay: Date())
    }
}
