extension Int32 {
    /// Уровень хитмапа 0..4.
    func clampedToHeatmapLevel() -> Int32 {
        self < 0 ? 0 : (self > 4 ? 4 : self)
    }
}
