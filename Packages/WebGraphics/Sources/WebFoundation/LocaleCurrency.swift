// `Locale.Currency` on wasm: a currency by its ISO 4217 code. It lives here, beside `Locale`,
// so every module sees one type (StoreKit's transactions name it); the locale's own currency
// and the list of codes come with WebFoundationFormats, which holds the region table.
#if os(WASI)
extension Locale {
    /// A currency, by its ISO 4217 code ("USD").
    public struct Currency: Hashable, Sendable, Codable, ExpressibleByStringLiteral, CustomStringConvertible, CustomDebugStringConvertible {
        public let identifier: String
        public init(_ identifier: String) { self.identifier = identifier }
        public init(stringLiteral value: String) { self.identifier = value }
        public var description: String { identifier }
        public var debugDescription: String { identifier }
        /// Whether the code is one of ISO 4217's (`isoCurrencies`), in either case.
        public var isISOCurrency: Bool { Self._isoCodes.contains(identifier.uppercased()) }
        /// The currency of no known code, ISO 4217's "no currency" code, as Foundation's is.
        public static let unknown = Currency("xxx")

        /// ISO 4217's current codes (list one, 2025), the funds and the precious metals included.
        package static let _isoCodes: Set<String> = Set("""
            AED AFN ALL AMD ANG AOA ARS AUD AWG AZN BAM BBD BDT BGN BHD BIF BMD BND BOB BOV BRL BSD BTN BWP BYN BZD
            CAD CDF CHE CHF CHW CLF CLP CNY COP COU CRC CUC CUP CVE CZK DJF DKK DOP DZD EGP ERN ETB EUR FJD FKP
            GBP GEL GHS GIP GMD GNF GTQ GYD HKD HNL HTG HUF IDR ILS INR IQD IRR ISK JMD JOD JPY KES KGS KHR KMF
            KPW KRW KWD KYD KZT LAK LBP LKR LRD LSL LYD MAD MDL MGA MKD MMK MNT MOP MRU MUR MVR MWK MXN MXV MYR
            MZN NAD NGN NIO NOK NPR NZD OMR PAB PEN PGK PHP PKR PLN PYG QAR RON RSD RUB RWF SAR SBD SCR SDG SEK
            SGD SHP SLE SLL SOS SRD SSP STN SVC SYP SZL THB TJS TMT TND TOP TRY TTD TWD TZS UAH UGX USD USN UYI
            UYU UYW UZS VED VES VND VUV WST XAF XAG XAU XBA XBB XBC XBD XCD XCG XDR XOF XPD XPF XPT XSU XTS XUA
            XXX YER ZAR ZMW ZWG ZWL
            """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init))
    }
}
#endif
