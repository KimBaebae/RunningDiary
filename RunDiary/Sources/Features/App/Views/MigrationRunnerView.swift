import ImageIO
import SwiftUI

/// Displays the bundled, constant-frame-rate GIF using its encoded playback timing.
struct MigrationRunnerView: UIViewRepresentable {
    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        view.image = runningImage() ?? UIImage(named: "migration-still")
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {}

    private func runningImage() -> UIImage? {
        guard let url = Bundle.main.url(forResource: "migration-running", withExtension: "gif"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let gif = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any],
              let delay = gif[kCGImagePropertyGIFDelayTime] as? Double else { return nil }

        let count = CGImageSourceGetCount(source)
        let images = (0..<count).compactMap { index -> UIImage? in
            guard let frame = CGImageSourceCreateImageAtIndex(source, index, nil) else { return nil }
            return UIImage(cgImage: frame)
        }
        guard images.count == count else { return nil }
        return UIImage.animatedImage(with: images, duration: delay * Double(count))
    }
}
