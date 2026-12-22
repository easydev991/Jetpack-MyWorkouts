import SharedKit
import SwiftUI

/// Строка рекорда: название (и комментарий при наличии) слева; справа
/// колонка — значение (акцент, жирное) над датой (мелкой, приглушённой)
/// (паритет RecordRow).
struct RecordRowView: View {
    let record: ExerciseRecordData

    /// Значение рекорда с единицей: «N повт.» для повторов, длительность
    /// для секунд (паритет recordValueText).
    private var valueText: String {
        if record.measuredBy == .reps {
            return String(localized: .overviewUnitReps(Int(record.value)))
        }
        return DurationFormatter.formatDurationLocalized(record.value)
    }

    /// Дата записи-рекордсмена — правило заголовков главного экрана;
    /// «сегодня» там даёт nil, для даты рекорда — краткий формат текущего
    /// года `EEE, d MMM` (паритет recordDateText). Форматтеры — общие
    /// статические экземпляры: создание DateFormatter на каждую строку на
    /// рендер дорого.
    private var dateText: String {
        let today = Date()
        let date = Date(timeIntervalSince1970: Double(record.dateMillis) / 1000)
        return EntryListFormatting.sectionDateLabel(
            date: date,
            today: today,
            yesterdayLabel: String(localized: .entrySectionYesterday),
            currentYearFormatter: .shortSectionDate,
            archiveFormatter: .archiveSectionDate
        ) ?? DateFormatter.shortSectionDate.string(from: date)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(record.exerciseName)
                    .font(.body)
                    .foregroundStyle(.primary)
                if let comment = record.comment, !comment.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(comment)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 4) {
                Text(valueText)
                    .font(.body)
                    .fontWeight(.bold)
                    .foregroundStyle(.tint)
                Text(dateText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
