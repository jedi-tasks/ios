import Foundation
import GRDB
import Testing
@testable import Tasks

/// Логика Siri / «Команд»: AddTaskAction и TaskListQuery поверх базы в памяти.
struct AddTaskIntentTests {
    private let db = try! AppDatabase.makeSeeded()

    private func inbox() throws -> TaskList {
        try db.writer.read { try TaskList.filter(Column("isInbox") == true).fetchOne($0)! }
    }

    private func liveTasks() throws -> [TaskItem] {
        try db.writer.read { try TaskItem.filter(Column("deletedAt") == nil).fetchAll($0) }
    }

    private func message(_ error: any Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    // MARK: - AddTaskAction

    @Test func безСпискаЗадачаИдётВInboxБезДаты() throws {
        let result = try AddTaskAction.perform(database: db, signedIn: true, title: "Купить хлеб", listId: nil, plannedDay: nil)
        #expect(result.task.listId == (try inbox().id))
        #expect(result.task.title == "Купить хлеб")
        #expect(result.task.plannedDay == nil)
        #expect(try liveTasks().map(\.title) == ["Купить хлеб"])
    }

    @Test func сУказаннымСпискомЗадачаИдётВНего() throws {
        let list = TaskList(name: "Работа")
        try db.saveList(list)
        let result = try AddTaskAction.perform(database: db, signedIn: true, title: "Отчёт", listId: list.id, plannedDay: nil)
        #expect(result.task.listId == list.id)
        #expect(try liveTasks().first?.listId == list.id)
    }

    @Test func датаСтавитсяВPlannedDayАНеВДедлайн() throws {
        let date = DayKey.date(from: "2027-01-15")!
        let result = try AddTaskAction.perform(database: db, signedIn: true, title: "A", listId: nil, plannedDay: date)
        #expect(result.task.plannedDay == DayKey.string(from: date))
        #expect(result.task.deadlineDay == nil)
    }

    @Test func вариантНаСегодняСтавитСегодняИInbox() throws {
        let result = try AddTaskAction.performToday(database: db, signedIn: true, title: "A")
        #expect(result.task.plannedDay == DayKey.today)
        #expect(result.task.listId == (try inbox().id))
    }

    @Test func вОчередиРовноОднаМутацияСозданияИЗаписьЛокальная() throws {
        #expect(try db.queuedMutations().isEmpty)
        let result = try AddTaskAction.perform(database: db, signedIn: true, title: "A", listId: nil, plannedDay: nil)
        let queued = try db.queuedMutations()
        #expect(queued.count == 1)
        if case .createTask(let t) = queued.first { #expect(t.id == result.task.id) } else { Issue.record("не createTask") }
        #expect(try liveTasks().count == 1)
    }

    @Test func безInboxИСпискаОшибкаСинхронизации() throws {
        let empty = try AppDatabase.makeInMemory()
        #expect {
            try AddTaskAction.perform(database: empty, signedIn: true, title: "A", listId: nil, plannedDay: nil)
        } throws: { message($0) == "Откройте Tasks и дождитесь синхронизации" }
        #expect(try empty.writer.read { try TaskItem.fetchCount($0) } == 0)
        #expect(try empty.queuedMutations().isEmpty)
    }

    @Test func безВходаОшибкаИНичегоНеПишется() throws {
        #expect {
            try AddTaskAction.perform(database: db, signedIn: false, title: "A", listId: nil, plannedDay: nil)
        } throws: { message($0) == "Войдите в Tasks" }
        #expect(try liveTasks().isEmpty)
        #expect(try db.queuedMutations().isEmpty)
    }

    @Test func удалённыйСписокНеПринимаетЗадачу() throws {
        let list = TaskList(name: "Старый")
        try db.saveList(list)
        try db.deleteList(list.id)
        let before = try db.queuedMutations().count
        #expect {
            try AddTaskAction.perform(database: db, signedIn: true, title: "A", listId: list.id, plannedDay: nil)
        } throws: { !message($0).isEmpty }
        #expect(try liveTasks().isEmpty)
        #expect(try db.queuedMutations().count == before)
    }

    @Test func текстОтветаСИменемСписка() throws {
        let list = TaskList(name: "Работа")
        try db.saveList(list)
        let result = try AddTaskAction.perform(database: db, signedIn: true, title: "Отчёт", listId: list.id, plannedDay: nil)
        #expect(result.message == "Добавил «Отчёт» в Работа")
    }

    @Test func текстОтветаДляInbox() throws {
        let result = try AddTaskAction.perform(database: db, signedIn: true, title: "Хлеб", listId: nil, plannedDay: nil)
        #expect(result.message == "Добавил «Хлеб» во Входящие")
    }

    @Test func пустойTitleОтклоняется() throws {
        #expect(throws: (any Error).self) {
            try AddTaskAction.perform(database: db, signedIn: true, title: "   \n ", listId: nil, plannedDay: nil)
        }
        #expect(try liveTasks().isEmpty)
        #expect(try db.queuedMutations().isEmpty)
    }

    @Test func titleОбрезаетсяПоКраям() throws {
        let result = try AddTaskAction.perform(database: db, signedIn: true, title: "  Хлеб \n", listId: nil, plannedDay: nil)
        #expect(result.task.title == "Хлеб")
    }

    // MARK: - TaskListQuery

    @Test func предложенияНеУдалённыеСпискиInboxПервым() throws {
        let a = TaskList(name: "Работа"), b = TaskList(name: "Дом"), gone = TaskList(name: "Удалённый")
        for list in [a, b, gone] { try db.saveList(list) }
        try db.deleteList(gone.id)
        let entities = try TaskListQuery.suggested(in: db)
        #expect(entities.first?.id == (try inbox().id))
        #expect(Set(entities.map(\.id)) == [try inbox().id, a.id, b.id])
        #expect(!entities.map(\.name).contains("Сегодня"))
    }

    @Test func поискПоИмениБезУчётаРегистра() throws {
        let a = TaskList(name: "Работа"), b = TaskList(name: "Дом")
        for list in [a, b] { try db.saveList(list) }
        #expect(try TaskListQuery.matching("рАБо", in: db).map(\.id) == [a.id])
    }

    @Test func поIdТолькоСуществующие() throws {
        let a = TaskList(name: "Работа"), gone = TaskList(name: "Удалённый")
        for list in [a, gone] { try db.saveList(list) }
        try db.deleteList(gone.id)
        #expect(try TaskListQuery.entities(for: [a.id, gone.id, UUID()], in: db).map(\.id) == [a.id])
    }
}
