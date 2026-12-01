import Foundation
import HuggingFace
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers

// Copied from Task-Stack's CosmoCore/LLM (LocalModel.swift, AsyncGate.swift), trimmed to what the agent needs.

/// The local Qwen model. Loads on first use, unloads after `idleSeconds` so an idle agent holds no weights.
/// One generation at a time.
actor LocalModel {
    static let shared = LocalModel()
    static let modelID = "mlx-community/Qwen3.5-4B-MLX-4bit"

    var idleSeconds: Double = 60
    private var container: ModelContainer?
    private var loading: Task<ModelContainer, Error>?
    private var unloadTask: Task<Void, Never>?
    private let gate = AsyncGate()
    private var inFlight = 0

    /// ponytail: weights are shared with Cosmo (Task-Stack) so the 2.9 GB isn't duplicated. If Cosmo goes away,
    /// point this at Application Support/diaplus/models and download there.
    static var cacheDir: URL { URL.applicationSupportDirectory.appending(path: "Cosmo/models") }

    struct NotDownloaded: Error, CustomStringConvertible {
        var description: String { "Model weights not found in \(LocalModel.cacheDir.path)" }
    }

    /// True once the weights are on disk (HubCache layout: models--org--name/snapshots/<rev>/model.safetensors).
    nonisolated static var isDownloaded: Bool {
        let snaps = cacheDir.appending(path: "models--" + modelID.replacingOccurrences(of: "/", with: "--") + "/snapshots")
        let revs = (try? FileManager.default.contentsOfDirectory(atPath: snaps.path)) ?? []
        return revs.contains { FileManager.default.fileExists(atPath: snaps.appending(path: "\($0)/model.safetensors").path) }
    }

    func unload() {
        loading?.cancel()
        loading = nil
        container = nil
        MLX.Memory.clearCache()
    }

    private func loaded() async throws -> ModelContainer {
        if let container { return container }
        if let loading { return try await loading.value }
        // The helper never downloads 3 GB on its own; Cosmo (or a future Settings button) owns that.
        guard Self.isDownloaded else { throw NotDownloaded() }
        let task = Task { () throws -> ModelContainer in
            let hub = HubClient(host: HubClient.defaultHost, tokenProvider: .none, cache: HubCache(cacheDirectory: Self.cacheDir))
            return try await LLMModelFactory.shared.loadContainer(
                from: #hubDownloader(hub), using: #huggingFaceTokenizerLoader(),
                configuration: ModelConfiguration(id: Self.modelID)
            ) { _ in }
        }
        loading = task
        do {
            let c = try await task.value
            container = c
            loading = nil
            if inFlight == 0 { scheduleUnload() }
            return c
        } catch {
            loading = nil
            throw error
        }
    }

    private func scheduleUnload() {
        unloadTask?.cancel()
        let secs = idleSeconds
        unloadTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(secs))
            guard !Task.isCancelled else { return }
            await self?.unload()
        }
    }

    /// One greedy completion. `thinking` toggles Qwen's reasoning block (off: latency-bound).
    func generate(system: String, prompt: String, thinking: Bool = false, maxTokens: Int = 512) async throws -> String {
        inFlight += 1
        unloadTask?.cancel()
        defer {
            inFlight -= 1
            if inFlight == 0 { scheduleUnload() }
        }
        return try await gate.run {
            try await self.oneCall(system: system, prompt: prompt, thinking: thinking, maxTokens: maxTokens)
        }
    }

    private func oneCall(system: String, prompt: String, thinking: Bool, maxTokens: Int) async throws -> String {
        let c = try await loaded()
        let input = UserInput(chat: [.system(system), .user(prompt)], additionalContext: ["enable_thinking": thinking])
        let lm = try await c.prepare(input: input)
        var out = ""
        for await g in try await c.generate(input: lm, parameters: GenerateParameters(maxTokens: maxTokens, temperature: 0)) {
            if case .chunk(let s) = g { out += s }
            try Task.checkCancellation()
        }
        return out
    }
}

/// One holder at a time, FIFO.
actor AsyncGate {
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func run<T: Sendable>(_ body: @Sendable () async throws -> T) async rethrows -> T {
        if busy {
            await withCheckedContinuation { waiters.append($0) }
        } else {
            busy = true
        }
        defer { if waiters.isEmpty { busy = false } else { waiters.removeFirst().resume() } }
        return try await body()
    }
}

/// Model output → typed value: strip any think block / code fence, take the outermost JSON, decode.
enum ModelJSON {
    struct BadOutput: Error, CustomStringConvertible {
        let text: String
        var description: String { "Model returned no usable JSON" }
    }

    static func extract(_ text: String) -> String? {
        var t = text
        if let end = t.range(of: "</think>") { t = String(t[end.upperBound...]) }
        guard let start = t.firstIndex(where: { $0 == "{" || $0 == "[" }) else { return nil }
        let close: Character = t[start] == "{" ? "}" : "]"
        guard let end = t.lastIndex(of: close), end > start else { return nil }
        return String(t[start...end])
    }

    static func decode<T: Decodable>(_ type: T.Type, attempts: Int = 2,
                                     _ generate: () async throws -> String) async throws -> T {
        var last = ""
        for _ in 0..<attempts {
            last = try await generate()
            if let json = extract(last), let v = try? JSONDecoder().decode(T.self, from: Data(json.utf8)) { return v }
        }
        throw BadOutput(text: last)
    }
}
