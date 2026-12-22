/// Currencies the market price service supports.
public enum FiatCurrency: String, CaseIterable, Identifiable, Sendable {
    case usd = "USD", eur = "EUR", gbp = "GBP", cad = "CAD", chf = "CHF", aud = "AUD", jpy = "JPY"

    public var id: Self { self }

    /// ISO 4217 code.
    public var code: String { rawValue }

    public var decimals: Int { self == .jpy ? 0 : 2 }
}
