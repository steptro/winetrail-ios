import Foundation
import SwiftUI
import OpenAPIRuntime

// MARK: - WineColor Display Helpers

extension Components.Schemas.WineColor {
    var displayName: String {
        switch self {
        case .RED: return "Red"
        case .WHITE: return "White"
        case .ROSE: return "Rosé"
        case .ORANGE: return "Orange"
        case .SPARKLING: return "Sparkling"
        }
    }

    var accentColor: Color {
        switch self {
        case .RED: return .wineRed
        case .WHITE: return .wineGold
        case .ROSE: return .wineRose
        case .ORANGE: return .wineOrange
        case .SPARKLING: return .wineSparkling
        }
    }
}

// MARK: - Cellar Display Helpers

extension Components.Schemas.CellarItemDto {
    /// Short label for the drink-window state, e.g. "Ready 2024–2032". Nil when no window is set.
    var drinkWindowText: String? {
        switch (drinkFrom, drinkUntil) {
        case let (from?, until?): return "\(from)–\(until)"
        case let (from?, nil): return "From \(from)"
        case let (nil, until?): return "Until \(until)"
        case (nil, nil): return nil
        }
    }

    /// "2019" or "NV" for a non-vintage wine.
    var vintageText: String {
        vintage.map { String($0) } ?? "NV"
    }
}

extension Components.Schemas.CellarItemDto.drinkStatusPayload {
    var displayName: String {
        switch self {
        case .READY: return "Ready"
        case .TOO_YOUNG: return "Too Young"
        case .PAST_PEAK: return "Past Peak"
        case .UNKNOWN: return "No Window"
        }
    }

    var tint: Color {
        switch self {
        case .READY: return .green
        case .TOO_YOUNG: return .blue
        case .PAST_PEAK: return .orange
        case .UNKNOWN: return .secondary
        }
    }
}

// MARK: - JournalEntryDto Display Helpers

extension Components.Schemas.JournalEntryDto {
    var tastingDateFormatted: String {
        return tastingDate
    }
}
