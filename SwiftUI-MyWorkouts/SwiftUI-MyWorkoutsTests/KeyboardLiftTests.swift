import CoreGraphics
@testable import SwiftUI_MyWorkouts
import Testing

@Suite("Тесты KeyboardLift")
struct KeyboardLiftTests {
    private let windowHeight: CGFloat = 896
    private let bottomInset: CGFloat = 34

    @Test("Прижатая клавиатура — подъём равен видимой высоте над home-инсетом")
    func dockedKeyboardLifts() {
        let frame = CGRect(x: 0, y: 548, width: 414, height: 348)
        let lift = KeyboardLift.lift(windowHeight: windowHeight, bottomInset: bottomInset, keyboardFrame: frame)
        #expect(lift == 314)
    }

    @Test("Скрытая клавиатура — кадр прижат к низу, подъём нулевой")
    func hiddenKeyboardDoesNotLift() {
        let frame = CGRect(x: 0, y: windowHeight, width: 414, height: 0)
        let lift = KeyboardLift.lift(windowHeight: windowHeight, bottomInset: bottomInset, keyboardFrame: frame)
        #expect(lift == 0)
    }

    @Test("Плавающая клавиатура — кадр не доходит до низа экрана, подъём нулевой")
    func floatingKeyboardDoesNotLift() {
        let frame = CGRect(x: 107, y: 400, width: 200, height: 246)
        let lift = KeyboardLift.lift(windowHeight: windowHeight, bottomInset: bottomInset, keyboardFrame: frame)
        #expect(lift == 0)
    }
}
