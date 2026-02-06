import Foundation
import SwiftData

enum PostRating: Int, Codable, Sendable {
    case unrated = 0
    case good = 1
    case notGood = 2
}

@Model
final class SavedPost {
    var text: String
    var topic: String?
    var generatedAt: Date
    var savedAt: Date
    var ratingValue: Int

    var rating: PostRating {
        get { PostRating(rawValue: ratingValue) ?? .unrated }
        set { ratingValue = newValue.rawValue }
    }

    var characterCount: Int { text.count }

    init(
        text: String,
        topic: String? = nil,
        generatedAt: Date,
        savedAt: Date = Date(),
        rating: PostRating = .unrated
    ) {
        self.text = text
        self.topic = topic
        self.generatedAt = generatedAt
        self.savedAt = savedAt
        self.ratingValue = rating.rawValue
    }
}
