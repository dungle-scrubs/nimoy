@testable import Nimoy
import XCTest

final class TokenizerTests: XCTestCase {
    private func tokenize(_ input: String) -> [Token] {
        Tokenizer(input).tokenize()
    }

    // MARK: - Basic operators

    func testPlusMinusMultiplyDivide() {
        let tokens = tokenize("1 + 2 - 3 * 4 / 5")
        XCTAssertEqual(tokens, [
            .number(1), .plus, .number(2), .minus,
            .number(3), .multiply, .number(4), .divide, .number(5), .eof,
        ])
    }

    func testPowerPercentParensEquals() {
        let tokens = tokenize("2 ^ 3 % ( 4 ) = x")
        XCTAssertEqual(tokens, [
            .number(2), .power, .number(3), .percent,
            .leftParen, .number(4), .rightParen, .equals, .identifier("x"), .eof,
        ])
    }

    // MARK: - Number lexing

    func testInteger() {
        XCTAssertEqual(tokenize("42"), [.number(42), .eof])
    }

    func testDecimal() {
        XCTAssertEqual(tokenize("3.14"), [.number(3.14), .eof])
    }

    func testThousandsSeparator() {
        XCTAssertEqual(tokenize("1,000"), [.number(1000), .eof])
    }

    func testUnderscoreSeparator() {
        XCTAssertEqual(tokenize("1_000"), [.number(1000), .eof])
    }

    func testCommaBetweenNumbersInArgs() {
        // Comma between digits separated by space should produce a comma token
        let tokens = tokenize("2, 8")
        XCTAssertEqual(tokens, [.number(2), .comma, .number(8), .eof])
    }

    // MARK: - Currency

    func testDollarCurrency() {
        XCTAssertEqual(tokenize("$100"), [.currency("$", 100), .eof])
    }

    func testEuroCurrency() {
        XCTAssertEqual(tokenize("€50"), [.currency("€", 50), .eof])
    }

    // MARK: - Keywords

    func testPlusKeyword() {
        XCTAssertEqual(tokenize("plus"), [.plus, .eof])
    }

    func testMinusKeyword() {
        XCTAssertEqual(tokenize("minus"), [.minus, .eof])
    }

    func testTimesKeyword() {
        XCTAssertEqual(tokenize("times"), [.multiply, .eof])
    }

    func testDividedKeyword() {
        XCTAssertEqual(tokenize("divided"), [.divide, .eof])
    }

    func testOverKeyword() {
        XCTAssertEqual(tokenize("over"), [.divide, .eof])
    }

    func testSquaredKeyword() {
        XCTAssertEqual(tokenize("squared"), [.power, .number(2), .eof])
    }

    func testCubedKeyword() {
        XCTAssertEqual(tokenize("cubed"), [.power, .number(3), .eof])
    }

    func testHalfKeyword() {
        XCTAssertEqual(tokenize("half"), [.number(0.5), .multiply, .eof])
    }

    func testToKeyword() {
        XCTAssertEqual(tokenize("to"), [.to, .eof])
    }

    func testOfKeyword() {
        XCTAssertEqual(tokenize("of"), [.of, .eof])
    }

    func testOffKeyword() {
        XCTAssertEqual(tokenize("off"), [.off, .eof])
    }

    // MARK: - Functions

    func testSqrtFunction() {
        XCTAssertEqual(tokenize("sqrt"), [.function("sqrt"), .eof])
    }

    func testSinFunction() {
        XCTAssertEqual(tokenize("sin"), [.function("sin"), .eof])
    }

    func testLogFunction() {
        XCTAssertEqual(tokenize("log"), [.function("log"), .eof])
    }

    // MARK: - Degree symbol

    func testDegreeSymbol() {
        let tokens = tokenize("30°")
        XCTAssertEqual(tokens, [.number(30), .identifier("deg"), .eof])
    }

    // MARK: - Unicode multiplication

    func testUnicodeMultiply() {
        let tokens = tokenize("×")
        XCTAssertEqual(tokens, [.multiply, .eof])
    }

    // MARK: - Unknown characters

    func testUnknownCharSkipped() {
        let tokens = tokenize("1 @ 2")
        XCTAssertEqual(tokens, [.number(1), .number(2), .eof])
    }
}

final class ParserTests: XCTestCase {
    private func parse(_ input: String) -> ASTNode? {
        let tokens = Tokenizer(input).tokenize()
        return Parser(tokens).parse()
    }

    // MARK: - Basic expressions

    func testSimpleAddition() {
        XCTAssertEqual(parse("1 + 2"), .binaryOp(.number(1), .add, .number(2)))
    }

    func testOperatorPrecedence() {
        // 1 + 2 * 3 -> 1 + (2 * 3)
        let mul = .binaryOp(.number(2), .multiply, .number(3)) as ASTNode
        XCTAssertEqual(parse("1 + 2 * 3"), .binaryOp(.number(1), .add, mul))
    }

    func testPowerPrecedence() {
        // 2 * 3 ^ 4 -> 2 * (3 ^ 4)
        let pow = .binaryOp(.number(3), .power, .number(4)) as ASTNode
        XCTAssertEqual(parse("2 * 3 ^ 4"), .binaryOp(.number(2), .multiply, pow))
    }

    func testParentheses() {
        // (1 + 2) * 3
        let add = .binaryOp(.number(1), .add, .number(2)) as ASTNode
        XCTAssertEqual(parse("(1 + 2) * 3"), .binaryOp(add, .multiply, .number(3)))
    }

    // MARK: - Unary

    func testUnaryMinus() {
        XCTAssertEqual(parse("-5"), .unaryMinus(.number(5)))
    }

    func testDoubleUnaryMinus() {
        XCTAssertEqual(parse("--5"), .unaryMinus(.unaryMinus(.number(5))))
    }

    // MARK: - Assignment

    func testAssignment() {
        XCTAssertEqual(parse("x = 42"), .assignment("x", .number(42)))
    }

    // MARK: - Percentage

    func testPercentageStandalone() {
        XCTAssertEqual(parse("10%"), .percentage(.number(10)))
    }

    func testPercentageAdd() {
        XCTAssertEqual(parse("100 + 10%"), .binaryOp(.number(100), .percentageAdd, .percentage(.number(10))))
    }

    func testPercentageSubtract() {
        XCTAssertEqual(parse("100 - 10%"), .binaryOp(.number(100), .percentageSubtract, .percentage(.number(10))))
    }

    func testPercentageOf() {
        XCTAssertEqual(parse("15% of 200"), .percentageOf(.number(15), .number(200)))
    }

    func testPercentageOff() {
        XCTAssertEqual(parse("10% off $100"), .percentageOff(.number(10), .currency("$", 100)))
    }

    // MARK: - Currency

    func testCurrencyNode() {
        XCTAssertEqual(parse("$50"), .currency("$", 50))
    }

    // MARK: - Functions

    func testFunctionCall() {
        XCTAssertEqual(parse("sqrt(16)"), .functionCall("sqrt", .number(16)))
    }

    func testFunctionCall2Args() {
        XCTAssertEqual(parse("log(2, 8)"), .functionCall2("log", .number(2), .number(8)))
    }

    // MARK: - Conversions

    func testUnitConversion() {
        // 5 km to miles — unit names are stored as-is from the source.
        if let node = parse("5 km to miles") {
            XCTAssertEqual(node, .conversion(.withUnit(.number(5), "km"), "miles"))
        } else {
            XCTFail("Expected conversion node")
        }
    }

    // MARK: - Degree conversion

    func testDegreeInFunction() {
        // sin(30°) -> sin(30 converted to radians)
        if let node = parse("sin(30°)"), case let .functionCall("sin", arg) = node {
            // 30° is converted to radians: 30 * pi/180
            if case let .number(v) = arg {
                XCTAssertEqual(v, 30 * .pi / 180, accuracy: 0.001)
            } else {
                XCTFail("Expected number arg, got \(arg)")
            }
        } else {
            XCTFail("Expected function call")
        }
    }

    // MARK: - Malformed

    func testEmptyInput() {
        XCTAssertNil(parse(""))
    }

    func testOpenParenOnly() {
        XCTAssertNil(parse("("))
    }
}
