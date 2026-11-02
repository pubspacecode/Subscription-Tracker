import Flutter
import PDFKit
import UIKit
import Vision
import flutter_local_notifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "com.mb.pm.subscriptiontracker/document_intelligence",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "extractDocumentTables" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard
        let arguments = call.arguments as? [String: Any],
        let path = arguments["path"] as? String
      else {
        result(FlutterError(code: "invalid_arguments", message: "A PDF path is required.", details: nil))
        return
      }

      if #available(iOS 26.0, *) {
        Task {
          do {
            let extraction = try await IOSDocumentIntelligence.extractDocument(
              from: URL(fileURLWithPath: path)
            )
            await MainActor.run {
              result([
                "available": true,
                "tables": extraction.tables,
                "pages": extraction.pages,
              ])
            }
          } catch {
            await MainActor.run {
              result(
                FlutterError(
                  code: "document_recognition_failed",
                  message: error.localizedDescription,
                  details: nil
                )
              )
            }
          }
        }
      } else {
        result(["available": false, "tables": []])
      }
    }
  }
}
@objc class SceneDelegate: FlutterSceneDelegate {}

@available(iOS 26.0, *)
private enum IOSDocumentIntelligence {
  static func extractDocument(
    from url: URL
  ) async throws -> (tables: [[String: Any]], pages: [[String: Any]]) {
    guard let document = PDFDocument(url: url) else {
      throw DocumentIntelligenceError.unreadablePDF
    }
    guard document.pageCount <= 100 else {
      throw DocumentIntelligenceError.tooManyPages
    }

    var extractedTables: [[String: Any]] = []
    var extractedPages: [[String: Any]] = []
    for pageIndex in 0..<document.pageCount {
      try Task.checkCancellation()
      guard let page = document.page(at: pageIndex) else { continue }
      let image = try render(page: page)
      var request = RecognizeDocumentsRequest()
      request.textRecognitionOptions.automaticallyDetectLanguage = true
      request.textRecognitionOptions.useLanguageCorrection = false
      let observations = try await request.perform(on: image)
      var pageLines: [String] = []

      for observation in observations {
        pageLines.append(
          contentsOf: observation.document.text.lines.map { $0.transcript }
        )
        for table in observation.document.tables {
          let rows = table.rows.map { row in
            row.map { cell in
              cell.content.text.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            }
          }
          if !rows.isEmpty {
            extractedTables.append(["page": pageIndex, "rows": rows])
          }
        }
      }
      extractedPages.append([
        "page": pageIndex,
        "text": pageLines.joined(separator: "\n"),
      ])
    }
    return (tables: extractedTables, pages: extractedPages)
  }

  private static func render(page: PDFPage) throws -> CGImage {
    let bounds = page.bounds(for: .mediaBox)
    guard bounds.width > 0, bounds.height > 0 else {
      throw DocumentIntelligenceError.invalidPage
    }
    let maximumDimension: CGFloat = 2400
    let scale = min(2.25, maximumDimension / max(bounds.width, bounds.height))
    let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.opaque = true
    format.scale = 1
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let image = renderer.image { context in
      UIColor.white.setFill()
      context.fill(CGRect(origin: .zero, size: size))
      context.cgContext.saveGState()
      context.cgContext.translateBy(x: 0, y: size.height)
      context.cgContext.scaleBy(x: scale, y: -scale)
      page.draw(with: .mediaBox, to: context.cgContext)
      context.cgContext.restoreGState()
    }
    guard let image = image.cgImage else {
      throw DocumentIntelligenceError.renderFailed
    }
    return image
  }
}

private enum DocumentIntelligenceError: LocalizedError {
  case unreadablePDF
  case invalidPage
  case renderFailed
  case tooManyPages

  var errorDescription: String? {
    switch self {
    case .unreadablePDF:
      return "The PDF could not be opened."
    case .invalidPage:
      return "The PDF contains an invalid page."
    case .renderFailed:
      return "A PDF page could not be rendered for document recognition."
    case .tooManyPages:
      return "The statement has more than 100 pages."
    }
  }
}
