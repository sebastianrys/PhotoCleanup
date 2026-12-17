import Foundation

/// Which photos to review, and in what order. Saved between launches.
struct PhotoFilter: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case everything, photos, videos, screenshots, selfies, livePhotos

        var id: Self { self }

        var title: String {
            switch self {
            case .everything: "Photos & Videos"
            case .photos: "Photos"
            case .videos: "Videos"
            case .screenshots: "Screenshots"
            case .selfies: "Selfies"
            case .livePhotos: "Live Photos"
            }
        }

        var systemImage: String {
            switch self {
            case .everything: "square.stack"
            case .photos: "photo"
            case .videos: "video"
            case .screenshots: "camera.viewfinder"
            case .selfies: "person.crop.square"
            case .livePhotos: "livephoto"
            }
        }
    }

    enum Order: String, Codable, CaseIterable, Identifiable {
        case newest, oldest, largest

        var id: Self { self }

        var title: String {
            switch self {
            case .newest: "Newest"
            case .oldest: "Oldest"
            case .largest: "Largest"
            }
        }
    }

    enum Age: String, Codable, CaseIterable, Identifiable {
        case anyTime, lastMonth, lastYear, olderThanYear

        var id: Self { self }

        var title: String {
            switch self {
            case .anyTime: "Any Time"
            case .lastMonth: "Last 30 Days"
            case .lastYear: "Last 12 Months"
            case .olderThanYear: "Over a Year Ago"
            }
        }
    }

    var kind: Kind = .everything
    var order: Order = .newest
    var age: Age = .anyTime
    var skipFavorites = false

    var isDefault: Bool { self == PhotoFilter() }

    /// Short description for the header, e.g. "Screenshots, largest first".
    var summary: String {
        var parts = [kind.title]
        switch order {
        case .newest: break
        case .oldest: parts.append("oldest first")
        case .largest: parts.append("largest first")
        }
        if age != .anyTime { parts.append(age.title.lowercased()) }
        if skipFavorites { parts.append("no favorites") }
        return parts.joined(separator: ", ")
    }
}
