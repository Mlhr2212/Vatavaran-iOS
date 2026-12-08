import Foundation

/// What a screen section is doing right now. Each data source gets its own, so one
/// failing source never blanks the whole screen.
enum LoadState<Value> {
    case loading
    case loaded(Value)
    case failed(String)
}
