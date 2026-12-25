import AppKit

enum AssetStore {
    private static let ivory = image(named: "ivory")
    private static let forest = image(named: "forest")
    private static let graphite = image(named: "graphite")
    private static let binding = image(named: "ring")
    static let wireFront = wireLayer(rear: false)
    static let wireBack = wireLayer(rear: true)

    static func stock(for kind: PaperKind) -> CGImage? {
        switch kind {
        case .ivory: return ivory
        case .forest: return forest
        case .graphite: return graphite
        }
    }

    private static func wireLayer(rear: Bool) -> CGImage? {
        guard let binding else { return nil }
        let height = binding.height / 2
        return binding.cropping(to: CGRect(x: 0, y: rear ? height : 0, width: binding.width, height: height))
    }

    private static func image(named name: String) -> CGImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}
