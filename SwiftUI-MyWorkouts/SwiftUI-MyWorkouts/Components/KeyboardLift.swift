import SwiftUI
import UIKit

// MARK: - Ручной подъём нижней панели над клавиатурой

/// Кадр клавиатуры (конец анимации) — общий паблик всех форм: подписка
/// через `onReceive` не пересоздаёт паблик на каждый рендер модификатора.
private let keyboardFramePublisher = NotificationCenter.default.publisher(
    for: UIApplication.keyboardWillChangeFrameNotification
)

/// Детерминированный подъём панели над клавиатурой по кадру из
/// NotificationCenter — обход регрессии iOS 26: после push/pop
/// `NavigationStack` при сохранившемся фокусе поля системный
/// keyboard-avoidance «залипает» (клавиатура поднимается восстановлением
/// фокуса без события смены фокуса, инсет не пересчитывается — панель
/// остаётся под ней). Панель поднимается на видимую высоту клавиатуры
/// над home-инсетом нижней грани окна.
///
/// Применяется только через `View.liftedBottomBar`: модификатору нужен
/// отключённый системный avoidance у контейнера экрана (иначе двойной
/// подъём — система поднимает инсет и паддинг ложится сверху), склейка
/// в одном методе защищает этот инвариант.
struct KeyboardLift: ViewModifier {
    @State private var lift: CGFloat = 0

    /// Подъём панели: видимая высота клавиатуры над нижней гранью окна
    /// минус home-инсет (панель стоит над home-инсетом — поднимать нужно
    /// только часть кадра выше него). 0 — клавиатура скрыта (кадр прижат
    /// к низу, видимой высоты нет) или плавающая (iPad: кадр не доходит
    /// до нижней грани окна — низ экрана не перекрыт, подъём не нужен).
    static func lift(windowHeight: CGFloat, bottomInset: CGFloat, keyboardFrame: CGRect) -> CGFloat {
        guard keyboardFrame.maxY >= windowHeight - 1 else { return 0 }
        let visibleHeight = max(0, windowHeight - keyboardFrame.minY)
        return max(0, visibleHeight - bottomInset)
    }

    func body(content: Content) -> some View {
        content
            .padding(.bottom, lift)
            .onReceive(keyboardFramePublisher) { note in
                let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect ?? .zero
                // Окно активной сцены, а не первая попавшаяся — при
                // нескольких сценах bounds могут различаться
                let window = UIApplication.shared.connectedScenes
                    .compactMap { ($0 as? UIWindowScene)?.keyWindow }
                    .first { $0.windowScene?.activationState == .foregroundActive }
                let duration = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25
                withAnimation(.easeInOut(duration: duration)) {
                    lift = Self.lift(
                        windowHeight: window?.bounds.height ?? 0,
                        bottomInset: window?.safeAreaInsets.bottom ?? 0,
                        keyboardFrame: frame
                    )
                }
            }
    }
}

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
