import OSLog

extension Logger {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.mrnh.universal01"

    /// Messages about storing and changing notes.
    static let notes = Logger(subsystem: subsystem, category: "Notes")

    /// Messages about the training data.
    static let training = Logger(subsystem: subsystem, category: "Training")
}
