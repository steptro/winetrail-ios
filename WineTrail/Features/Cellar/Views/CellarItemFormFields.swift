import SwiftUI

/// Editable values shared by the add and edit cellar forms. Numeric fields are kept as text
/// so the user can clear them, and are parsed when the form is saved.
struct CellarItemFormState {
    var vintage = ""
    var quantity = 1
    var price = ""
    var currency = Locale.current.currency?.identifier ?? "EUR"
    var drinkFrom = ""
    var drinkUntil = ""
    var storageLocation = ""
    var notes = ""

    init() {}

    init(item: CellarItem) {
        vintage = item.vintage.map { String($0) } ?? ""
        quantity = Int(item.quantity)
        price = item.price.map { Self.priceText($0) } ?? ""
        currency = item.currency ?? (Locale.current.currency?.identifier ?? "EUR")
        drinkFrom = item.drinkFrom.map { String($0) } ?? ""
        drinkUntil = item.drinkUntil.map { String($0) } ?? ""
        storageLocation = item.storageLocation ?? ""
        notes = item.notes ?? ""
    }

    // MARK: - Parsed values

    var vintageValue: Int32? { Int32(vintage.trimmingCharacters(in: .whitespaces)) }
    var drinkFromValue: Int32? { Int32(drinkFrom.trimmingCharacters(in: .whitespaces)) }
    var drinkUntilValue: Int32? { Int32(drinkUntil.trimmingCharacters(in: .whitespaces)) }

    /// The price as a number; accepts a comma as the decimal separator.
    var priceValue: Double? {
        let normalized = price.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }

    var trimmedCurrency: String? {
        let value = currency.trimmingCharacters(in: .whitespaces).uppercased()
        return value.isEmpty ? nil : value
    }

    var trimmedStorage: String { storageLocation.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedNotes: String { notes.trimmingCharacters(in: .whitespacesAndNewlines) }

    // MARK: - Validation

    /// A user-facing problem with the current values, or nil when the form can be saved.
    /// Mirrors the server rules so most mistakes are caught before the request.
    var validationMessage: String? {
        if !vintage.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let year = vintageValue, year >= 1900, year <= Int32(Calendar.current.component(.year, from: .now)) else {
                return "Enter a vintage from 1900 up to this year, or leave it empty for a non-vintage wine."
            }
        }
        if !price.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let value = priceValue, value > 0 else {
                return "Enter a price above zero."
            }
            guard trimmedCurrency?.count == 3 else {
                return "Enter a 3-letter currency code such as EUR."
            }
        }
        if !drinkFrom.trimmingCharacters(in: .whitespaces).isEmpty, drinkFromValue == nil {
            return "Enter the drink window start as a year."
        }
        if !drinkUntil.trimmingCharacters(in: .whitespaces).isEmpty, drinkUntilValue == nil {
            return "Enter the drink window end as a year."
        }
        if let from = drinkFromValue, let until = drinkUntilValue, from > until {
            return "The drink window can't end before it starts."
        }
        if trimmedStorage.count > 100 {
            return "The storage location can be at most 100 characters."
        }
        if trimmedNotes.count > 1000 {
            return "Notes can be at most 1,000 characters."
        }
        return nil
    }

    private static func priceText(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}

/// The input rows shared by the add and edit cellar forms.
struct CellarItemFormFields: View {
    @Binding var state: CellarItemFormState
    /// The vintage is part of an item's identity on the server, so it is read-only when editing.
    var vintageEditable = true

    var body: some View {
        Section("Bottles") {
            if vintageEditable {
                TextField("Vintage (empty for NV)", text: $state.vintage)
                    .keyboardType(.numberPad)
            }
            Stepper(value: $state.quantity, in: 1...1000) {
                Text("Quantity: \(state.quantity)")
            }
        }

        Section("Purchase") {
            HStack {
                TextField("Price per bottle", text: $state.price)
                    .keyboardType(.decimalPad)
                TextField("EUR", text: $state.currency)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .frame(width: 60)
                    .multilineTextAlignment(.trailing)
            }
        }

        Section {
            HStack {
                TextField("From year", text: $state.drinkFrom)
                    .keyboardType(.numberPad)
                Text("to").foregroundStyle(.secondary)
                TextField("Until year", text: $state.drinkUntil)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
            }
        } header: {
            Text("Drink Window")
        } footer: {
            Text("The years when this wine is at its best. Leave empty if you don't know.")
        }

        Section("Details") {
            TextField("Storage location", text: $state.storageLocation)
            TextField("Notes", text: $state.notes, axis: .vertical)
                .lineLimit(2...6)
        }
    }
}
