import Foundation
import PDFKit

struct PDFExportValidator {
    static func isReadable(_ pdfURL: URL, fileManager: FileManager = .default) -> Bool {
        guard fileManager.fileExists(atPath: pdfURL.path) else {
            return false
        }
        
        guard let pdfDocument = PDFDocument(url: pdfURL) else {
            return false
        }
        
        return pdfDocument.pageCount > 0 && pdfDocument.page(at: 0) != nil
    }
}
