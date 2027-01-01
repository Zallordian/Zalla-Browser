import Foundation
import UIKit
import WebKit

/// A saved copy of the current page. Free for every tab, including private tabs.
enum PageSaveFormat: String, CaseIterable, Identifiable {
    case pdf
    case webArchive
    case html

    var id: String { rawValue }

    var menuTitle: String {
        switch self {
        case .pdf: return "PDF"
        case .webArchive: return "Web Archive"
        case .html: return "HTML"
        }
    }

    var fileExtension: String {
        switch self {
        case .pdf: return "pdf"
        case .webArchive: return "webarchive"
        case .html: return "html"
        }
    }
}

/// Filenames and HTML wrapping for Print, Save as PDF, and Save as Web Page.
enum PageExport {
    static let fallbackName = "Page"

    /// A clean file name from the page title, with the format's extension.
    static func filename(title: String, host: String?, format: PageSaveFormat) -> String {
        let base = sanitizedBase(title: title, host: host)
        return "\(base).\(format.fileExtension)"
    }

    static func sanitizedBase(title: String, host: String?) -> String {
        let raw = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = raw.isEmpty ? (host?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") : raw
        let illegal = CharacterSet(charactersIn: "/\\:?%*|\"<>")
            .union(.newlines)
            .union(.controlCharacters)
        let cleaned = source.components(separatedBy: illegal).joined(separator: "-")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        let clipped = String(cleaned.prefix(80)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return clipped.isEmpty ? fallbackName : clipped
    }

    /// Private tabs keep the export only in the share sheet. A normal tab also keeps a copy in Downloads.
    static func keepsCopyInDownloads(isPrivate: Bool) -> Bool {
        !isPrivate
    }

    /// Wraps the page HTML so relative links and images still resolve after the file is saved.
    static func htmlDocument(outerHTML: String, pageURL: URL?) -> String {
        let trimmed = outerHTML.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let pageURL else { return trimmed }
        let href = pageURL.absoluteString
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
        let base = "<base href=\"\(href)\">"
        if let range = trimmed.range(of: "<head", options: .caseInsensitive),
           let close = trimmed[range.lowerBound...].firstIndex(of: ">") {
            var copy = trimmed
            copy.insert(contentsOf: base, at: trimmed.index(after: close))
            return copy
        }
        return "<!DOCTYPE html><html><head>\(base)</head><body>\(trimmed)</body></html>"
    }
}

/// Draws the whole page into a multi-page PDF with the web view's print formatter.
private final class PagePrintRenderer: UIPrintPageRenderer {
    private let paper = CGRect(x: 0, y: 0, width: 612, height: 792)

    override var paperRect: CGRect { paper }
    override var printableRect: CGRect { paper.insetBy(dx: 36, dy: 36) }
}

@MainActor
enum PageExportActions {
    static func printPage(in tab: BrowserTab) {
        guard tab.hasPage, UIPrintInteractionController.isPrintingAvailable else {
            tab.toast = "Printing is not available right now."
            return
        }
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo.printInfo()
        info.outputType = .general
        info.jobName = jobTitle(for: tab)
        controller.printInfo = info
        controller.printFormatter = tab.webView.viewPrintFormatter()
        controller.present(animated: true, completionHandler: nil)
    }

    static func export(_ format: PageSaveFormat, in tab: BrowserTab, store: BrowserStore) async -> URL? {
        guard tab.hasPage else { return nil }
        do {
            let data = try await data(for: format, in: tab)
            let name = PageExport.filename(title: tab.title, host: tab.url?.host, format: format)
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ZallaExport", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent(name)
            try data.write(to: file, options: .atomic)
            if PageExport.keepsCopyInDownloads(isPrivate: tab.isPrivate), let pageURL = tab.url {
                store.rememberExportedFile(data: data, filename: name, sourceURL: pageURL)
            }
            return file
        } catch {
            tab.toast = "This page could not be saved."
            return nil
        }
    }

    private static func jobTitle(for tab: BrowserTab) -> String {
        let title = tab.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty, title != "New tab" { return title }
        return tab.url?.host ?? "Page"
    }

    private static func data(for format: PageSaveFormat, in tab: BrowserTab) async throws -> Data {
        switch format {
        case .pdf:
            return pdfData(from: tab.webView)
        case .webArchive:
            return try await webArchive(from: tab.webView)
        case .html:
            let html = try await outerHTML(from: tab.webView)
            let document = PageExport.htmlDocument(outerHTML: html, pageURL: tab.url)
            guard let data = document.data(using: .utf8) else {
                throw PageExportError.empty
            }
            return data
        }
    }

    private static func pdfData(from webView: WKWebView) -> Data {
        let renderer = PagePrintRenderer()
        renderer.addPrintFormatter(webView.viewPrintFormatter(), startingAtPageAt: 0)
        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, renderer.paperRect, nil)
        let pages = max(renderer.numberOfPages, 1)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: pages))
        for index in 0..<pages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: index, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()
        return data as Data
    }

    private static func webArchive(from webView: WKWebView) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            webView.createWebArchiveData { result in
                continuation.resume(with: result)
            }
        }
    }

    private static func outerHTML(from webView: WKWebView) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            webView.evaluateJavaScript("document.documentElement ? document.documentElement.outerHTML : ''") { value, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: (value as? String) ?? "")
            }
        }
    }
}

private enum PageExportError: Error {
    case empty
}
