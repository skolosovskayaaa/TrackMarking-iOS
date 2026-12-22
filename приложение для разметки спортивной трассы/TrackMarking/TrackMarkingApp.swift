import SwiftUI

/// Точка входа SwiftUI. Главное окно открывает список сохранённых трасс.
@main //атрибут входа в программу
struct TrackMarkingApp: App { //структура соответсвтующая протоколу  APP фреймворка swift UI
    var body: some Scene { //вычилсяемое свойство описывающие сцены приложения
        WindowGroup {
            CourseNavigationScreen()
        }
    }
}
