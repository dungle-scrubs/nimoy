@testable import Nimoy
import XCTest

@MainActor
final class CryptoServiceTests: XCTestCase {
    func testIsCryptoKnownSymbols() {
        // nonisolated call — can run from any context
        XCTAssertTrue(CryptoPriceCache.shared.isCrypto("BTC"))
        XCTAssertTrue(CryptoPriceCache.shared.isCrypto("btc"))
        XCTAssertTrue(CryptoPriceCache.shared.isCrypto("eth"))
        XCTAssertTrue(CryptoPriceCache.shared.isCrypto("doge"))
        XCTAssertTrue(CryptoPriceCache.shared.isCrypto("sol"))
    }

    func testIsCryptoUnknownSymbol() {
        XCTAssertFalse(CryptoPriceCache.shared.isCrypto("NOTACOIN"))
        XCTAssertFalse(CryptoPriceCache.shared.isCrypto(""))
        XCTAssertFalse(CryptoPriceCache.shared.isCrypto("nimoy"))
    }

    func testGetSymbolKnown() {
        XCTAssertEqual(CryptoPriceCache.shared.getSymbol("btc"), "₿")
        XCTAssertEqual(CryptoPriceCache.shared.getSymbol("eth"), "Ξ")
        XCTAssertEqual(CryptoPriceCache.shared.getSymbol("sol"), "◎")
    }

    func testGetSymbolUnknownDefaultsToUppercase() {
        // Unknown tokens fall back to uppercased input.
        XCTAssertEqual(CryptoPriceCache.shared.getSymbol("foobar"), "FOOBAR")
        XCTAssertEqual(CryptoPriceCache.shared.getSymbol("XYZ"), "XYZ")
    }

    func testIsFetchingUnknownReturnsFalse() {
        // A token we've never fetched should not report as fetching.
        XCTAssertFalse(CryptoPriceCache.shared.isFetching("never_fetched_token_xyz"))
    }

    func testConvertToFromUSDRoundtrip() throws {
        // convertToUSD / convertFromUSD are inverses when a price is known.
        // We can't guarantee a cached price for a real token in CI, so this is
        // a smoke test: if either returns nil, we skip; if both return, they
        // must be consistent.
        guard let usd = CryptoPriceCache.shared.convertToUSD(amount: 2.0, crypto: "btc"),
              let back = CryptoPriceCache.shared.convertFromUSD(usdAmount: usd, crypto: "btc")
        else {
            throw XCTSkip("No BTC price cached in this environment")
        }
        XCTAssertEqual(back, 2.0, accuracy: 0.0001)
    }
}

@MainActor
final class CurrencyServiceTests: XCTestCase {
    func testGetRateUSD() {
        // USD is always 1.0 by definition, even before any network fetch.
        XCTAssertEqual(CurrencyRateCache.shared.getRate("usd"), 1.0)
        XCTAssertEqual(CurrencyRateCache.shared.getRate("USD"), 1.0)
    }

    func testGetRateUnknownIsNilBeforeFetch() {
        // Unknown currency before the cache loads returns nil.
        XCTAssertNil(CurrencyRateCache.shared.getRate("nonexistent_xyz"))
    }

    func testConvertSameCurrencyIsIdentity() {
        // Converting a currency to itself is a no-op regardless of cache state.
        XCTAssertEqual(CurrencyRateCache.shared.convert(100, from: "usd", to: "usd"), 100)
        XCTAssertEqual(CurrencyRateCache.shared.convert(100, from: "eur", to: "eur"), 100)
        XCTAssertEqual(CurrencyRateCache.shared.convert(100, from: "EUR", to: "eur"), 100)
    }

    func testConvertUnknownReturnsNil() {
        // An unknown currency pair can't convert → nil (falls back to static
        // factors in UnitConverter, but the cache itself returns nil).
        XCTAssertNil(CurrencyRateCache.shared.convert(100, from: "usd", to: "nonexistent_xyz"))
    }

    func testHasRatesIsBoolean() {
        // Smoke test: hasRates() returns a Bool and doesn't crash.
        _ = CurrencyRateCache.shared.hasRates()
    }

    func testLastFetchIsNotNilAfterLoadOrInitiallyNil() {
        // lastFetch is nil before first successful fetch, set after. Just
        // verify it doesn't crash and is a Date? we can read.
        let _: Date? = CurrencyRateCache.shared.lastFetch
    }
}
