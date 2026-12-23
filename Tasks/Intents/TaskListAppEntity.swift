import AppIntents
import GRDB

/// Список задач как параметр Siri и «Команд». Читается из базы приложения (не из снимка виджета).
struct TaskListAppEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Список"
    static let defaultQuery = TaskListQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }

    init(_ list: TaskList) {
        self.init(id: list.id, name: list.name)
    }
}

struct TaskListQuery: EntityStringQuery {
    @Dependency private var database: AppDatabase

    func entities(for identifiers: [UUID]) async throws -> [TaskListAppEntity] {
        try Self.entities(for: identifiers, in: database)
    }

    func entities(matching string: String) async throws -> [TaskListAppEntity] {
        try Self.matching(string, in: database)
    }

    func suggestedEntities() async throws -> [TaskListAppEntity] {
        try Self.suggested(in: database)
    }

    // MARK: - Чтения из базы

    /// Живые списки: Inbox первым, дальше в порядке боковой панели.
    static func suggested(in database: AppDatabase) throws -> [TaskListAppEntity] {
        try database.writer.read { db in
            try TaskList.filter(Column("deletedAt") == nil)
                .order(Column("isInbox").desc, Column("sortOrder"))
                .fetchAll(db)
        }
        .map(TaskListAppEntity.init)
    }

    /// Поиск по имени без учёта регистра (в SQLite LIKE не понимает кириллицу, поэтому фильтр в Swift).
    static func matching(_ text: String, in database: AppDatabase) throws -> [TaskListAppEntity] {
        try suggested(in: database).filter { $0.name.localizedCaseInsensitiveContains(text) }
    }

    static func entities(for identifiers: [UUID], in database: AppDatabase) throws -> [TaskListAppEntity] {
        try suggested(in: database).filter { identifiers.contains($0.id) }
    }
}
