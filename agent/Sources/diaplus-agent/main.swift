import Foundation

/// One request line → one reply line. Never throws: errors become {"error": "..."}.
func handle(_ line: Data) async -> Data {
    let reply: [String: Any]
    do {
        let req = try JSONDecoder().decode(Request.self, from: line)
        guard let skill = skills[req.skill] else { throw Msg("unknown skill \(req.skill)") }
        let actions = try await skill(req)
        reply = ["actions": try JSONSerialization.jsonObject(with: JSONEncoder().encode(actions))]
    } catch {
        reply = ["error": String(describing: error)]
    }
    var out = (try? JSONSerialization.data(withJSONObject: reply)) ?? Data(#"{"error":"encode"}"#.utf8)
    out.append(0x0A)
    return out
}

struct Msg: Error, CustomStringConvertible { var description: String; init(_ s: String) { description = s } }

func selftest() -> Int32 {
    var failed = 0
    func check(_ ok: Bool, _ what: String) { print(ok ? "ok   \(what)" : "FAIL \(what)"); if !ok { failed += 1 } }
    let tabs = (1...6).map { Tab(id: $0, title: "t\($0)", host: "h", path: "/") }
    let req = Request(skill: "organize", tabs: tabs, groups: [ExistingGroup(title: "School", count: 4)])
    let prefs = ["School", "AI", "Fun"]
    func plan(_ gs: [(String, [Int])]) -> Plan { Plan(groups: gs.map { Plan.G(name: $0.0, tabs: $0.1) }) }

    let a = validate(plan([("school", [1, 99]), ("AI", [1, 2]), ("Finance stuff here now extra", [3, 4]),
                           ("Cooking", [5]), ("Empty", [])]), req, prefNames: prefs)
    check(a.first == Action(type: "group", title: "School", tabs: [1], existing: true),
          "unknown id dropped, existing group matched case-insensitively")
    check(a.contains(Action(type: "group", title: "AI", tabs: [2], existing: false)), "duplicate id dropped; preference group may be small")
    check(a.contains(Action(type: "group", title: "Others", tabs: [3, 4, 5], existing: false)), "small new groups fold into Others")
    check(!a.contains { $0.tabs.contains(6) }, "tabs the model left out stay loose")
    check(a.count == 3, "no empty groups (got \(a.map(\.title)))")

    let b = validate(plan([("Finance project report", [3, 4, 5])]), req, prefNames: prefs)
    check(b == [Action(type: "group", title: "Finance project report", tabs: [3, 4, 5], existing: false)], "new group with 3 tabs kept")
    let c = validate(plan([("One two three four five six", [1, 2, 3])]), req, prefNames: prefs)
    check(c.first?.title == "One two three four", "names trimmed to 4 words")
    let d = validate(plan([("Misc", [6])]), Request(skill: "organize", tabs: tabs, groups: [ExistingGroup(title: "Others", count: 2)]),
                     prefNames: prefs)
    check(d == [Action(type: "group", title: "Others", tabs: [6], existing: true)], "folds into an existing Others group")

    check(Prefs.groupNames(Prefs.seed) == ["School", "BWSI", "Robotics", "AI", "Self-growth", "Fun"], "preference group names parsed")
    check(ModelJSON.extract("```json\n{\"groups\":[]}\n```") == "{\"groups\":[]}", "JSON extracted from a code fence")
    return failed == 0 ? 0 : 1
}

let args = CommandLine.arguments.dropFirst()
if args.first == "--selftest" {
    exit(selftest())
} else if args.first == "--stdin" {
    // Dev: `echo '{"skill":"organize",...}' | diaplus-agent --stdin`
    // One request per line; later lines show warm latency.
    for line in FileHandle.standardInput.readDataToEndOfFile().split(separator: 0x0A) {
        let t = ContinuousClock.now
        FileHandle.standardOutput.write(await handle(Data(line)))
        FileHandle.standardError.write(Data("took \(ContinuousClock.now - t)\n".utf8))
    }
} else {
    Server.run()
}
