import Foundation

/// The colour that tells one panel from another.
public enum Accent: String, CaseIterable, Codable, Sendable {
    case blue, orange, green, purple, red, graphite
}

/// Ready-made panel sizes, like the small, medium and large of system widgets.
public enum PanelSize: String, CaseIterable, Sendable {
    case small, medium, large
}

/// Where a panel sits on screen.
public struct PanelFrame: Equatable, Codable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Everything remembered about one panel between launches.
public struct PanelConfig: Identifiable, Equatable, Codable, Sendable {
    public var id: UUID
    public var listID: String?
    public var listTitle: String
    public var sort: SortMode
    public var filter: TaskFilter
    public var accent: Accent
    public var showsCompleted: Bool
    public var completedExpanded: Bool
    public var floatsOnTop: Bool
    public var frame: PanelFrame?

    public init(
        id: UUID = UUID(), listID: String? = nil, listTitle: String = "", sort: SortMode = .myOrder,
        filter: TaskFilter = .all, accent: Accent = .blue, showsCompleted: Bool = true, completedExpanded: Bool = false,
        floatsOnTop: Bool = false, frame: PanelFrame? = nil
    ) {
        self.id = id
        self.listID = listID
        self.listTitle = listTitle
        self.sort = sort
        self.filter = filter
        self.accent = accent
        self.showsCompleted = showsCompleted
        self.completedExpanded = completedExpanded
        self.floatsOnTop = floatsOnTop
        self.frame = frame
    }

    /// Settings saved by an older version lack the newer fields; those fall back to their defaults
    /// instead of making the whole panel unreadable.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = PanelConfig()
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? fallback.id
        listID = try values.decodeIfPresent(String.self, forKey: .listID)
        listTitle = try values.decodeIfPresent(String.self, forKey: .listTitle) ?? fallback.listTitle
        sort = try values.decodeIfPresent(SortMode.self, forKey: .sort) ?? fallback.sort
        filter = try values.decodeIfPresent(TaskFilter.self, forKey: .filter) ?? fallback.filter
        accent = try values.decodeIfPresent(Accent.self, forKey: .accent) ?? fallback.accent
        showsCompleted = try values.decodeIfPresent(Bool.self, forKey: .showsCompleted) ?? fallback.showsCompleted
        completedExpanded =
            try values.decodeIfPresent(Bool.self, forKey: .completedExpanded) ?? fallback.completedExpanded
        floatsOnTop = try values.decodeIfPresent(Bool.self, forKey: .floatsOnTop) ?? fallback.floatsOnTop
        frame = try values.decodeIfPresent(PanelFrame.self, forKey: .frame)
    }
}

/// Saves the set of panels in the user's defaults.
public struct PreferencesStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private static let panelsKey = "panels"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var panels: [PanelConfig] {
        get {
            guard let data = defaults.data(forKey: Self.panelsKey) else { return [] }
            return (try? JSONDecoder().decode([PanelConfig].self, from: data)) ?? []
        }
        nonmutating set {
            defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.panelsKey)
        }
    }

    /// The next colour not used yet, so a second panel looks different from the first.
    public static func nextAccent(after existing: [PanelConfig]) -> Accent {
        let used = Set(existing.map(\.accent))
        return Accent.allCases.first { !used.contains($0) } ?? .blue
    }
}
