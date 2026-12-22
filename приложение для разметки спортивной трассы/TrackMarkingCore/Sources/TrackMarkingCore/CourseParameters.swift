import Foundation

/// Черновик формы. Строки позволяют сохранить пустые поля и промежуточный
/// ввод, пока пользователь редактирует число или вводит десятичную запятую.
public struct CourseInput: Equatable {
    public var name: String
    public var distance: String
    public var minutes: String
    public var seconds: String //прописали инициализатор чтоб досчтуп был к заполнению полей из TrackMarking
    public var speed: String

    public init(
        name: String = "",
        distance: String = "",
        minutes: String = "",
        seconds: String = "",
        speed: String = ""
    ) {
        self.name = name
        self.distance = distance
        self.minutes = minutes
        self.seconds = seconds
        self.speed = speed
    }
}

/// Проверенные параметры трассы. Дистанция задаётся в метрах,
/// нормативное время — двумя целыми числами, скорость — в метрах в минуту.
public struct CourseParameters: Hashable, Codable, Sendable {
    public let name: String
    public let distanceMeters: Double
    public let normativeMinutes: Int
    public let normativeSeconds: Int
    public let speedMetersPerMinute: Double
    //тут мы не создаем инициализатор по сколько по умолчанию в Swift он internal=> доступ только внутри модуля, чтоб из TrackMarking нельзя было создать
}




/// Структура хранит какие ошибки обнаружены при провенрке полей форнмы
/// true = ошибка
/// false = ошибки нет
/// отдельная структура потому что если бы метод проверки просто возращал результат или строку , то в перволм случае интерфейс не смог бы понять в каокм поле ошибка а во втором интерфеййсу пришлось бы анализироватть строку
/// Благодаря отдельной структуре мы получаем формализованную информацию об ошибках, которую удобно обрабатывать.
public struct CourseValidationErrors: Equatable {
    public let name: Bool
    public let distance: Bool
    public let minutes: Bool
    public let seconds: Bool
    public let speed: Bool
    public let zeroTime: Bool //если пользователь ввел 0:0 то по отдельности это не ошибка а вместе это ошибка
}

/// Подтверждённые параметры либо список ошибок для отображения в форме.
public enum CourseValidationResult: Equatable {
    case valid(CourseParameters)
    case invalid(CourseValidationErrors)
}

extension CourseInput {
    // Допускаем точку или запятую и запись со степенью десяти.
    // Конечность и положительность числа проверяются после преобразования.
    private static let decimalPattern = #"^[+-]?(?:[0-9]+(?:[.,][0-9]*)?|[.,][0-9]+)(?:[eE][+-]?[0-9]+)?$"#
    //^Начало строки
    //[+-]? Необязательный знак плюс или минус
    //(?: ... ) Группировка частей шаблона без сохранения отдельной группы
    //[0-9]+ Одна или несколько цифр
    //[.,] Десятичная точка или запятая
    //[0-9]* Ноль или несколько цифр
// | Логическое «или» между вариантами шаблона
//[eE] Буква e или E для записи степени десяти
//? Предыдущий элемент или группа могут отсутствовать
//$ Конец строки

    /// Проверяет все поля черновика за один вызов, чтобы форма могла
    /// одновременно подсветить несколько ошибок.
    public func validate() -> CourseValidationResult {
        let name = self.name.trimmingCharacters(in: .whitespacesAndNewlines)
        // Метод trimmingCharacters(in:) удаляет указанные символы с начала и конца строки.
        let distance = Self.positiveDecimal(self.distance)
        //positiveDecimal, объявленный в конце файла. преобразует строку в конечное положительное число.
        let speed = Self.positiveDecimal(self.speed)
        let minutes = Int(self.minutes.trimmingCharacters(in: .whitespacesAndNewlines))
        let seconds = Int(self.seconds.trimmingCharacters(in: .whitespacesAndNewlines))//Преобразование минут и секунд
        
        let minutesValid = minutes.map { $0 >= 0 } ?? false
        let secondsValid = seconds.map { (0...59).contains($0) } ?? false
        // При 0 минутах допустимо положительное число секунд до 59.
        let zeroTime = minutes == 0 && seconds == 0

        //guard — условная конструкция, которая позволяет продолжить выполнение функции только при соблюдении необходимых условий.
        guard !name.isEmpty, let distance, let speed, let minutes, let seconds,
              minutesValid, secondsValid, !zeroTime else {
            return .invalid(CourseValidationErrors(
                name: name.isEmpty,
                distance: distance == nil,
                minutes: !minutesValid,
                seconds: !secondsValid,
                speed: speed == nil,
                zeroTime: zeroTime
            ))
        }

        return .valid(CourseParameters(
            name: name,
            distanceMeters: distance,
            normativeMinutes: minutes,
            normativeSeconds: seconds,
            speedMetersPerMinute: speed
        ))
    }

    /// Преобразует допустимую десятичную строку в конечное положительное число.
    /// //Этот метод используется для проверки дистанции и скорости.
    private static func positiveDecimal(_ input: String) -> Double? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.range(of: decimalPattern, options: .regularExpression) != nil,
              let value = Double(text.replacingOccurrences(of: ",", with: ".")),
              value.isFinite, value > 0 else {
            return nil
        }
        return value
    }
}
