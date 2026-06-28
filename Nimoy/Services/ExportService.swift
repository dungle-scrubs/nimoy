import AppKit
import Foundation
import os.log
import UniformTypeIdentifiers

private let logger = Logger(subsystem: "com.nimoy.app", category: "ExportService")

/// Handles export/clipboard operations for pages.
/// Kept separate from `AppState` so the model object does not own AppKit
/// panel presentation or `Evaluator`/`ExcelExporter` concerns.
@MainActor
struct ExportService {
    static let shared = ExportService()

    func exportPageAsText(_ page: Page) {
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.plainText]
        savePanel.nameFieldStringValue = "\(page.title).txt"
        savePanel.title = "Export Page"

        savePanel.begin { response in
            if response == .OK, let url = savePanel.url {
                try? page.content.write(to: url, atomically: true, encoding: .utf8)
            }
        }
    }

    func exportPageAsExcel(_ page: Page) {
        // Evaluate the content to get results
        let evaluator = Evaluator()
        let lines = page.content.components(separatedBy: "\n")
        let results = lines.enumerated().map { index, line in
            LineResult(lineNumber: index + 1, input: line, result: evaluator.evaluate(line))
        }

        // Generate Excel file
        guard let tempURL = ExcelExporter.export(content: page.content, results: results) else {
            return
        }

        // Show save panel
        let savePanel = NSSavePanel()
        guard let xlsx = UTType(filenameExtension: "xlsx") else {
            logger.error("Could not resolve UTType for xlsx")
            try? FileManager.default.removeItem(at: tempURL)
            return
        }
        savePanel.allowedContentTypes = [xlsx]
        savePanel.nameFieldStringValue = "\(page.title).xlsx"
        savePanel.title = "Export to Excel"

        savePanel.begin { response in
            if response == .OK, let destURL = savePanel.url {
                try? FileManager.default.removeItem(at: destURL)
                try? FileManager.default.moveItem(at: tempURL, to: destURL)
            } else {
                // Clean up temp file
                try? FileManager.default.removeItem(at: tempURL)
            }
        }
    }

    func copyPageToClipboard(_ page: Page) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(page.content, forType: .string)
    }
}
