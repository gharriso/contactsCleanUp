import Foundation

/// Normalizes phone numbers for deduplication.
/// Two numbers are considered duplicates if they represent the same subscriber number,
/// regardless of country code prefix or formatting characters.
enum PhoneNormalizer {
    /// Returns the digits-only string, stripping all non-digit characters.
    static func digitsOnly(_ number: String) -> String {
        number.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
    }

    /// Returns a canonical key used for deduplication.
    /// Strips leading country codes (1–3 digits) so that "+1 555 123 4567" and "555 123 4567"
    /// compare as equal, while still distinguishing genuinely different numbers.
    static func canonicalKey(_ number: String) -> String {
        let digits = digitsOnly(number)
        // Keep the last 10 digits as the canonical subscriber number (handles most cases).
        // If fewer than 10 digits, use as-is.
        if digits.count > 10 {
            return String(digits.suffix(10))
        }
        return digits
    }

    /// Returns true if two phone number strings are duplicates.
    static func areDuplicates(_ a: String, _ b: String) -> Bool {
        let ka = canonicalKey(a)
        let kb = canonicalKey(b)
        return !ka.isEmpty && ka == kb
    }
}
