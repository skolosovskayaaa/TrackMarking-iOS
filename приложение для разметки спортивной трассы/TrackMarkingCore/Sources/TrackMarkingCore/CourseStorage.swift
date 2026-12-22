import Foundation

/// Изолирует файловые операции с сохранёнными трассами.
/// Для каждого UUID хранит полные данные в course.plist, краткие — в summary.json.
public actor CourseStorage {
    private let directory: URL //Здесь хранится адрес корневого каталога, в котором находятся трассы.
    //URL в данном случае представляет не интернет-ссылку, а путь к файлу или каталогу на устройстве.
    private let files = FileManager.default
    //FileManager — средство Foundation для выполнения операций с файловой системой.
    //Через него мы можем:
    //- создавать каталоги;
   // - проверять существование файлов;
    //- получать содержимое каталогов;
    //- перемещать файлы;
   //- удалять временные файлы.

    //Интерфейс определяет, где на устройстве должны храниться данные, а ядро реализует операции работы с переданным каталогом.
    /// Принимает каталог приложения или отдельный временный каталог для тестов.
    public init(directory: URL) {
        self.directory = directory
    }

    /// Публикует оба файла записи переносом подготовленного каталога.
    /// Повтор успешного сохранения с тем же UUID сохраняет существующую запись.
    public func save(_ course: SavedCourse) throws {
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        #if os(iOS)
        var backupSettings = URLResourceValues()
        backupSettings.isExcludedFromBackup = true
        var storageDirectory = directory
        try storageDirectory.setResourceValues(backupSettings)
        #endif

        let destination = courseDirectory(course.id)
        if files.fileExists(atPath: destination.path) {
            _ = try load(id: course.id)
            return
        }

        // Скрытый каталог остаётся за пределами списка до завершения записи файлов.
        let staging = directory.appendingPathComponent(".staging-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: staging) }

        try writePayload(course, to: staging)
        try JSONEncoder().encode(course.summary).write(to: staging.appendingPathComponent("summary.json"), options: .atomic)
        // Renaming on the same volume publishes the route, photos and list entry together.
        try files.moveItem(at: staging, to: destination)
    }

    /// Читает полную трассу и проверяет соответствие UUID имени каталога.
    public func load(id: UUID) throws -> SavedCourse {
        let file = courseDirectory(id).appendingPathComponent("course.plist")
        let course = try PropertyListDecoder().decode(SavedCourse.self, from: Data(contentsOf: file))
        guard course.id == id else { throw CocoaError(.fileReadCorruptFile) }
        return course
    }

    /// Загружает сохранённую трассу и атомарно заменяет её файл с обновлённым фото.
    public func attachPhoto(_ photo: Data, toObstacle number: Int, inCourse id: UUID) throws {
        var course = try load(id: id)
        guard course.attachPhoto(photo, toObstacle: number) else { throw CocoaError(.fileWriteUnknown) }
        try writePayload(course, to: courseDirectory(id))
    }

    /// Возвращает краткие сведения от новых трасс к старым.
    /// При недоступной сводке из-за отсутствия файла или неверного содержимого
    /// пытается восстановить сведения из полной записи.
    public func summaries() throws -> [SavedCourseSummary] {
        let entries: [URL]
        do {
            entries = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            return []
        }
        let decoder = JSONDecoder()
        return try entries.compactMap { entry in
            guard let id = UUID(uuidString: entry.lastPathComponent) else { return nil }
            do {
                let data = try Data(contentsOf: entry.appendingPathComponent("summary.json"))
                if let summary = try? decoder.decode(SavedCourseSummary.self, from: data), summary.id == id {
                    return summary
                }
            } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
                // A missing list entry can be derived from the saved course.
            }
            return try load(id: id).summary
        }
        .sorted { $0.finishedAt > $1.finishedAt }
    }

    private func courseDirectory(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    // Атомарная замена файла полезна и при обновлении уже сохранённой трассы.
    private func writePayload(_ course: SavedCourse, to directory: URL) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(course).write(to: directory.appendingPathComponent("course.plist"), options: .atomic)
    }
}
