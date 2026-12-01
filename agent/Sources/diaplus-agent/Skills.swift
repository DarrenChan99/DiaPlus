import Foundation

// Wire protocol: one newline-terminated JSON request per connection, one JSON reply.

struct Tab: Codable, Sendable { var id: Int; var title: String; var host: String; var path: String }
struct ExistingGroup: Codable, Sendable { var title: String; var count: Int }
struct Request: Codable, Sendable {
    var skill: String
    var tabs: [Tab]
    var groups: [ExistingGroup]?
}
/// Additive: later skills add types ("close", "suggest", "ask").
struct Action: Codable, Sendable, Equatable { var type: String; var title: String; var tabs: [Int]; var existing: Bool }

/// Groups proposed by the model, before validation.
struct Plan: Codable { struct G: Codable { var name: String; var tabs: [Int] }; var groups: [G] }

typealias Skill = @Sendable (Request) async throws -> [Action]

/// A new skill is a new entry here (plus, at most, a new action type in the dylib).
let skills: [String: Skill] = [
    "organize": { req in
        let prefs = Prefs.load()
        let plan = try await askModel(prefs: prefs, req: req)
        return validate(plan, req, prefNames: Prefs.groupNames(prefs))
    },
    // Seeds tab-preferences.md so the dylib's "Edit Tab Preferences…" has a file to open.
    "prefs": { _ in _ = Prefs.load(); return [] },
    // One new tab → an existing group, or nothing. Never creates a group for one tab.
    "place": { req in
        guard !req.tabs.isEmpty, !(req.groups ?? []).isEmpty else { return [] }
        let prefs = Prefs.load()
        let plan = try await askModel(prefs: prefs, req: req, placeOnly: true)
        return Array(validate(plan, req, prefNames: Prefs.groupNames(prefs)).filter(\.existing).prefix(1))
    },
]

func askModel(prefs: String, req: Request, placeOnly: Bool = false) async throws -> Plan {
    let existing = (req.groups ?? []).map(\.title)
    var system = """
        You sort a user's browser tabs into groups. These are the user's preferences:

        \(prefs)

        """
    if !existing.isEmpty {
        system += "Groups that already exist (use these names when a tab fits): \(existing.joined(separator: ", "))\n"
    }
    system += placeOnly
        ? "Pick an existing group only if the tab clearly fits it; otherwise answer \"none\".\n"
        : "Use the group names from the preferences exactly as written, or a new project name if the rules call for one.\n"
    system += """
        Decide each tab on its own by reading its title: what is it about? Then pick the group for that topic.
        Reply with JSON only, mapping every tab id to its group: {"1":"group name","2":"group name"}
        Use "none" for a tab that fits no group.
        """
    let prompt = "Tabs:\n" + req.tabs.map { t in
        "\(t.id). \(t.title.prefix(100)) — \(t.host)\(t.path.prefix(60))"
    }.joined(separator: "\n")
    let labels = try await ModelJSON.decode(Labels.self, attempts: 2) {
        try await LocalModel.shared.generate(system: system, prompt: prompt, thinking: false, maxTokens: 40 + 12 * req.tabs.count)
    }
    return labels.plan
}

/// What the model returns: tab id → group name (a 4B model labels tabs more reliably than it lists groups).
struct Labels: Decodable {
    var byID: [(Int, String)]
    init(from decoder: Decoder) throws {
        let d = try decoder.singleValueContainer().decode([String: String].self)
        byID = d.compactMap { k, v in Int(k).map { ($0, v) } }.sorted { $0.0 < $1.0 }
    }
    var plan: Plan {
        var order: [String] = [], ids: [String: [Int]] = [:]
        for (id, group) in byID where group.lowercased() != "none" {
            if ids[group] == nil { order.append(group) }
            ids[group, default: []].append(id)
        }
        return Plan(groups: order.map { Plan.G(name: $0, tabs: ids[$0]!) })
    }
}

/// The trust boundary for model output: only known tab ids, each once; tiny made-up groups fold into Others.
func validate(_ plan: Plan, _ req: Request, prefNames: [String]) -> [Action] {
    let known = Set(req.tabs.map(\.id))
    let existing = (req.groups ?? []).map(\.title)
    func match(_ name: String, in list: [String]) -> String? { list.first { $0.caseInsensitiveCompare(name) == .orderedSame } }
    var seen = Set<Int>(), order: [String] = [], members: [String: [Int]] = [:]
    for g in plan.groups {
        let name = g.name.split(whereSeparator: \.isWhitespace).prefix(4).joined(separator: " ")
        guard !name.isEmpty else { continue }
        let ids = g.tabs.filter { known.contains($0) && seen.insert($0).inserted }
        guard !ids.isEmpty else { continue }
        // Canonical spelling: an existing group's, then a preference's, else the model's.
        let key = match(name, in: existing) ?? match(name, in: prefNames) ?? match(name, in: order) ?? name
        if members[key] == nil { order.append(key) }
        members[key, default: []] += ids
    }
    // A made-up group needs 3+ tabs; smaller ones go to Others ("Others" itself is always allowed).
    for key in order where match(key, in: existing + prefNames + ["Others"]) == nil && members[key]!.count < 3 {
        let others = match("Others", in: existing) ?? "Others"
        if members[others] == nil { order.append(others) }
        members[others, default: []] += members.removeValue(forKey: key)!
    }
    return order.compactMap { key in
        members[key].map { Action(type: "group", title: key, tabs: $0, existing: match(key, in: existing) != nil) }
    }
}
