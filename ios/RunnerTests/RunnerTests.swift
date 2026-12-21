import StoreKit
import StoreKitTest
import XCTest

@testable import Runner

/// Runs the on-device Premium check against Apple's StoreKit test store.
final class StoreEntitlementsTests: XCTestCase {
  private let monthly = "com.mb.pm.subscriptiontracker.premium.monthly"
  private let yearly = "com.mb.pm.subscriptiontracker.premium.yearly"
  private let lifetime = "com.mb.pm.subscriptiontracker.premium.lifetime"
  private var session: SKTestSession!

  override func setUp() async throws {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("Premium-\(UUID().uuidString).storekit")
    try JSONSerialization.data(withJSONObject: configuration).write(to: url)
    session = try SKTestSession(contentsOf: url)
    session.resetToDefaultState()
    session.disableDialogs = true
    session.clearTransactions()
  }

  override func tearDown() async throws {
    session?.clearTransactions()
    session = nil
  }

  func testNothingBoughtReportsNothing() async throws {
    let rows = await StoreEntitlements.read(productIds: [monthly, yearly, lifetime])
    XCTAssertTrue(rows.isEmpty)
  }

  func testMonthlyPurchaseIsActiveWithAnExpiry() async throws {
    try await buy(monthly)
    let row = try await waitFor(monthly, state: "active")
    let expiry = try XCTUnwrap(row["expiresAtMs"] as? Int64)
    XCTAssertGreaterThan(Double(expiry) / 1000, Date().timeIntervalSince1970)
  }

  func testLifetimeIsActiveWithoutAnExpiryAndEndsWhenRefunded() async throws {
    let transaction = try await buy(lifetime)
    let row = try await waitFor(lifetime, state: "active")
    XCTAssertNil(row["expiresAtMs"])
    try session.refundTransaction(identifier: UInt(transaction.id))
    _ = try await waitFor(lifetime, state: "ended")
  }

  func testRefundedSubscriptionEnds() async throws {
    let transaction = try await buy(yearly)
    _ = try await waitFor(yearly, state: "active")
    try session.refundTransaction(identifier: UInt(transaction.id))
    _ = try await waitFor(yearly, state: "ended")
  }

  func testCancelledSubscriptionEndsWhenItExpires() async throws {
    let transaction = try await buy(monthly)
    try session.disableAutoRenewForTransaction(identifier: UInt(transaction.id))
    // Cancelling keeps the time already paid for.
    _ = try await waitFor(monthly, state: "active")
    try session.expireSubscription(productIdentifier: monthly)
    _ = try await waitFor(monthly, state: "ended")
  }

  @discardableResult
  private func buy(_ id: String) async throws -> Transaction {
    let products = try await Product.products(for: [id])
    let product = try XCTUnwrap(products.first, "The test store did not load \(id)")
    guard case .success(.verified(let transaction)) = try await product.purchase() else {
      throw XCTSkip("The test store did not complete the purchase")
    }
    await transaction.finish()
    return transaction
  }

  private func waitFor(_ id: String, state: String) async throws -> [String: Any] {
    var last: [[String: Any]] = []
    for _ in 0..<40 {
      last = await StoreEntitlements.read(productIds: [monthly, yearly, lifetime])
      if let row = last.first(where: { $0["productId"] as? String == id }),
        row["state"] as? String == state
      {
        return row
      }
      try await Task.sleep(nanoseconds: 250_000_000)
    }
    XCTFail("Expected \(id) to be \(state), got \(last)")
    return [:]
  }

  private var configuration: [String: Any] {
    func text(_ name: String) -> [[String: Any]] {
      [["description": name, "displayName": name, "locale": "en_US"]]
    }
    func plan(_ id: String, _ period: String, _ level: Int, _ price: String) -> [String: Any] {
      [
        "adHocOffers": [], "codeOffers": [], "displayPrice": price, "familyShareable": false,
        "groupNumber": level, "internalID": "10\(level)", "introductoryOffer": NSNull(),
        "localizations": text(id), "productID": id, "recurringSubscriptionPeriod": period,
        "referenceName": id, "subscriptionGroupID": "G1", "type": "RecurringSubscription",
      ]
    }
    return [
      "identifier": "PREMIUM1", "nonRenewingSubscriptions": [],
      "products": [
        [
          "displayPrice": "49.99", "familyShareable": false, "internalID": "200",
          "localizations": text(lifetime), "productID": lifetime, "referenceName": lifetime,
          "type": "NonConsumable",
        ]
      ],
      "settings": ["_locale": "en_US", "_storefront": "USA"],
      "subscriptionGroups": [
        [
          "id": "G1", "localizations": [], "name": "Premium",
          "subscriptions": [plan(yearly, "P1Y", 1, "19.99"), plan(monthly, "P1M", 2, "1.99")],
        ]
      ],
      "version": ["major": 3, "minor": 0],
    ]
  }
}
