import XCTest

final class FormTapAreaUITests: XCTestCase {
  private let app = XCUIApplication()

  override func setUpWithError() throws {
    continueAfterFailure = false
    app.launchArguments = ["-tap-areas-qa", "-field-workflows-qa", "-AppleLanguages", "(en)"]
    app.launch()
    let editor = app.buttons["field-kit-objects"]
    XCTAssertTrue(editor.waitForExistence(timeout: 5))
    editor.tap()
    XCTAssertTrue(app.navigationBars["Object cards"].waitForExistence(timeout: 5))
  }

  func testEmptyTagsLowerEdgeAcceptsInput() {
    checkInput(inTags: true, sample: "241")
  }

  func testEmptyLastCheckedUpperEdgeAcceptsInput() {
    checkInput(inTags: false, sample: "753")
  }

  func testEditingDraftActionLabelKeepsItsLink() {
    let add = app.buttons["field-object-add"]
    for _ in 0..<4 where !add.isHittable { app.swipeUp(velocity: .slow) }
    XCTAssertTrue(add.isHittable)
    add.tap()
    let folder = app.buttons["subghz"]
    XCTAssertTrue(folder.waitForExistence(timeout: 5))
    folder.tap()
    let fixture = app.buttons["Owned_gate.sub"]
    XCTAssertTrue(fixture.waitForExistence(timeout: 5))
    fixture.tap()

    let field = app.textFields["field-object-action-label"]
    let remove = app.buttons["Remove from new package"]
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    for _ in 0..<3 where !remove.isHittable { app.swipeUp(velocity: .slow) }
    XCTAssertTrue(field.isHittable && remove.isHittable)
    XCTAssertLessThan(field.frame.maxY, remove.frame.minY)
    let original = field.value as? String ?? ""
    field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
    XCTAssertTrue(field.exists && remove.exists)
    app.typeText("42")
    let edited = field.value as? String ?? ""
    XCTAssertNotEqual(edited, original)
    XCTAssertTrue(edited.contains("42"))
    XCTAssertTrue(remove.exists)
    XCTAssertEqual(app.textFields.matching(identifier: "field-object-action-label").count, 1)
  }

  private func checkInput(inTags: Bool, sample: String) {
    let tags = locator("field-object-tags", placeholder: "Tags")
    let checked = locator("field-object-checked", placeholder: "Last checked · manual text")
    let target = inTags ? tags : checked
    let field = app.textFields.matching(target).firstMatch
    let neighbor = app.textFields.matching(inTags ? checked : tags).firstMatch
    let row = app.cells.containing(.textField, identifier: inTags ? "field-object-tags" : "field-object-checked").firstMatch
    for _ in 0..<4 {
      if row.exists && field.isHittable && neighbor.isHittable
        && row.frame.maxY < app.frame.maxY - 48 { break }
      app.swipeUp(velocity: .slow)
    }
    XCTAssertTrue(row.exists && field.isHittable && neighbor.isHittable)
    let originalNeighbor = neighbor.value as? String
    let bounds = row.frame
    // Use the visible row, not the text's intrinsic height. Both taps are
    // inside their own row, near the shared divider and beyond the prompt.
    let x = bounds.width * 0.84
    let y = inTags ? bounds.height - 5 : 5
    XCTAssertGreaterThan(bounds.minX + x, field.frame.minX)
    XCTAssertLessThan(bounds.minX + x, field.frame.maxX)
    row.coordinate(withNormalizedOffset: .zero)
      .withOffset(CGVector(dx: x, dy: y)).tap()
    // Send to the current responder; a second tap would mask a missed edge.
    app.typeText(sample)
    XCTAssertEqual(field.value as? String, sample)
    XCTAssertTrue(neighbor.exists)
    XCTAssertEqual(neighbor.value as? String, originalNeighbor)
    captureTapResult(inTags ? "Tags lower edge" : "Last checked upper edge")
  }

  private func locator(_ identifier: String, placeholder: String) -> NSPredicate {
    NSPredicate(
      format: "identifier == %@ OR placeholderValue == %@ OR label == %@",
      identifier, placeholder, placeholder)
  }
}
