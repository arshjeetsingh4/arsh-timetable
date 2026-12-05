import AppIntents
import WidgetKit

/// Runs when a tick button on a widget is tapped. Works without opening the app.
struct ToggleTickIntent: AppIntent {
    static var title: LocalizedStringResource = "Tick a timetable block"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Date")
    var date: String

    @Parameter(title: "Start minute")
    var start: Int

    init() {}

    init(date: String, start: Int) {
        self.date = date
        self.start = start
    }

    func perform() async throws -> some IntentResult {
        TickSync.toggle(date, start)
        WidgetCenter.shared.reloadAllTimelines()
        _ = await TickSync.push()
        return .result()
    }
}
