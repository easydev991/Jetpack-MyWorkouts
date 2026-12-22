import SwiftUI
import UIKit

/// Опция пикера поля: значение-тег, отображаемый лейбл, опциональная
/// иконка пункта (паритет leadingIcon DropdownMenuItem — иконка перед
/// значением).
struct FieldPickerOption<Option: Hashable> {
    let value: Option
    let label: String
    var icon: UIImage?
}
