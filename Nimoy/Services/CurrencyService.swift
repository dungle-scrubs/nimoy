import Foundation
import os.log

private let logger = Logger(subsystem: "com.nimoy.app", category: "CurrencyRateCache")

/// Caches fiat exchange rates (base: USD).
///
/// Mutated on the main actor only (fetch completions hop to `DispatchQueue.main`
/// before touching `rates`/`lastFetch`), and read only from the evaluator which
/// runs on the main actor. `@MainActor` makes that invariant explicit and
/// eliminates the previous `NSLock`.
@MainActor
final class CurrencyRateCache {
    static let shared = CurrencyRateCache()

    // Rates as: how many USD is 1 unit of currency worth
    private var rates: [String: Double] = [:]
    private(set) var lastFetch: Date?
    private var isFetching = false
    private var refreshTimer: Timer?

    private static let cacheURL: URL? = {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Nimoy", isDirectory: true)
            .appendingPathComponent("currency-rates.json")
    }()

    private struct PersistedCache: Codable {
        let rates: [String: Double]
        let lastFetch: Date
    }

    private init() {
        // Load persisted rates (if any) so an offline relaunch isn't empty.
        loadFromDisk()
        // Load async at startup
        refreshRatesAsync()
        // Refresh every 60 seconds
        startRefreshTimer()
    }

    private func startRefreshTimer() {
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshRatesAsync() }
        }
    }

    func isLoading() -> Bool {
        isFetching && rates.isEmpty
    }

    func hasRates() -> Bool {
        !rates.isEmpty
    }

    /// Human-readable staleness indicator for the UI.
    /// Returns nil when no successful fetch has occurred yet.
    var stalenessDescription: String? {
        guard let lastFetch else { return nil }
        let age = Date().timeIntervalSince(lastFetch)
        if age < 60 {
            return "Live rates"
        } else if age < 3600 {
            let mins = Int(age / 60)
            return "Rates from \(mins) min ago"
        } else {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .short
            return "Rates from \(formatter.localizedString(for: lastFetch, relativeTo: Date()))"
        }
    }

    func getRate(_ currency: String) -> Double? {
        let cur = currency.lowercased()
        if cur == "usd" { return 1.0 }
        return rates[cur]
    }

    func convert(_ amount: Double, from: String, to: String) -> Double? {
        let fromCur = from.lowercased()
        let toCur = to.lowercased()

        if fromCur == toCur { return amount }

        // Get rate: how many USD is 1 unit worth
        let fromRate: Double?
        let toRate: Double?

        if fromCur == "usd" {
            fromRate = 1.0
        } else {
            fromRate = rates[fromCur]
        }

        if toCur == "usd" {
            toRate = 1.0
        } else {
            toRate = rates[toCur]
        }

        guard let fromR = fromRate, let toR = toRate, toR > 0 else {
            return nil
        }

        // Convert: amount * (USD per 1 from) / (USD per 1 to)
        return amount * fromR / toR
    }

    private func refreshRatesAsync() {
        if isFetching {
            return
        }
        isFetching = true

        // Using frankfurter.app - free, no API key, reliable
        let urlString = "https://api.frankfurter.app/latest?from=USD"
        guard let url = URL(string: urlString) else {
            isFetching = false
            return
        }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            Task { @MainActor in
                guard let self else { return }
                defer { self.isFetching = false }

                guard let data = data, error == nil else {
                    logger.error("Currency API error: \(error?.localizedDescription ?? "unknown")")
                    return
                }
                self.parseRates(data: data)
            }
        }.resume()
    }

    private func parseRates(data: Data) {
        do {
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let ratesDict = json["rates"] as? [String: Double]
            {
                var newRates: [String: Double] = [:]

                // API returns: how many X per 1 USD (e.g., THB: 34 means 1 USD = 34 THB)
                // We want: how many USD per 1 X (e.g., THB: 0.029 means 1 THB = 0.029 USD)
                for (currency, rate) in ratesDict {
                    if rate > 0 {
                        newRates[currency.lowercased()] = 1.0 / rate
                    }
                }

                rates = newRates
                lastFetch = Date()
                saveToDisk()
                logger.info("Currency rates loaded: \(newRates.count) currencies")
            }
        } catch {
            logger.error("Failed to parse currency rates: \(error.localizedDescription)")
        }
    }

    // MARK: - Persistence (last-good cache for offline relaunch)

    private func loadFromDisk() {
        guard let url = Self.cacheURL,
              let data = try? Data(contentsOf: url) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let cached = try? decoder.decode(PersistedCache.self, from: data) else { return }
        rates = cached.rates
        lastFetch = cached.lastFetch
        logger.info("Loaded \(cached.rates.count) persisted currency rates from disk")
    }

    private func saveToDisk() {
        guard let url = Self.cacheURL else { return }
        let entry = PersistedCache(rates: rates, lastFetch: lastFetch ?? Date())
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        // Ensure the parent directory exists.
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? encoder.encode(entry) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
