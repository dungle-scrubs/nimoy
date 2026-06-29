import Foundation
import os.log

private let logger = Logger(subsystem: "com.nimoy.app", category: "MLXProvider")

/// MLX Provider - runs models via mlx_lm CLI
class MLXProvider: LLMProvider {
    static let shared = MLXProvider()
    static let defaultModel = "mlx-community/Qwen2.5-1.5B-Instruct-4bit"

    var isAvailable: Bool {
        get async {
            let result = await Task.detached { self.checkAvailability() }.value
            logger.info("MLX isAvailable check: \(result.available), path: \(result.path ?? "not found")")
            return result.available
        }
    }

    /// Check availability with detailed info
    func checkAvailability() -> (available: Bool, path: String?, error: String?) {
        guard let path = resolveMLXExecutable() else {
            return (false, nil, "mlx_lm.generate not found in PATH. Install with: pip install mlx-lm")
        }
        return (true, path, nil)
    }

    /// Test the MLX provider with a simple prompt
    func test() async -> (success: Bool, output: String, error: String?) {
        logger.info("Starting MLX test...")

        // First check availability
        let availability = checkAvailability()
        guard availability.available else {
            let err = "MLX not available: \(availability.error ?? "unknown error")"
            logger.error("\(err)")
            return (false, "", err)
        }
        logger.info("MLX found at: \(availability.path ?? "unknown")")

        // Try a simple generation
        do {
            let result = try await complete(
                prompt: "What is 2+2? Answer with just the number.",
                systemPrompt: nil,
                maxTokens: 10,
                temperature: 0.1
            )
            logger.info("MLX test succeeded, output: \(result)")
            return (true, result, nil)
        } catch {
            let err = "MLX test failed: \(error.localizedDescription)"
            logger.error("\(err)")
            return (false, "", err)
        }
    }

    func complete(
        prompt: String,
        systemPrompt: String?,
        maxTokens: Int,
        temperature: Double
    ) async throws -> String {
        let model = UserDefaults.standard.string(forKey: "mlx_model") ?? Self.defaultModel
        logger.info("MLX complete called - model: \(model), maxTokens: \(maxTokens)")

        var fullPrompt = ""
        if let system = systemPrompt {
            fullPrompt = "System: \(system)\n\nUser: \(prompt)\n\nAssistant:"
        } else {
            fullPrompt = prompt
        }

        // Write prompt to temp file to avoid shell escaping issues
        let tempFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("nimoy_prompt_\(UUID().uuidString).txt")
        try fullPrompt.write(to: tempFile, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: tempFile) }

        logger.info("Wrote prompt to temp file: \(tempFile.path)")

        // Pass arguments as a proper argv array — no shell interpolation — so a
        // malicious mlx_model value cannot inject into the command.
        // Note: Process.arguments are the args *after* the executable; the
        // executable name is NOT included (unlike exec/argv convention).
        let arguments = [
            "--model", model,
            "--prompt", fullPrompt,
            "--max-tokens", String(maxTokens),
        ]

        logger.info("Executing mlx_lm.generate --model \"\(model)\" --max-tokens \(maxTokens)")

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global().async {
                do {
                    let (stdout, stderr, exitCode) = try self.runMLX(arguments: arguments)

                    logger
                        .info(
                            "MLX command completed - exitCode: \(exitCode), stdout length: \(stdout.count), stderr length: \(stderr.count)"
                        )

                    if !stderr.isEmpty {
                        logger.warning("MLX stderr: \(stderr)")
                    }

                    if exitCode != 0 {
                        let errorMsg = stderr.isEmpty ? "Command failed with exit code \(exitCode)" : stderr
                        logger.error("MLX command failed: \(errorMsg)")
                        continuation.resume(throwing: MLXError.commandFailed(exitCode: exitCode, stderr: errorMsg))
                        return
                    }

                    if stdout.isEmpty {
                        logger.error("MLX returned empty output")
                        continuation.resume(throwing: MLXError.emptyOutput)
                        return
                    }

                    logger.debug("MLX raw output: \(stdout)")

                    // Extract text between ========== markers
                    let result = self.extractResponse(from: stdout)

                    if result.isEmpty {
                        logger.error("MLX extractResponse returned empty - raw output was: \(stdout.prefix(500))")
                        continuation.resume(throwing: MLXError.parseError(rawOutput: String(stdout.prefix(500))))
                        return
                    }

                    logger.info("MLX generation successful, result length: \(result.count)")
                    continuation.resume(returning: result)
                } catch let error as MLXError {
                    continuation.resume(throwing: error)
                } catch {
                    logger.error("MLX shell error: \(error.localizedDescription)")
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Testing shim for the private `extractResponse`. Mirrors its behavior so
    /// the marker-extraction logic can be unit-tested without running a model.
    func extractResponseForTesting(from output: String) -> String {
        extractResponse(from: output)
    }

    /// Extract response text from mlx_lm output (between ========== markers)
    private func extractResponse(from output: String) -> String {
        let marker = "=========="
        let components = output.components(separatedBy: marker)

        logger.debug("extractResponse: found \(components.count) components separated by marker")

        // Response is between first and second marker
        if components.count >= 2 {
            let result = components[1].trimmingCharacters(in: .whitespacesAndNewlines)
            logger.debug("extractResponse: extracted from between markers, length: \(result.count)")
            return result
        }

        // Fallback: return everything after first marker
        if let range = output.range(of: marker) {
            let afterMarker = String(output[range.upperBound...])
            // Remove the closing marker and stats if present
            if let endRange = afterMarker.range(of: marker) {
                let result = String(afterMarker[..<endRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                logger.debug("extractResponse: fallback extraction, length: \(result.count)")
                return result
            }
            let result = afterMarker.trimmingCharacters(in: .whitespacesAndNewlines)
            logger.debug("extractResponse: after-marker fallback, length: \(result.count)")
            return result
        }

        // Last resort: return trimmed output
        logger.debug("extractResponse: no markers found, returning raw output")
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Resolve the `mlx_lm.generate` executable path (no shell). Used to set
    /// `launchPath` directly so arguments are never passed through a shell.
    private func resolveMLXExecutable() -> String? {
        // Honor a configured override first.
        if let configured = ProcessInfo.processInfo.environment["MLX_LM_GENERATE"],
           FileManager.default.isExecutableFile(atPath: configured)
        {
            return configured
        }

        let homeDir = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "/opt/homebrew/bin/mlx_lm.generate",
            "/usr/local/bin/mlx_lm.generate",
            "\(homeDir)/.pyenv/shims/mlx_lm.generate",
            "\(homeDir)/.pyenv/bin/mlx_lm.generate",
            "\(homeDir)/.local/bin/mlx_lm.generate",
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Run `mlx_lm.generate` with the given argv, returning stdout/stderr/exit.
    /// Arguments are passed as a real argv array — never a shell string — so
    /// user-controlled values (e.g. the model name) cannot inject commands.
    private func runMLX(arguments: [String]) throws -> (stdout: String, stderr: String, exitCode: Int32) {
        guard let executable = resolveMLXExecutable() else {
            throw MLXError.commandFailed(
                exitCode: 127,
                stderr: "mlx_lm.generate not found in PATH. Install with: pip install mlx-lm"
            )
        }

        let task = Process()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()

        task.standardOutput = stdoutPipe
        task.standardError = stderrPipe
        task.arguments = arguments
        task.executableURL = URL(fileURLWithPath: executable)

        // Build environment with common paths for pyenv, local installs, etc.
        var env = ProcessInfo.processInfo.environment
        let homeDir = FileManager.default.homeDirectoryForCurrentUser.path
        let additionalPaths = [
            "\(homeDir)/.pyenv/shims",
            "\(homeDir)/.pyenv/bin",
            "\(homeDir)/.local/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
        ]
        let currentPath = env["PATH"] ?? "/usr/bin:/bin"
        env["PATH"] = additionalPaths.joined(separator: ":") + ":" + currentPath
        task.environment = env

        logger.debug("Executable: \(executable), PATH: \(env["PATH"] ?? "nil")")

        let readGroup = DispatchGroup()
        var stdoutData = Data()
        var stderrData = Data()

        readGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            readGroup.leave()
        }

        readGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            readGroup.leave()
        }

        try task.run()

        // Close local write ends so background readers get EOF when the child exits.
        stdoutPipe.fileHandleForWriting.closeFile()
        stderrPipe.fileHandleForWriting.closeFile()

        task.waitUntilExit()
        readGroup.wait()

        let stdout = String(data: stdoutData, encoding: .utf8) ?? ""
        let stderr = String(data: stderrData, encoding: .utf8) ?? ""

        return (stdout, stderr, task.terminationStatus)
    }
}

// MARK: - MLX Errors

enum MLXError: Error, LocalizedError {
    case commandFailed(exitCode: Int32, stderr: String)
    case emptyOutput
    case parseError(rawOutput: String)
    case notAvailable(reason: String)

    var errorDescription: String? {
        switch self {
        case let .commandFailed(exitCode, stderr):
            "MLX command failed (exit \(exitCode)): \(stderr)"
        case .emptyOutput:
            "MLX returned empty output"
        case let .parseError(rawOutput):
            "Failed to parse MLX output: \(rawOutput)"
        case let .notAvailable(reason):
            "MLX not available: \(reason)"
        }
    }
}
