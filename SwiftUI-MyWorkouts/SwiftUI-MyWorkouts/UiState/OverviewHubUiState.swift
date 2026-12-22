import SharedKit
import SwiftUI

// MARK: - UiState хаба (selectedTab + visibleTabs, паритет OverviewUiState.kt)

/// UI State хаба вкладок обзора (паритет selectedTab/visibleTabs
/// OverviewUiState.kt): вкладка сбрасывается на первую видимую, когда
/// сохранённая скрыта настройками.
struct OverviewHubUiState {
    /// Видимая выбранная вкладка.
    let selectedTab: OverviewTab

    /// Вкладки, включённые в настройках (порядок enum).
    let visibleTabs: [OverviewTab]

    init(selectedTab: OverviewTab = .stats, visibleTabs: [OverviewTab] = OverviewTab.entries) {
        self.selectedTab = selectedTab
        self.visibleTabs = visibleTabs
    }
}
