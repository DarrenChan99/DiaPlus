// swift-tools-version: 6.2
import PackageDescription

// The on-device brain for DiaPlus: a socket-activated helper that runs Qwen3.5-4B (MLX) for tab skills.
let package = Package(
    name: "diaplus-agent",
    platforms: [.macOS(.v26)],
    dependencies: [
        // Same pins as Task-Stack (Cosmo), whose weights we share.
        .package(url: "https://github.com/ml-explore/mlx-swift-lm", .upToNextMinor(from: "3.33.0"), traits: []),
        .package(url: "https://github.com/huggingface/swift-huggingface", from: "0.9.0"),
        .package(url: "https://github.com/huggingface/swift-transformers", from: "1.3.0"),
    ],
    targets: [
        .executableTarget(name: "diaplus-agent", dependencies: [
            .product(name: "MLXLLM", package: "mlx-swift-lm"),
            .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
            .product(name: "MLXHuggingFace", package: "mlx-swift-lm"),
            .product(name: "HuggingFace", package: "swift-huggingface"),
            .product(name: "Tokenizers", package: "swift-transformers"),
        ]),
    ]
)
