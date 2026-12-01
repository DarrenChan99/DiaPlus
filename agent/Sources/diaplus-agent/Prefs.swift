import Foundation

/// ~/Library/Application Support/diaplus/tab-preferences.md: the user edits it; the whole file goes into the prompt.
enum Prefs {
    static var url: URL { URL.applicationSupportDirectory.appending(path: "diaplus/tab-preferences.md") }

    static let seed = """
        # Groups
        School: schoology, classlink, google drive, psychsat, math/lecture videos (linear algebra, polar coordinates)
        BWSI: bwsix courseware (Python course)
        Robotics: Slack Kalipso Robotics, FRC, sim work
        AI: claude.ai, gemini
        Self-growth: metacognition, stoicism, "how to master" style videos
        Fun: entertainment YouTube, shorts, cubing (CFOP / OLL / PLL tutorials)

        # Rules
        - Group by topic, not by site (a YouTube math lecture belongs in School).
        - Projects get their own folder: when 3+ tabs are about one project (e.g. a Schoology "Finance project" tab plus
          real-world finance research tabs), make a group named after the project, even if those tabs would fit a broader group.
          The same goes for personal projects.
        - Only create a new group when at least 3 loose tabs share a theme.
        - When really unsure where a tab goes, put it in "Others".

        """

    /// The file's text, writing the seed first if it's missing.
    static func load() -> String {
        if let s = try? String(contentsOf: url, encoding: .utf8) { return s }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? seed.write(to: url, atomically: true, encoding: .utf8)
        return seed
    }

    /// Names before the ":" on each line under "# Groups".
    static func groupNames(_ text: String) -> [String] {
        var inGroups = false, names: [String] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("#") { inGroups = t.dropFirst().trimmingCharacters(in: .whitespaces).lowercased() == "groups"; continue }
            guard inGroups, let colon = t.firstIndex(of: ":") else { continue }
            let name = t[..<colon].trimmingCharacters(in: CharacterSet(charactersIn: " -*"))
            if !name.isEmpty { names.append(name) }
        }
        return names
    }
}
