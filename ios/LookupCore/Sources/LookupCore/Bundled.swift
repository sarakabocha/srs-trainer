import Foundation

#if SWIFT_PACKAGE
extension LookupDictionary {
    /// The dictionary shipped inside the app.
    public static func bundled() throws -> LookupDictionary {
        guard let url = Bundle.module.url(forResource: "dictionary", withExtension: "tsv") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try LookupDictionary(contentsOf: url)
    }
}
#endif
