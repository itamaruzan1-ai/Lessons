import Foundation
import MultipeerConnectivity
import CryptoKit
import UIKit

/// Direct link between the iPhone and the iPad, over Wi-Fi or Bluetooth. No server.
/// Both hold the same pairing code. Everything sent is encrypted with a key made from it.
@MainActor
final class PeerSync: NSObject, ObservableObject {
    static let shared = PeerSync()
    enum State: Equatable { case off, searching, connected(String) }

    @Published private(set) var state: State = .off
    @Published private(set) var code = UserDefaults.standard.string(forKey: "pairCode") ?? ""
    @Published private(set) var last = UserDefaults.standard.object(forKey: "pairAt") as? Date

    private let service = "uzan-lessons"
    private static let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
    private var key: SymmetricKey?
    private var tag = ""
    private var me: MCPeerID?
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var sending: Task<Void, Never>?

    static func make() -> String { String((0..<8).map { _ in letters.randomElement()! }) }
    static func clean(_ s: String) -> String { String(s.uppercased().filter { letters.contains($0) }.prefix(8)) }

    func pair(_ c: String) {
        stop()
        code = c
        UserDefaults.standard.set(c, forKey: "pairCode")
        last = nil; UserDefaults.standard.removeObject(forKey: "pairAt")
        key = nil
        start()
    }

    private func prepare() async {
        guard key == nil, !code.isEmpty else { return }
        let c = code
        // Repeated hashing makes guessing the code expensive
        let bytes = await Task.detached(priority: .userInitiated) { () -> Data in
            var h = Data(SHA256.hash(data: Data(("uzan.lessons." + c).utf8)))
            for _ in 0..<150_000 { h = Data(SHA256.hash(data: h)) }
            return h
        }.value
        guard c == code else { return }
        key = SymmetricKey(data: bytes)
        tag = SHA256.hash(data: bytes + Data("tag".utf8)).prefix(6).map { String(format: "%02x", $0) }.joined()
    }

    func start() {
        guard !code.isEmpty, session == nil, !Store.demo else { return }
        state = .searching
        let c = code
        Task {
            await prepare()
            guard c == code, key != nil, session == nil, UIApplication.shared.applicationState != .background else { return }
            let kind = UIDevice.current.userInterfaceIdiom == .pad ? "אייפד" : "אייפון"
            let peer = MCPeerID(displayName: "\(kind) \(UUID().uuidString.prefix(6))")
            let s = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
            s.delegate = self
            let a = MCNearbyServiceAdvertiser(peer: peer, discoveryInfo: ["t": tag], serviceType: service)
            let b = MCNearbyServiceBrowser(peer: peer, serviceType: service)
            a.delegate = self; b.delegate = self
            me = peer; session = s; advertiser = a; browser = b
            a.startAdvertisingPeer(); b.startBrowsingForPeers()
        }
    }
    func stop() {
        sending?.cancel()
        advertiser?.stopAdvertisingPeer(); browser?.stopBrowsingForPeers(); session?.disconnect()
        advertiser = nil; browser = nil; session = nil; me = nil
        state = code.isEmpty ? .off : .searching
    }
    func unpair() { stop(); code = ""; key = nil; UserDefaults.standard.removeObject(forKey: "pairCode"); state = .off }

    /// Now, and with a moment for it to leave, before another app comes to the front
    func flush() async {
        guard let s = session, !s.connectedPeers.isEmpty else { return }
        send()
        try? await Task.sleep(nanoseconds: 700_000_000)
    }

    /// Sends the whole state. It is small, and merging is safe to repeat.
    func send() {
        sending?.cancel()
        sending = Task {
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled, let s = session, !s.connectedPeers.isEmpty, let key,
                  let box = try? AES.GCM.seal(Store.shared.doc.json(), using: key).combined else { return }
            try? s.send(box, toPeers: s.connectedPeers, with: .reliable)
        }
    }

    /// Equal only when both hold exactly the same data
    private static func digest(_ d: Doc) -> String { SHA256.hash(data: d.json()).map { String(format: "%02x", $0) }.joined() }

    private func got(_ data: Data) {
        guard let key, let box = try? AES.GCM.SealedBox(combined: data), let raw = try? AES.GCM.open(box, using: key) else { return }
        // The other device says up to which change it has everything
        if raw.starts(with: Data("ack:".utf8)) {
            let mine = Store.shared.doc
            if String(decoding: raw.dropFirst(4), as: UTF8.self) == PeerSync.digest(mine) { Backup.mark("peerMark", mine); LinkTrail.shared.arrived(mine) }
            return
        }
        guard let doc = try? Doc.read(raw) else { return }
        LinkTrail.shared.arrived(doc)
        last = Date(); UserDefaults.standard.set(last, forKey: "pairAt")
        if Store.shared.absorb(doc) { send() }
        let have = Data(("ack:" + PeerSync.digest(Store.shared.doc)).utf8)
        if let s = session, !s.connectedPeers.isEmpty, let box = try? AES.GCM.seal(have, using: key).combined { try? s.send(box, toPeers: s.connectedPeers, with: .reliable) }
        if doc.sorted() == Store.shared.doc.sorted() { Backup.mark("peerMark", Store.shared.doc) }
    }
}

extension PeerSync: MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    nonisolated func session(_ s: MCSession, peer: MCPeerID, didChange st: MCSessionState) {
        let up = st == .connected, name = String(peer.displayName.split(separator: " ").first ?? "")
        Task { @MainActor in
            guard s === self.session else { return }
            if up { self.state = .connected(name); self.send() }
            else if st == .notConnected, s.connectedPeers.isEmpty {
                self.state = .searching
                self.browser?.stopBrowsingForPeers(); self.browser?.startBrowsingForPeers()
            }
        }
    }
    nonisolated func session(_ s: MCSession, didReceive data: Data, fromPeer: MCPeerID) { Task { @MainActor in self.got(data) } }
    nonisolated func session(_ s: MCSession, didReceive stream: InputStream, withName: String, fromPeer: MCPeerID) {}
    nonisolated func session(_ s: MCSession, didStartReceivingResourceWithName: String, fromPeer: MCPeerID, with: Progress) {}
    nonisolated func session(_ s: MCSession, didFinishReceivingResourceWithName: String, fromPeer: MCPeerID, at: URL?, withError: Error?) {}

    nonisolated func advertiser(_ a: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer: MCPeerID, withContext c: Data?, invitationHandler h: @escaping (Bool, MCSession?) -> Void) {
        let sent = c.flatMap { String(data: $0, encoding: .utf8) }
        Task { @MainActor in
            let ok = !self.tag.isEmpty && sent == self.tag && self.session != nil
            h(ok, ok ? self.session : nil)
        }
    }
    nonisolated func browser(_ b: MCNearbyServiceBrowser, foundPeer p: MCPeerID, withDiscoveryInfo i: [String: String]?) {
        Task { @MainActor in
            // Only one side invites, so that the two do not collide
            guard let s = self.session, let me = self.me, i?["t"] == self.tag, me.displayName > p.displayName, !s.connectedPeers.contains(p) else { return }
            b.invitePeer(p, to: s, withContext: Data(self.tag.utf8), timeout: 20)
        }
    }
    nonisolated func browser(_ b: MCNearbyServiceBrowser, lostPeer: MCPeerID) {}
}
