@testable import SbarCore

extension TextTemplate {
  func render(_ values: [String: String]) -> String {
    renderRuns(values).map(\.text).joined()
  }
}
