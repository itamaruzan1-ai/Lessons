import UIKit
import UniformTypeIdentifiers

/// File choosing through UIKit, always with a copy. In apps signed by Flare, the in-place way
/// (and SwiftUI's fileImporter, which uses it) shows the file but ignores the tap.
@MainActor
final class FilePicker: NSObject, UIDocumentPickerDelegate {
    private static var live: FilePicker?      // the picker holds its delegate weakly
    private let done: (URL) -> Void
    private init(_ done: @escaping (URL) -> Void) { self.done = done }

    static func open(_ done: @escaping (URL) -> Void) {
        show(UIDocumentPickerViewController(forOpeningContentTypes: [.json, .plainText, .data], asCopy: true), done)
    }
    /// A folder cannot be copied, so this is the only way that asks for the place itself
    static func folder(_ done: @escaping (URL) -> Void) { show(UIDocumentPickerViewController(forOpeningContentTypes: [.folder]), done) }
    static func save(_ file: URL, _ done: @escaping (URL) -> Void) {
        show(UIDocumentPickerViewController(forExporting: [file], asCopy: true), done)
    }
    private static func show(_ p: UIDocumentPickerViewController, _ done: @escaping (URL) -> Void) {
        let me = FilePicker(done)
        live = me; p.delegate = me
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        top?.present(p, animated: true)
    }
    func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        FilePicker.live = nil
        if let u = urls.first { done(u) }
    }
    func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) { FilePicker.live = nil }
}
