/// What a person does to press something, for a sentence that says so.
enum InputWords {
    #if os(macOS)
    static let tap = "Click"
    #else
    static let tap = "Tap"
    #endif
}
