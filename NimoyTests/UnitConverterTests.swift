@testable import Nimoy
import XCTest

@MainActor
final class UnitConverterTests: XCTestCase {
    let converter = UnitConverter.shared

    override func setUp() {
        super.setUp()
        // Reset CSS unit state
        converter.emSize = 16.0
        converter.remSize = 16.0
        converter.ppi = 96.0
    }

    // MARK: - Length

    func testKmToMeters() {
        let result = converter.convert(5, from: converter.unit(named: "km")!, to: converter.unit(named: "m")!)
        XCTAssertEqual(result, 5000, accuracy: 0.001)
    }

    func testMilesToKm() {
        let result = converter.convert(10, from: converter.unit(named: "mile")!, to: converter.unit(named: "km")!)
        XCTAssertEqual(result, 16.0934, accuracy: 0.01)
    }

    func testInchesToCm() {
        let result = converter.convert(4, from: converter.unit(named: "inch")!, to: converter.unit(named: "cm")!)
        XCTAssertEqual(result, 10.16, accuracy: 0.01)
    }

    // MARK: - Mass

    func testKgToPounds() {
        let result = converter.convert(2, from: converter.unit(named: "kg")!, to: converter.unit(named: "lb")!)
        XCTAssertEqual(result, 4.40925, accuracy: 0.01)
    }

    func testPoundsToOunces() {
        let result = converter.convert(1, from: converter.unit(named: "lb")!, to: converter.unit(named: "oz")!)
        XCTAssertEqual(result, 16, accuracy: 0.01)
    }

    // MARK: - Temperature

    func testCelsiusToFahrenheit() {
        let result = converter.convert(100, from: converter.unit(named: "celsius")!, to: converter.unit(named: "fahrenheit")!)
        XCTAssertEqual(result, 212, accuracy: 0.01)
    }

    func testFahrenheitToCelsius() {
        let result = converter.convert(32, from: converter.unit(named: "fahrenheit")!, to: converter.unit(named: "celsius")!)
        XCTAssertEqual(result, 0, accuracy: 0.01)
    }

    func testCelsiusToKelvin() {
        let result = converter.convert(0, from: converter.unit(named: "celsius")!, to: converter.unit(named: "kelvin")!)
        XCTAssertEqual(result, 273.15, accuracy: 0.01)
    }

    func testKelvinToFahrenheit() {
        let result = converter.convert(300, from: converter.unit(named: "kelvin")!, to: converter.unit(named: "fahrenheit")!)
        XCTAssertEqual(result, 80.33, accuracy: 0.01)
    }

    // MARK: - Time

    func testHoursToMinutes() {
        let result = converter.convert(2, from: converter.unit(named: "hr")!, to: converter.unit(named: "min")!)
        XCTAssertEqual(result, 120, accuracy: 0.01)
    }

    func testDaysToSeconds() {
        let result = converter.convert(1, from: converter.unit(named: "day")!, to: converter.unit(named: "s")!)
        XCTAssertEqual(result, 86400, accuracy: 0.01)
    }

    // MARK: - Data

    func testGbToMb() {
        let result = converter.convert(1, from: converter.unit(named: "gb")!, to: converter.unit(named: "mb")!)
        XCTAssertEqual(result, 1024, accuracy: 0.01)
    }

    // MARK: - Volume

    func testLitersToMilliliters() {
        let result = converter.convert(2, from: converter.unit(named: "liter")!, to: converter.unit(named: "ml")!)
        XCTAssertEqual(result, 2000, accuracy: 0.01)
    }

    func testGallonsToLiters() {
        let result = converter.convert(1, from: converter.unit(named: "gallon")!, to: converter.unit(named: "liter")!)
        XCTAssertEqual(result, 3.78541, accuracy: 0.01)
    }

    // MARK: - CSS Units

    func testPxToEm() {
        converter.emSize = 16.0
        let result = converter.convert(32, from: converter.unit(named: "px")!, to: converter.unit(named: "em")!)
        XCTAssertEqual(result, 2, accuracy: 0.01)
    }

    func testEmToPx() {
        converter.emSize = 14.0
        let result = converter.convert(2, from: converter.unit(named: "em")!, to: converter.unit(named: "px")!)
        XCTAssertEqual(result, 28, accuracy: 0.01)
    }

    func testPxToRem() {
        converter.remSize = 16.0
        let result = converter.convert(48, from: converter.unit(named: "px")!, to: converter.unit(named: "rem")!)
        XCTAssertEqual(result, 3, accuracy: 0.01)
    }

    func testPtToPx() {
        converter.ppi = 96.0
        let result = converter.convert(72, from: converter.unit(named: "point")!, to: converter.unit(named: "px")!)
        XCTAssertEqual(result, 96, accuracy: 0.01)
    }

    // MARK: - Cross-category returns NaN

    func testCrossCategoryReturnsNaN() {
        let result = converter.convert(5, from: converter.unit(named: "kg")!, to: converter.unit(named: "m")!)
        XCTAssertTrue(result.isNaN)
    }

    // MARK: - Unit lookup

    func testUnitLookupByName() {
        XCTAssertNotNil(converter.unit(named: "kg"))
        XCTAssertNotNil(converter.unit(named: "kilogram"))
    }

    func testUnitLookupByAlias() {
        XCTAssertNotNil(converter.unit(named: "kilos"))
        XCTAssertNotNil(converter.unit(named: "lbs"))
    }

    func testUnitLookupNonexistent() {
        XCTAssertNil(converter.unit(named: "nonexistent"))
    }

    func testIsUnit() {
        XCTAssertTrue(converter.isUnit("kg"))
        XCTAssertTrue(converter.isUnit("pounds"))
        XCTAssertFalse(converter.isUnit("apples"))
    }

    // MARK: - Currency symbol lookup

    func testCurrencyUnitForSymbol() {
        XCTAssertEqual(converter.currencyUnit(for: "$")?.name, "usd")
        XCTAssertEqual(converter.currencyUnit(for: "€")?.name, "eur")
        XCTAssertEqual(converter.currencyUnit(for: "£")?.name, "gbp")
        XCTAssertNil(converter.currencyUnit(for: "@"))
    }
}
