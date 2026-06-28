@testable import Nimoy
import XCTest

@MainActor
final class EvaluatorTests: XCTestCase {
    var evaluator: Evaluator!

    override func setUp() {
        super.setUp()
        evaluator = Evaluator()
        // Reset UnitConverter singleton state for CSS unit tests
        UnitConverter.shared.emSize = 16.0
        UnitConverter.shared.remSize = 16.0
        UnitConverter.shared.ppi = 96.0
    }

    override func tearDown() {
        evaluator = nil
        super.tearDown()
    }

    /// Helper to check number results (ignores isCurrencyConversion flag)
    private func assertNumber(
        _ result: EvaluationResult?,
        equals expected: Double,
        unitName: String? = nil,
        accuracy: Double = 0.01,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        guard let result else {
            XCTFail("Result was nil", file: file, line: line)
            return
        }
        if case let .number(value, resultUnit, _, _) = result {
            XCTAssertEqual(value, expected, accuracy: accuracy, file: file, line: line)
            if let expectedUnitName = unitName {
                XCTAssertEqual(resultUnit?.name, expectedUnitName, file: file, line: line)
            }
        } else {
            XCTFail("Expected number result, got \(result)", file: file, line: line)
        }
    }

    // MARK: - Basic Math

    func testSimpleAddition() {
        let result = evaluator.evaluate("18 + 23")
        XCTAssertEqual(result, .number(41, nil, false, false))
    }

    func testSimpleSubtraction() {
        let result = evaluator.evaluate("50 - 8")
        XCTAssertEqual(result, .number(42, nil, false, false))
    }

    func testSimpleMultiplication() {
        let result = evaluator.evaluate("6 * 7")
        XCTAssertEqual(result, .number(42, nil, false, false))
    }

    func testSimpleDivision() {
        let result = evaluator.evaluate("84 / 2")
        XCTAssertEqual(result, .number(42, nil, false, false))
    }

    // MARK: - Natural Language Operators

    func testPlusKeyword() {
        let result = evaluator.evaluate("18 plus 23")
        XCTAssertEqual(result, .number(41, nil, false, false))
    }

    func testMinusKeyword() {
        let result = evaluator.evaluate("50 minus 8")
        XCTAssertEqual(result, .number(42, nil, false, false))
    }

    func testTimesKeyword() {
        let result = evaluator.evaluate("6 times 7")
        XCTAssertEqual(result, .number(42, nil, false, false))
    }

    func testDividedByKeyword() {
        let result = evaluator.evaluate("84 divided by 2")
        XCTAssertEqual(result, .number(42, nil, false, false))
    }

    func testXAsMultiply() {
        let result = evaluator.evaluate("6 x 7")
        XCTAssertEqual(result, .number(42, nil, false, false))
    }

    // MARK: - Natural Language Stripping

    func testStripUnknownWords() {
        let result = evaluator.evaluate("18 apples + 23")
        XCTAssertEqual(result, .number(41, nil, false, false))
    }

    func testStripMultipleUnknownWords() {
        let result = evaluator.evaluate("18 apples plus 49 pears")
        XCTAssertEqual(result, .number(67, nil, false, false))
    }

    func testStripForPhrase() {
        let result = evaluator.evaluate("100 + 50 for groceries")
        XCTAssertEqual(result, .number(150, nil, false, false))
    }

    func testStripOnPhrase() {
        let result = evaluator.evaluate("200 on rent + 100")
        XCTAssertEqual(result, .number(300, nil, false, false))
    }

    // MARK: - Variables

    func testVariableAssignment() {
        let result = evaluator.evaluate("x = 42")
        XCTAssertEqual(result, .number(42, nil, false, false))
    }

    func testVariableReference() {
        _ = evaluator.evaluate("x = 42")
        let result = evaluator.evaluate("x")
        XCTAssertEqual(result, .number(42, nil, false, false))
    }

    func testVariableInExpression() {
        _ = evaluator.evaluate("x = 10")
        let result = evaluator.evaluate("x + 5")
        XCTAssertEqual(result, .number(15, nil, false, false))
    }

    // MARK: - Sum

    func testSum() {
        // Currency-bearing values sum into their common currency. USD is the
        // base currency, so $10 + $20 -> $30.
        _ = evaluator.evaluate("$10")
        _ = evaluator.evaluate("$20")
        let result = evaluator.evaluate("sum")
        // Sum returns aggregate (isAggregate = true)
        XCTAssertEqual(result, .number(30, UnitConverter.shared.unit(named: "usd"), false, true))
    }

    func testSumWithVariableReferences() {
        // Variable references contribute their value to the running section.
        _ = evaluator.evaluate("a = 5")
        _ = evaluator.evaluate("a")
        _ = evaluator.evaluate("a")
        let result = evaluator.evaluate("sum")
        XCTAssertEqual(result, .number(15, nil, false, true))
    }

    func testSumAnonymousExpressions() {
        _ = evaluator.evaluate("18 + 23") // 41
        _ = evaluator.evaluate("18 + 49") // 67
        let result = evaluator.evaluate("sum")
        // Sum returns aggregate (isAggregate = true)
        XCTAssertEqual(result, .number(108, nil, false, true))
    }

    func testSumMixedExpressionsAndVariables() {
        _ = evaluator.evaluate("x = 10")
        _ = evaluator.evaluate("20 + 5") // 25
        let result = evaluator.evaluate("sum")
        // Sum returns aggregate (isAggregate = true)
        XCTAssertEqual(result, .number(35, nil, false, true))
    }

    // MARK: - Number with Unit (no space)

    func testNumberWithUnitNoSpace() {
        let result = evaluator.evaluate("5000THB")
        // Should parse as 5000 THB
        XCTAssertNotNil(result)
        if case let .number(value, unit, _, _) = result {
            XCTAssertEqual(value, 5000)
            XCTAssertEqual(unit?.name, "thb")
        } else {
            XCTFail("Expected number with unit")
        }
    }

    func testNumberWithUnitNoSpaceInExpression() {
        let result = evaluator.evaluate("100USD + 50USD")
        // Should parse as 100 USD + 50 USD = 150 USD
        XCTAssertNotNil(result)
        if case let .number(value, _, _, _) = result {
            XCTAssertEqual(value, 150)
        } else {
            XCTFail("Expected number result")
        }
    }

    func testStripMisspelledWord() {
        // "pearsss" should be stripped like "pears"
        let result = evaluator.evaluate("18 apples plus 49 pearsss")
        XCTAssertEqual(result, .number(67, nil, false, false))
    }

    func testSumAfterStrippedExpressions() {
        _ = evaluator.evaluate("18 apples + 23") // 41
        _ = evaluator.evaluate("18 apples plus 49 pearsss") // 67
        let result = evaluator.evaluate("fruit = sum")
        // Sum returns aggregate (isAggregate = true)
        XCTAssertEqual(result, .number(108, nil, false, true))
    }

    // MARK: - Comments

    func testLineComment() {
        let result = evaluator.evaluate("// this is a comment")
        XCTAssertNil(result)
    }

    func testHashComment() {
        let result = evaluator.evaluate("# this is a heading")
        XCTAssertNil(result)
    }

    func testInlineComment() {
        let result = evaluator.evaluate("42 // the answer")
        XCTAssertEqual(result, .number(42, nil, false, false))
    }

    // MARK: - Empty Lines

    func testEmptyLine() {
        let result = evaluator.evaluate("")
        XCTAssertNil(result)
    }

    func testWhitespaceOnlyLine() {
        let result = evaluator.evaluate("   ")
        XCTAssertNil(result)
    }

    // MARK: - Unit Conversions

    func testTeaspoonConversion() {
        let result = evaluator.evaluate("30 ml in teaspoons")
        assertNumber(result, equals: 6.09, accuracy: 0.1)
    }

    func testTablespoonConversion() {
        let result = evaluator.evaluate("30 ml in tablespoons")
        assertNumber(result, equals: 2.03, accuracy: 0.1)
    }

    func testCubicMeterToLiters() {
        let result = evaluator.evaluate("6 cbm in litres")
        assertNumber(result, equals: 6000, accuracy: 1)
    }

    func testCentimetersToInches() {
        let result = evaluator.evaluate("4 cm in inches")
        assertNumber(result, equals: 1.57, accuracy: 0.01)
    }

    func testKilogramsToPounds() {
        let result = evaluator.evaluate("2 kg in pounds")
        assertNumber(result, equals: 4.41, accuracy: 0.01)
    }

    func testHoursToMinutes() {
        let result = evaluator.evaluate("15 hours in min")
        assertNumber(result, equals: 900)
    }

    // MARK: - CSS Units

    func testPixelToEm() {
        // 1em = 16px (default), so 32px -> 2em.
        let result = evaluator.evaluate("32px in em")
        assertNumber(result, equals: 2, accuracy: 0.01)
    }

    func testEmToPixel() {
        let result = evaluator.evaluate("2em in px")
        assertNumber(result, equals: 32, accuracy: 0.01)
    }

    func testCustomEmSize() {
        // Set em base to 14px, then 28px -> 2em.
        UnitConverter.shared.emSize = 14.0
        let result = evaluator.evaluate("28px in em")
        assertNumber(result, equals: 2, accuracy: 0.01)
    }

    func testPointToPixel() {
        // Default 96 ppi: 1pt = 96/72 = 1.333px
        let result = evaluator.evaluate("72 pt in px")
        assertNumber(result, equals: 96, accuracy: 1)
    }

    // MARK: - Percentage Operations

    func testPercentOff() {
        // 10% off $100 = $100 - (10% of $100) = $90
        let result = evaluator.evaluate("10% off $100")
        assertNumber(result, equals: 90, unitName: "usd", accuracy: 0.01)
    }

    func testPercentOffDecimal() {
        // 12.5% off $80 = $80 - (12.5% of $80) = $80 - $10 = $70
        let result = evaluator.evaluate("12.5% off $80")
        assertNumber(result, equals: 70, unitName: "usd", accuracy: 0.01)
    }

    func testAsPercentOf() {
        let result = evaluator.evaluate("$5 as a % of $10")
        assertNumber(result, equals: 50)
    }

    func testAsPercentOfSmaller() {
        let result = evaluator.evaluate("$25 as a % of $100")
        assertNumber(result, equals: 25)
    }

    func testReversePercentage() {
        // 20% of what is 30 → 30 / 0.2 = 150
        let result = evaluator.evaluate("20% of what is 30")
        assertNumber(result, equals: 150)
    }

    func testReversePercentageWithUnit() {
        let result = evaluator.evaluate("20% of what is 30 cm")
        assertNumber(result, equals: 150)
    }

    func testReversePercentageContributesFinalValueToSection() {
        let result = evaluator.evaluate("20% of what is 30")
        XCTAssertEqual(result, .number(150, nil, false, false))

        let sum = evaluator.evaluate("sum")
        XCTAssertEqual(sum, .number(150, nil, false, true))
    }

    // MARK: - Section Reset Behavior

    func testHeadingResetsSectionBeforeSum() {
        _ = evaluator.evaluate("10")
        _ = evaluator.evaluate("# Next section")
        _ = evaluator.evaluate("20")

        let sum = evaluator.evaluate("sum")
        XCTAssertEqual(sum, .number(20, nil, false, true))
    }

    func testSumResetsCurrentSection() {
        _ = evaluator.evaluate("10")
        let firstSum = evaluator.evaluate("sum")
        XCTAssertEqual(firstSum, .number(10, nil, false, true))

        _ = evaluator.evaluate("5")
        let secondSum = evaluator.evaluate("sum")
        XCTAssertEqual(secondSum, .number(5, nil, false, true))
    }

    // MARK: - Math Functions

    func testSquareRoot() {
        let result = evaluator.evaluate("sqrt(9)")
        assertNumber(result, equals: 3)
    }

    func testSquareRootOf() {
        let result = evaluator.evaluate("square root of 9")
        assertNumber(result, equals: 3)
    }

    func testSqrt16() {
        let result = evaluator.evaluate("sqrt(16)")
        assertNumber(result, equals: 4)
    }

    func testLogBase10() {
        let result = evaluator.evaluate("log(100)")
        assertNumber(result, equals: 2)
    }

    func testLogBase2() {
        // log base 2 of 8 = 3
        let result = evaluator.evaluate("log(2, 8)")
        assertNumber(result, equals: 3, accuracy: 0.001)
    }

    func testNaturalLog() {
        let result = evaluator.evaluate("ln(2.718281828)")
        assertNumber(result, equals: 1, accuracy: 0.001)
    }

    func testAbs() {
        let result = evaluator.evaluate("abs(-42)")
        assertNumber(result, equals: 42)
    }

    func testFloor() {
        let result = evaluator.evaluate("floor(3.7)")
        assertNumber(result, equals: 3)
    }

    func testCeil() {
        let result = evaluator.evaluate("ceil(3.2)")
        assertNumber(result, equals: 4)
    }

    func testRound() {
        let result = evaluator.evaluate("round(3.5)")
        assertNumber(result, equals: 4)
    }

    // MARK: - Trigonometry

    func testSinDegrees() {
        let result = evaluator.evaluate("sin(30°)")
        assertNumber(result, equals: 0.5, accuracy: 0.001)
    }

    func testCosDegrees() {
        let result = evaluator.evaluate("cos(60°)")
        assertNumber(result, equals: 0.5, accuracy: 0.001)
    }

    func testSinCosProduct() {
        let result = evaluator.evaluate("sin(30°) * cos(60°)")
        assertNumber(result, equals: 0.25, accuracy: 0.001)
    }

    func testTanDegrees() {
        let result = evaluator.evaluate("tan(45°)")
        assertNumber(result, equals: 1.0, accuracy: 0.001)
    }

    // MARK: - Currency Conversion Flag

    func testCurrencyConversionFlag() {
        let result = evaluator.evaluate("$100 in eur")
        if case let .number(_, _, isConversion, _) = result {
            XCTAssertTrue(isConversion)
        } else {
            XCTFail("Expected number result")
        }
    }

    func testNonCurrencyConversionNoFlag() {
        let result = evaluator.evaluate("100 cm in inches")
        if case let .number(_, _, isConversion, _) = result {
            XCTAssertFalse(isConversion)
        } else {
            XCTFail("Expected number result")
        }
    }

    // MARK: - Multiplication Symbol

    func testMultiplicationSymbol() {
        // Unicode × is tokenized as multiply.
        let result = evaluator.evaluate("6 × 7")
        XCTAssertEqual(result, .number(42, nil, false, false))
    }

    // MARK: - Division by Zero

    func testDivisionByZero() {
        // Divide-by-zero now surfaces as an error instead of NaN.
        let result = evaluator.evaluate("1 / 0")
        guard case .error = result else {
            XCTFail("Expected error result for 1 / 0, got \(String(describing: result))")
            return
        }
    }

    // MARK: - Percentage Add / Subtract

    func testPercentageAdd() {
        // 100 + 10% = 100 + (10% of 100) = 110
        let result = evaluator.evaluate("100 + 10%")
        assertNumber(result, equals: 110, accuracy: 0.001)
    }

    func testPercentageSubtract() {
        // 100 - 10% = 100 - (10% of 100) = 90
        let result = evaluator.evaluate("100 - 10%")
        assertNumber(result, equals: 90, accuracy: 0.001)
    }

    func testPercentageOf() {
        // 15% of 200 = 30
        let result = evaluator.evaluate("15% of 200")
        assertNumber(result, equals: 30, accuracy: 0.001)
    }

    // MARK: - Block Comments

    func testBlockCommentSingleLine() {
        // Code before and after /* */ on the same line should both evaluate.
        let result = evaluator.evaluate("2 + 3 /* comment */ + 5")
        assertNumber(result, equals: 10, accuracy: 0.001)
    }

    // MARK: - Malformed Input

    func testMalformedOpenParen() {
        // "(" has no math-character match in the pre-filter (containsExpression),
        // so it is treated as prose and returns nil rather than reaching the parser.
        let result = evaluator.evaluate("(")
        XCTAssertNil(result)
    }

    func testMalformedLeadingOperator() {
        // "* 3" passes the math pre-filter, reaches the parser, and now
        // surfaces as a syntax error instead of silently returning nil.
        let result = evaluator.evaluate("* 3")
        if case .error = result {
            // expected
        } else {
            XCTFail("Expected error for '* 3', got \(String(describing: result))")
        }
    }

    func testMalformedTrailingOperator() {
        // "1 +" with no right operand: the parser returns just the left
        // operand (1.0). This is graceful degradation, not an error.
        let result = evaluator.evaluate("1 +")
        assertNumber(result, equals: 1, accuracy: 0.001)
    }

    func testMalformedUnbalancedParens() {
        // ")(" contains no math-char match in the pre-filter, returns nil.
        let result = evaluator.evaluate(")(")
        XCTAssertNil(result)
    }

    func testMalformedDoubleDecimal() {
        // "1.2.3" — strict number lexing rejects the second dot; the line
        // should not crash and should not produce a misleading numeric result.
        let _ = evaluator.evaluate("1.2.3 + 1")
    }

    // MARK: - NaN / Infinity guards

    func testSqrtOfNegativeIsError() {
        let result = evaluator.evaluate("sqrt(-4)")
        if case .error = result {
            // expected
        } else {
            XCTFail("Expected error for sqrt(-4), got \(String(describing: result))")
        }
    }

    func testLogOfNegativeIsError() {
        let result = evaluator.evaluate("log(-10)")
        if case .error = result {
            // expected
        } else {
            XCTFail("Expected error for log(-10), got \(String(describing: result))")
        }
    }

    func testLnOfZeroIsError() {
        let result = evaluator.evaluate("ln(0)")
        if case .error = result {
            // expected
        } else {
            XCTFail("Expected error for ln(0), got \(String(describing: result))")
        }
    }

    func testZeroDivByZeroIsError() {
        let result = evaluator.evaluate("0 / 0")
        if case .error = result {
            // expected
        } else {
            XCTFail("Expected error for 0 / 0, got \(String(describing: result))")
        }
    }

    func testAsPercentOfZeroIsError() {
        let result = evaluator.evaluate("$5 as a % of $0")
        if case .error = result {
            // expected
        } else {
            XCTFail("Expected error for $5 as a % of $0, got \(String(describing: result))")
        }
    }

    // MARK: - Percentage edge cases

    func testPercentOfZero() {
        // 10% of 0 = 0 (valid, not an error)
        let result = evaluator.evaluate("10% of 0")
        assertNumber(result, equals: 0, accuracy: 0.001)
    }

    func testZeroPercentOff() {
        // 0% off $100 = $100
        let result = evaluator.evaluate("0% off $100")
        assertNumber(result, equals: 100, accuracy: 0.001)
    }

    func testHundredPercentOff() {
        // 100% off $100 = $0
        let result = evaluator.evaluate("100% off $100")
        assertNumber(result, equals: 0, accuracy: 0.001)
    }

    // MARK: - Comments and empty input still return nil (not error)

    func testEmptyStillReturnsNil() {
        XCTAssertNil(evaluator.evaluate(""))
        XCTAssertNil(evaluator.evaluate("   "))
    }

    func testCommentStillReturnsNil() {
        XCTAssertNil(evaluator.evaluate("// comment"))
        XCTAssertNil(evaluator.evaluate("# heading"))
    }

    func testPureTextReturnsNil() {
        // No math symbols -> treated as prose, returns nil (not an error).
        XCTAssertNil(evaluator.evaluate("hello world"))
    }
}
