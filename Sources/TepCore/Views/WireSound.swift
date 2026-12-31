/// What the host is asked to do about a sound.
package struct WireSound: Codable, Equatable, Sendable {
    public let id: UInt64
    public let action: TepSoundRequest.Action
    /// Nil for a sound of the system that the host knows itself.
    public let path: String?
    public let volume: Double
    public let loops: Int
    public let position: Double

    package init(_ request: TepSoundRequest, systemPath: String? = nil) {
        (id, action, volume, loops, position) = (request.id, request.action, request.volume, request.loops, request.position)
        if case .file(let url) = request.sound { path = url.path } else { path = systemPath }
    }
}
