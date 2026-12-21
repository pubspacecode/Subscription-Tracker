import Flutter
import PDFKit
import StoreKit
import UIKit
import Vision
import VisionKit
import flutter_local_notifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  let documentScanner = DocumentScanner()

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
    let purchases = FlutterMethodChannel(
      name: "com.mb.pm.subscriptiontracker/store_entitlements",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    purchases.setMethodCallHandler { call, result in
      StoreEntitlements.handle(call: call, result: result)
    }
    let channel = FlutterMethodChannel(
      name: "com.mb.pm.subscriptiontracker/document_intelligence",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "recognizeImageText" {
        PhotoTextRecognizer.handle(call: call, result: result)
        return
      }
      if call.method == "scanDocument" {
        self?.documentScanner.present(result: result)
        return
      }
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

/// Reads text from a photo with Apple's Vision framework: every language the
/// device supports, with each line's position and slope so statement rows can
/// be rebuilt. On iOS 26 it also returns detected tables.
private enum PhotoTextRecognizer {
  static func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard
      let arguments = call.arguments as? [String: Any],
      let path = arguments["path"] as? String
    else {
      result(FlutterError(code: "invalid_arguments", message: "An image path is required.", details: nil))
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let response = try recognize(path: path)
        DispatchQueue.main.async { result(response) }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "recognition_failed", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  private static func recognize(path: String) throws -> [String: Any] {
    guard let image = UIImage(contentsOfFile: path), let upright = uprightImage(image) else {
      throw NSError(domain: "PhotoText", code: 1, userInfo: [NSLocalizedDescriptionKey: "The image could not be opened."])
    }
    let width = CGFloat(upright.width)
    let height = CGFloat(upright.height)
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    if #available(iOS 16.0, *) {
      request.automaticallyDetectsLanguage = true
    }
    let handler = VNImageRequestHandler(cgImage: upright, options: [:])
    try handler.perform([request])

    var lines: [[String: Any]] = []
    for observation in request.results ?? [] {
      guard let candidate = observation.topCandidates(1).first else { continue }
      let box = observation.boundingBox
      let topLeft = CGPoint(x: observation.topLeft.x * width, y: (1 - observation.topLeft.y) * height)
      let topRight = CGPoint(x: observation.topRight.x * width, y: (1 - observation.topRight.y) * height)
      lines.append([
        "text": candidate.string,
        "left": box.minX * width,
        "top": (1 - box.maxY) * height,
        "width": box.width * width,
        "height": box.height * height,
        "angle": atan2(topRight.y - topLeft.y, topRight.x - topLeft.x),
      ])
    }

    var tables: [[[String]]] = []
    if #available(iOS 26.0, *) {
      tables = (try? tablesIn(upright)) ?? []
    }
    return ["lines": lines, "tables": tables]
  }

  @available(iOS 26.0, *)
  private static func tablesIn(_ image: CGImage) throws -> [[[String]]] {
    let semaphore = DispatchSemaphore(value: 0)
    var found: [[[String]]] = []
    var failure: Error?
    Task {
      do {
        var request = RecognizeDocumentsRequest()
        request.textRecognitionOptions.automaticallyDetectLanguage = true
        request.textRecognitionOptions.useLanguageCorrection = false
        let observations = try await request.perform(on: image)
        for observation in observations {
          for table in observation.document.tables {
            found.append(table.rows.map { row in
              row.map { $0.content.text.transcript.trimmingCharacters(in: .whitespacesAndNewlines) }
            })
          }
        }
      } catch {
        failure = error
      }
      semaphore.signal()
    }
    semaphore.wait()
    if let failure { throw failure }
    return found
  }

  /// Applies the photo's EXIF orientation so text reads left to right.
  private static func uprightImage(_ image: UIImage) -> CGImage? {
    if image.imageOrientation == .up { return image.cgImage }
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
    return renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: image.size)) }.cgImage
  }
}

/// The system document camera: finds page edges, straightens and cleans each
/// page, and can capture several pages. Returns JPEG paths, or an empty list
/// when cancelled.
final class DocumentScanner: NSObject, VNDocumentCameraViewControllerDelegate {
  private var pending: FlutterResult?

  func present(result: @escaping FlutterResult) {
    guard VNDocumentCameraViewController.isSupported else {
      result(FlutterError(code: "unsupported", message: "This device cannot scan documents.", details: nil))
      return
    }
    guard pending == nil, let root = Self.topController() else {
      result(FlutterError(code: "busy", message: "A scan is already open.", details: nil))
      return
    }
    pending = result
    let camera = VNDocumentCameraViewController()
    camera.delegate = self
    root.present(camera, animated: true)
  }

  func documentCameraViewController(
    _ controller: VNDocumentCameraViewController,
    didFinishWith scan: VNDocumentCameraScan
  ) {
    var paths: [String] = []
    let folder = FileManager.default.temporaryDirectory
    let stamp = Int(Date().timeIntervalSince1970 * 1000)
    for index in 0..<min(scan.pageCount, 20) {
      let url = folder.appendingPathComponent("scan_\(stamp)_\(index).jpg")
      if let data = scan.imageOfPage(at: index).jpegData(compressionQuality: 0.9),
        (try? data.write(to: url)) != nil
      {
        paths.append(url.path)
      }
    }
    finish(controller, with: paths)
  }

  func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
    finish(controller, with: [])
  }

  func documentCameraViewController(
    _ controller: VNDocumentCameraViewController,
    didFailWithError error: Error
  ) {
    controller.dismiss(animated: true)
    pending?(FlutterError(code: "scan_failed", message: error.localizedDescription, details: nil))
    pending = nil
  }

  private func finish(_ controller: VNDocumentCameraViewController, with paths: [String]) {
    controller.dismiss(animated: true)
    pending?(paths)
    pending = nil
  }

  private static func topController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    var controller = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
    while let presented = controller?.presentedViewController { controller = presented }
    return controller
  }
}

/// Reads Premium purchases on the device with StoreKit 2. Only transactions
/// whose Apple signature iOS has verified are ever reported.
enum StoreEntitlements {
  static func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "read":
      guard
        let arguments = call.arguments as? [String: Any],
        let productIds = arguments["productIds"] as? [String]
      else {
        result(FlutterError(code: "invalid_arguments", message: "Product IDs are required.", details: nil))
        return
      }
      Task {
        let rows = await read(productIds: productIds)
        await MainActor.run { result(rows) }
      }
    case "sync":
      Task {
        do {
          try await AppStore.sync()
          await MainActor.run { result(true) }
        } catch StoreKitError.userCancelled {
          await MainActor.run { result(false) }
        } catch {
          let message = error.localizedDescription
          await MainActor.run {
            result(FlutterError(code: "sync_failed", message: message, details: nil))
          }
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  static func read(productIds: [String]) async -> [[String: Any]] {
    var rows: [String: [String: Any]] = [:]
    for await entitlement in Transaction.currentEntitlements {
      guard
        case .verified(let transaction) = entitlement,
        productIds.contains(transaction.productID),
        transaction.revocationDate == nil,
        !transaction.isUpgraded
      else { continue }
      rows[transaction.productID] = row(transaction, state: "active")
    }
    for productId in productIds where rows[productId] == nil {
      guard case .verified(let transaction)? = await Transaction.latest(for: productId) else {
        continue
      }
      rows[productId] = row(
        transaction,
        state: await isRenewalDue(transaction) ? "renewalDue" : "ended"
      )
    }
    return Array(rows.values)
  }

  /// True when a plan's period has passed but it is still set to renew.
  private static func isRenewalDue(_ transaction: Transaction) async -> Bool {
    guard
      transaction.revocationDate == nil,
      !transaction.isUpgraded,
      let expiry = transaction.expirationDate,
      expiry <= Date(),
      let groupId = transaction.subscriptionGroupID,
      let statuses = try? await Product.SubscriptionInfo.status(for: groupId)
    else { return false }
    return statuses.contains { status in
      guard
        case .verified(let renewal) = status.renewalInfo,
        case .verified(let latest) = status.transaction,
        latest.originalID == transaction.originalID
      else { return false }
      return status.state != .revoked && renewal.willAutoRenew
        && renewal.autoRenewPreference == transaction.productID
    }
  }

  private static func row(_ transaction: Transaction, state: String) -> [String: Any] {
    var row: [String: Any] = ["productId": transaction.productID, "state": state]
    if let expiry = transaction.expirationDate {
      row["expiresAtMs"] = Int64(expiry.timeIntervalSince1970 * 1000)
    }
    return row
  }
}
