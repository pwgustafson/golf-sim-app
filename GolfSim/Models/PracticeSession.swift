import Foundation
import SwiftData

@Model
final class PracticeSession {
    var startedAt: Date
    @Relationship(deleteRule: .cascade, inverse: \Shot.session)
    var shots: [Shot] = []

    init(startedAt: Date = .now) {
        self.startedAt = startedAt
    }
}
