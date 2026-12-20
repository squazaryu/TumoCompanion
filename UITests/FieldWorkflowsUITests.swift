import XCTest

final class FieldWorkflowsUITests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
  }
  func testRoundsInventoriesAndIncompleteLogInBothAppearances() {
    for appearance in ["dark", "light"] {
      let app = launch(appearance)
      app.buttons["field-kit-evidence"].tap()
      let round = app.buttons["field-evidence-round-100-0123456789abcdef.txt"]
      reveal(round, in: app)
      XCTAssertTrue(round.waitForExistence(timeout: 5))
      round.tap()
      reveal(app.staticTexts["Front gate"], in: app)
      XCTAssertTrue(app.staticTexts["Front gate"].waitForExistence(timeout: 5))
      shot("Manual round \(appearance)")
      app.navigationBars.buttons.element(boundBy: 0).tap()
      let inventory = app.buttons["field-evidence-102-00.tinv"]
      reveal(inventory, in: app)
      inventory.tap()
      reveal(app.staticTexts["/ext/nfc/Office.nfc"], in: app)
      XCTAssertTrue(app.staticTexts["/ext/nfc/Office.nfc"].waitForExistence(timeout: 5))
      shot("Inventory \(appearance)")
      app.navigationBars.buttons.element(boundBy: 0).tap()
      let log = app.buttons["field-evidence-102-00.txt"]
      reveal(log, in: app)
      log.tap()
      XCTAssertTrue(app.staticTexts["Completeness unknown"].waitForExistence(timeout: 5))
      shot("Incomplete difference log \(appearance)")
      app.terminate()
    }
  }

  func testProfilePreviewAndCheckedApplyOnSyntheticDevice() {
    let app = launch("light")
    app.buttons["field-kit-profile"].tap()
    let frequency = app.textFields["field-profile-default"]
    XCTAssertTrue(frequency.waitForExistence(timeout: 5))
    frequency.tap()
    let oldValue = frequency.value as? String ?? ""
    frequency.typeText(
      String(repeating: XCUIKeyboardKey.delete.rawValue, count: oldValue.count) + "868.350000")
    let review = app.buttons["field-profile-review"]
    reveal(review, in: app)
    XCTAssertTrue(review.waitForExistence(timeout: 5))
    review.tap()
    let confirm = app.buttons["field-profile-confirm"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    XCTAssertTrue(
      app.staticTexts.containing(
        NSPredicate(format: "label CONTAINS %@", "Default_frequency: 868350000")
      ).firstMatch.exists)
    shot("Profile confirmation before write")
    confirm.tap()
    XCTAssertTrue(
      app.staticTexts["Profile readback verified. The original backup is retained on this iPhone."]
        .waitForExistence(timeout: 5))
    shot("Verified profile apply")
    app.buttons["Done"].tap()
    let recovery = app.buttons["Local backups & recovery"]
    reveal(recovery, in: app)
    recovery.tap()
    let inspect = app.buttons["Inspect current file & review restore"].firstMatch
    XCTAssertTrue(inspect.waitForExistence(timeout: 5))
    inspect.tap()
    let restore = app.buttons["Confirm restore original"]
    XCTAssertTrue(restore.waitForExistence(timeout: 5))
    shot("Explicit profile recovery")
    restore.tap()
    XCTAssertTrue(
      app.staticTexts["Original restored and verified. Reopen Sub-GHz to reload it."]
        .waitForExistence(timeout: 5))
    app.terminate()
  }

  func testObjectEditorLargeTextAndUnavailableEvidence() {
    let app = launch("dark", extra: ["-field-workflows-large-qa"])
    app.buttons["field-kit-objects"].tap()
    XCTAssertTrue(app.navigationBars["Object cards"].waitForExistence(timeout: 5))
    reveal(app.textFields["field-object-name"], in: app)
    XCTAssertTrue(app.textFields["field-object-name"].waitForExistence(timeout: 5))
    shot("Object card large text")
    let review = app.buttons["field-object-review"]
    reveal(review, in: app)
    review.tap()
    XCTAssertTrue(app.navigationBars["Review object package"].waitForExistence(timeout: 5))
    let largeAction = app.buttons["Prepare copy to Flipper"]
    reveal(largeAction, in: app)
    XCTAssertGreaterThan(
      largeAction.frame.height, 60, "The sheet must inherit the accessibility text size")
    shot("Object package large text")
    app.terminate()
    let failed = launch("light", extra: ["-field-workflows-fail-qa"])
    failed.buttons["field-kit-evidence"].tap()
    XCTAssertTrue(
      failed.staticTexts.containing(
        NSPredicate(format: "label CONTAINS %@", "synthetic unavailable")
      ).firstMatch.waitForExistence(timeout: 5))
    shot("Field evidence unavailable")
    failed.terminate()
  }

  func testSelectiveRecoveryConfirmsNewCopyOnly() {
    let app = XCUIApplication()
    app.launchArguments = ["-field-workflows-qa", "-field-restore-qa", "-field-workflows-light-qa"]
    app.launch()
    let capture = app.buttons["field-backup-capture-subghz/Owned_gate.sub"]
    XCTAssertTrue(capture.waitForExistence(timeout: 8))
    capture.tap()
    let confirm = app.buttons["field-capture-restore-confirm"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    shot("Selective recovery preview")
    confirm.tap()
    XCTAssertTrue(
      app.staticTexts.containing(
        NSPredicate(format: "label CONTAINS %@", "New copy verified: /ext/subghz/Restored/")
      ).firstMatch.waitForExistence(timeout: 5))
    shot("Selective recovery verified")
    app.terminate()
  }

  func testSavedInventoryComparisonAndPortableObjectCopy() {
    let app = launch("light")
    app.buttons["field-kit-evidence"].tap()
    let older = app.buttons["field-inventory-older"]
    XCTAssertTrue(older.waitForExistence(timeout: 5))
    older.tap()
    app.buttons["100-00.tinv"].firstMatch.tap()
    app.buttons["field-inventory-newer"].tap()
    app.buttons["102-00.tinv"].firstMatch.tap()
    app.buttons["field-inventory-compare"].tap()
    XCTAssertTrue(app.navigationBars["Inventory changes"].waitForExistence(timeout: 5))
    reveal(app.staticTexts["/ext/nfc/Office.nfc"], in: app)
    XCTAssertTrue(app.staticTexts["/ext/nfc/Office.nfc"].exists)
    shot("Saved inventory comparison")
    app.terminate()

    let objects = launch("dark")
    objects.buttons["field-kit-objects"].tap()
    let add = objects.buttons["field-object-add"]
    reveal(add, in: objects)
    add.tap()
    XCTAssertTrue(objects.buttons["subghz"].waitForExistence(timeout: 5))
    objects.buttons["subghz"].tap()
    let file = objects.buttons["Owned_gate.sub"]
    XCTAssertTrue(file.waitForExistence(timeout: 5))
    file.tap()
    let review = objects.buttons["field-object-review"]
    reveal(review, in: objects)
    review.tap()
    let prepare = objects.buttons["Prepare copy to Flipper"]
    reveal(prepare, in: objects)
    prepare.tap()
    let confirm = objects.alerts.buttons["Confirm new copy"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    confirm.tap()
    let verified = objects.staticTexts.containing(
      NSPredicate(format: "label CONTAINS %@", "Verified new copy:")
    ).firstMatch
    reveal(verified, in: objects)
    XCTAssertTrue(verified.waitForExistence(timeout: 5))
    shot("Verified portable object staging")
    objects.terminate()
  }

  private func launch(_ appearance: String, extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-field-workflows-qa"] + extra
    if appearance == "light" { app.launchArguments.append("-field-workflows-light-qa") }
    app.launch()
    XCTAssertTrue(app.buttons["field-kit-evidence"].waitForExistence(timeout: 5))
    return app
  }
  private func formViewport(in app: XCUIApplication) -> CGRect? {
    // During a push the outgoing form may be offscreen before the new one has
    // laid out. The target row can legitimately be absent until we scroll.
    func visibleFrame() -> CGRect? {
      for form in [app.collectionViews.firstMatch, app.tables.firstMatch, app.scrollViews.firstMatch]
      where form.exists {
        let frame = form.frame.intersection(app.frame)
        if !frame.isEmpty { return frame }
      }
      return nil
    }
    if let frame = visibleFrame() { return frame }
    let ready = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in visibleFrame() != nil }, object: app)
    guard XCTWaiter.wait(for: [ready], timeout: 5) == .completed else { return nil }
    return visibleFrame()
  }

  private func reveal(
    _ element: XCUIElement, in app: XCUIApplication,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    for _ in 0..<14 {
      if element.exists && element.isHittable { return }
      // Form may occupy the whole AX window even while a keyboard covers it.
      // Start the gesture in visible form content, never on keyboard keys.
      guard let viewport = formViewport(in: app) else {
        XCTFail("No visible scrollable form within 5 seconds", file: file, line: line)
        return
      }
      let navigationBottom = app.navigationBars.allElementsBoundByIndex
        .filter { $0.exists && $0.isHittable }.map { $0.frame.maxY }.max() ?? viewport.minY
      let top = max(viewport.minY, navigationBottom) + 12
      let keyboard = app.keyboards.firstMatch
      let bottom = min(viewport.maxY, keyboard.exists ? keyboard.frame.minY : viewport.maxY) - 12
      guard bottom - top > 80 else {
        XCTFail("No visible form area above the keyboard")
        return
      }
      let inset = (bottom - top) * 0.15
      let anchor = app.coordinate(withNormalizedOffset: .zero)
      let x = viewport.midX - app.frame.minX
      let upper = anchor.withOffset(CGVector(dx: x, dy: top + inset - app.frame.minY))
      let lower = anchor.withOffset(CGVector(dx: x, dy: bottom - inset - app.frame.minY))
      if element.exists && element.frame.maxY <= top {
        upper.press(forDuration: 0.05, thenDragTo: lower)
      } else {
        lower.press(forDuration: 0.05, thenDragTo: upper)
      }
    }
    XCTAssertTrue(
      element.exists && element.isHittable, "Form control must be reachable", file: file, line: line)
  }
  private func shot(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
