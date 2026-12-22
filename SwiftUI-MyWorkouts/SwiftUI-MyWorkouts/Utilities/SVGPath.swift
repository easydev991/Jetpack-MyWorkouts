import SwiftUI

// MARK: - Парсер android:pathData

/// Разбор строки `android:pathData` в SwiftUI `Path`: подмножество SVG —
/// команды M/L/H/V/C/A/Z (абсолютные и относительные), неявные повторы
/// аргументов после команды. Дуги (squats) аппроксимируются кубическими
/// кривыми по параметризации W3C. Правило заливки — nonzero (дефолт SVG
/// и SwiftUI), совпадает с vector drawable.
/// Футур-пруф Swift 6: кэш и парсер вызываются только из MainActor-графа
/// (body `ExerciseVectorIcon`, `ExerciseMenuIcons`), изоляция явная.
@MainActor
enum SVGPath {
    /// Кэш разбора по строке данных: таблица статична, путь каждой иконки
    /// парсится один раз за жизнь процесса.
    private static var cache: [String: Path] = [:]

    static func path(_ data: String) -> Path {
        if let cached = cache[data] {
            return cached
        }
        let parsed = parse(data)
        cache[data] = parsed
        return parsed
    }

    private static func parse(_ data: String) -> Path {
        var scanner = Scanner(data)
        var path = Path()
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var command: Character?

        while true {
            if let cmd = scanner.readCommand() {
                command = cmd
            } else {
                // Конец данных — завершить; иначе мусор при отсутствии
                // команды — пропустить символ, при активной команде —
                // неявный повтор её аргументов.
                if scanner.isAtEnd {
                    break
                }
                if command == nil {
                    scanner.index += 1
                }
            }

            // Нехватка аргументов команды (обрыв данных/мусор): сброс
            // команды и пропуск символа — гарантия прогресса цикла
            // (`break` внутри switch выходил бы только из switch).
            func skipMalformed() {
                command = nil
                scanner.index += 1
            }

            switch command ?? " " {
            case "M", "m":
                guard let x = scanner.readNumber(), let y = scanner.readNumber() else {
                    skipMalformed()
                    continue
                }
                let relative = command == "m"
                let point = CGPoint(
                    x: relative ? current.x + x : x,
                    y: relative ? current.y + y : y
                )
                path.move(to: point)
                current = point
                subpathStart = point
                // Неявные повторы M тракуются как линии (спека SVG).
                command = relative ? "l" : "L"
            case "L", "l":
                guard let x = scanner.readNumber(), let y = scanner.readNumber() else {
                    skipMalformed()
                    continue
                }
                current = CGPoint(
                    x: command == "l" ? current.x + x : x,
                    y: command == "l" ? current.y + y : y
                )
                path.addLine(to: current)
            case "H", "h":
                guard let x = scanner.readNumber() else {
                    skipMalformed()
                    continue
                }
                current = CGPoint(
                    x: command == "h" ? current.x + x : x,
                    y: current.y
                )
                path.addLine(to: current)
            case "V", "v":
                guard let y = scanner.readNumber() else {
                    skipMalformed()
                    continue
                }
                current = CGPoint(
                    x: current.x,
                    y: command == "v" ? current.y + y : y
                )
                path.addLine(to: current)
            case "C", "c":
                guard
                    let x1 = scanner.readNumber(), let y1 = scanner.readNumber(),
                    let x2 = scanner.readNumber(), let y2 = scanner.readNumber(),
                    let x = scanner.readNumber(), let y = scanner.readNumber()
                else {
                    skipMalformed()
                    continue
                }
                let relative = command == "c"
                let target = CGPoint(x: relative ? current.x + x : x, y: relative ? current.y + y : y)
                path.addCurve(
                    to: target,
                    control1: CGPoint(x: relative ? current.x + x1 : x1, y: relative ? current.y + y1 : y1),
                    control2: CGPoint(x: relative ? current.x + x2 : x2, y: relative ? current.y + y2 : y2)
                )
                current = target
            case "A", "a":
                guard
                    let rx = scanner.readNumber(), let ry = scanner.readNumber(),
                    let rotation = scanner.readNumber(),
                    let flags = scanner.readFlags(),
                    let x = scanner.readNumber(), let y = scanner.readNumber()
                else {
                    skipMalformed()
                    continue
                }
                let target = CGPoint(
                    x: command == "a" ? current.x + x : x,
                    y: command == "a" ? current.y + y : y
                )
                addArc(
                    into: &path, from: current,
                    arc: EllipseArc(
                        rx: rx, ry: ry, rotationDegrees: rotation,
                        largeArc: flags.large, sweep: flags.sweep
                    ),
                    to: target
                )
                current = target
            case "Z", "z":
                path.closeSubpath()
                current = subpathStart
            default:
                // Неизвестная команда — пропустить (не встречается в таблице).
                skipMalformed()
            }
        }
        return path
    }

    /// Параметры дуги эллипса (W3C endpoint-параметризация).
    private struct EllipseArc {
        let rx: Double
        let ry: Double
        let rotationDegrees: Double
        let largeArc: Bool
        let sweep: Bool
    }

    /// Дуга эллипса (SVG endpoint-параметризация, W3C) — кубические кривые.
    private static func addArc(
        into path: inout Path,
        from p1: CGPoint,
        arc: EllipseArc,
        to p2: CGPoint
    ) {
        // Вырожденные случаи — линия (спека SVG).
        guard arc.rx != 0, arc.ry != 0, p1 != p2 else {
            path.addLine(to: p2)
            return
        }
        let phi = arc.rotationDegrees * .pi / 180
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let dx = (p1.x - p2.x) / 2, dy = (p1.y - p2.y) / 2
        let x1p = cosPhi * dx + sinPhi * dy
        let y1p = -sinPhi * dx + cosPhi * dy
        var rx = abs(arc.rx), ry = abs(arc.ry)
        let lambda = x1p * x1p / (rx * rx) + y1p * y1p / (ry * ry)
        if lambda > 1 {
            let scale = sqrt(lambda)
            rx *= scale
            ry *= scale
        }
        let rx2 = rx * rx, ry2 = ry * ry
        let denominator = rx2 * y1p * y1p + ry2 * x1p * x1p
        let numerator = rx2 * ry2 - denominator
        let coef = (arc.largeArc != arc.sweep ? 1 : -1) * sqrt(max(0, numerator / denominator))
        let cxp = coef * (rx * y1p / ry)
        let cyp = coef * (-ry * x1p / rx)
        let cx = cosPhi * cxp - sinPhi * cyp + (p1.x + p2.x) / 2
        let cy = sinPhi * cxp + cosPhi * cyp + (p1.y + p2.y) / 2

        func angle(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double {
            let dot = ux * vx + uy * vy
            let length = sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy))
            var result = acos(min(1, max(-1, dot / length)))
            if ux * vy - uy * vx < 0 {
                result = -result
            }
            return result
        }

        let theta1 = angle(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
        var delta = angle(
            (x1p - cxp) / rx, (y1p - cyp) / ry,
            (-x1p - cxp) / rx, (-y1p - cyp) / ry
        )
        if !arc.sweep, delta > 0 {
            delta -= 2 * .pi
        }
        if arc.sweep, delta < 0 {
            delta += 2 * .pi
        }

        // Кубическая аппроксимация дуги ≤ 90° — сегментами по четверти.
        let segmentCount = max(1, Int(ceil(abs(delta) / (.pi / 2))))
        let step = delta / Double(segmentCount)
        let k = 4 / 3 * tan(step / 4)

        func point(onEllipse t: Double) -> CGPoint {
            CGPoint(
                x: cx + rx * cos(t) * cosPhi - ry * sin(t) * sinPhi,
                y: cy + rx * cos(t) * sinPhi + ry * sin(t) * cosPhi
            )
        }

        func derivative(at t: Double) -> CGPoint {
            CGPoint(
                x: -rx * sin(t) * cosPhi - ry * cos(t) * sinPhi,
                y: -rx * sin(t) * sinPhi + ry * cos(t) * cosPhi
            )
        }

        var t = theta1
        for _ in 0 ..< segmentCount {
            let next = t + step
            let start = point(onEllipse: t)
            let end = point(onEllipse: next)
            let dStart = derivative(at: t)
            let dEnd = derivative(at: next)
            path.addCurve(
                to: end,
                control1: CGPoint(x: start.x + k * dStart.x, y: start.y + k * dStart.y),
                control2: CGPoint(x: end.x - k * dEnd.x, y: end.y - k * dEnd.y)
            )
            t = next
        }
    }

    private struct Scanner {
        let chars: [Character]
        var index = 0

        init(_ source: String) {
            self.chars = Array(source)
        }

        var isAtEnd: Bool {
            index >= chars.count
        }

        mutating func skipSeparators() {
            while index < chars.count {
                let c = chars[index]
                if c == " " || c == "," || c == "\n" || c == "\t" || c == "\r" {
                    index += 1
                } else {
                    break
                }
            }
        }

        /// Команда — латинская буква; `nil` — на текущей позиции число/конец.
        mutating func readCommand() -> Character? {
            skipSeparators()
            guard index < chars.count, chars[index].isLetter else { return nil }
            let command = chars[index]
            index += 1
            return command
        }

        mutating func readNumber() -> Double? {
            skipSeparators()
            guard index < chars.count else { return nil }
            let start = index
            if chars[index] == "-" || chars[index] == "+" {
                index += 1
            }
            var sawDigit = false
            while index < chars.count {
                let c = chars[index]
                if c.isNumber {
                    sawDigit = true
                    index += 1
                } else if c == "." {
                    index += 1
                } else {
                    break
                }
            }
            guard sawDigit, index > start else {
                index = start
                return nil
            }
            return Double(String(chars[start ..< index]))
        }

        mutating func readFlags() -> (large: Bool, sweep: Bool)? {
            guard let large = readFlag(), let sweep = readFlag() else { return nil }
            return (large, sweep)
        }

        private mutating func readFlag() -> Bool? {
            skipSeparators()
            guard index < chars.count else { return nil }
            switch chars[index] {
            case "0":
                index += 1
                return false
            case "1":
                index += 1
                return true
            default:
                return nil
            }
        }
    }
}
