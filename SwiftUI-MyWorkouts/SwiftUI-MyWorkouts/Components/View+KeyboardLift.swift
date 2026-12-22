import SwiftUI

extension View {
    /// Нижняя панель экрана формы с подъёмом над клавиатурой: `safeAreaInset`
    /// с ручным подъёмом ([KeyboardLift]) и отключённым системным
    /// keyboard-avoidance у контейнера — обход регрессии iOS 26 «залипшего»
    /// avoidance после push/pop. Склейка защищает инвариант: подъём без
    /// отключённого avoidance даёт двойной подъём, отключённый avoidance
    /// без подъёма оставляет панель под клавиатурой. Форма при этом
    /// сохраняет автоскролл сфокусированного поля над клавиатурой
    /// (проверено на симуляторе iOS 26.5/27.0).
    func liftedBottomBar(@ViewBuilder bar: () -> some View) -> some View {
        safeAreaInset(edge: .bottom) {
            bar()
                .modifier(KeyboardLift())
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}
