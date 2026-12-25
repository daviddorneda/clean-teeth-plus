import AVFoundation
import AVKit
import SwiftUI
import UIKit

/// Lo que se dibuja en la ventana de imagen en imagen.
struct PiPSnapshot {
    var bigText: String
    var label: String
    var progress: Double
    var paused: Bool
    var debug: String = ""
}

/// Imagen en imagen: dibuja el temporizador como vídeo (un fotograma cada medio segundo)
/// en una capa de búfers y deja que iOS lo muestre en una ventana flotante.
final class PiPManager: NSObject, ObservableObject,
                        AVPictureInPictureControllerDelegate,
                        AVPictureInPictureSampleBufferPlaybackDelegate {

    let layer = AVSampleBufferDisplayLayer()
    private var controller: AVPictureInPictureController?
    private var playbackPaused = false
    private var frameCount = 0

    /// Lo llama la ventana flotante al pulsar play/pausa.
    var onSetPlaying: ((Bool) -> Void)?

    static var isSupported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    override init() {
        super.init()
        layer.videoGravity = .resizeAspect
        var timebase: CMTimebase?
        CMTimebaseCreateWithSourceClock(allocator: kCFAllocatorDefault,
                                        sourceClock: CMClockGetHostTimeClock(),
                                        timebaseOut: &timebase)
        if let timebase {
            CMTimebaseSetTime(timebase, time: CMClockGetTime(CMClockGetHostTimeClock()))
            CMTimebaseSetRate(timebase, rate: 1)
            layer.controlTimebase = timebase
        }
    }

    // MARK: Configuración

    func configure(auto: Bool) {
        guard Self.isSupported else { return }
        if controller == nil {
            let audio = AVAudioSession.sharedInstance()
            try? audio.setCategory(.playback, mode: .default, options: AudioConfig.options)
            try? audio.setActive(true)
            let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: layer,
                                                                    playbackDelegate: self)
            let created = AVPictureInPictureController(contentSource: source)
            created.delegate = self
            created.requiresLinearPlayback = true
            controller = created
        }
        controller?.canStartPictureInPictureAutomaticallyFromInline = auto
    }

    func setAuto(_ auto: Bool) {
        controller?.canStartPictureInPictureAutomaticallyFromInline = auto
    }

    func toggle() {
        guard let controller else { return }
        if controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
        } else {
            controller.startPictureInPicture()
        }
    }

    // MARK: Fotogramas

    func push(_ snapshot: PiPSnapshot) {
        // iOS solo vuelve a preguntar si está en pausa cuando se le avisa: sin esto la ventana
        // se queda congelada en el primer fotograma.
        if snapshot.paused != playbackPaused {
            playbackPaused = snapshot.paused
            controller?.invalidatePlaybackState()
        }
        frameCount += 1
        var shown = snapshot
        shown.debug = "f\(frameCount) \(layer.status.rawValue) pip:\(controller?.isPictureInPictureActive == true ? 1 : 0)"
        guard let buffer = Self.pixelBuffer(for: shown) else { return }
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault,
                                                     imageBuffer: buffer,
                                                     formatDescriptionOut: &format)
        guard let format else { return }
        // Se marca con la hora de la propia capa: así se muestra aunque iOS la tenga en pausa.
        let now = layer.controlTimebase.map { CMTimebaseGetTime($0) } ?? CMClockGetTime(CMClockGetHostTimeClock())
        var timing = CMSampleTimingInfo(duration: .invalid,
                                        presentationTimeStamp: now,
                                        decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault,
                                                 imageBuffer: buffer,
                                                 formatDescription: format,
                                                 sampleTiming: &timing,
                                                 sampleBufferOut: &sample)
        guard let sample else { return }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dict,
                                 Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        if layer.status == .failed { layer.flush() }
        layer.enqueue(sample)
    }

    private static let size = CGSize(width: 640, height: 360)

    private static func pixelBuffer(for snapshot: PiPSnapshot) -> CVPixelBuffer? {
        let rendererFormat = UIGraphicsImageRendererFormat()
        rendererFormat.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: rendererFormat).image { ctx in
            draw(snapshot, in: ctx.cgContext)
        }
        guard let cgImage = image.cgImage else { return nil }

        var buffer: CVPixelBuffer?
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as [String: Any]
        ]
        CVPixelBufferCreate(kCFAllocatorDefault, Int(size.width), Int(size.height),
                            kCVPixelFormatType_32BGRA, attrs as CFDictionary, &buffer)
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer),
                                      width: Int(size.width), height: Int(size.height),
                                      bitsPerComponent: 8,
                                      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                                        | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.draw(cgImage, in: CGRect(origin: .zero, size: size))
        return buffer
    }

    private static func draw(_ s: PiPSnapshot, in ctx: CGContext) {
        UIColor(white: 0.07, alpha: 1).setFill()
        ctx.fill(CGRect(origin: .zero, size: size))

        let center = CGPoint(x: size.width / 2, y: size.height / 2 - 6)
        let radius: CGFloat = 138
        let track = UIBezierPath(arcCenter: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: true)
        track.lineWidth = 18
        UIColor(white: 1, alpha: 0.14).setStroke()
        track.stroke()

        if s.progress > 0 {
            let arc = UIBezierPath(arcCenter: center, radius: radius,
                                   startAngle: -.pi / 2,
                                   endAngle: -.pi / 2 + .pi * 2 * CGFloat(min(1, s.progress)),
                                   clockwise: true)
            arc.lineWidth = 18
            arc.lineCapStyle = .round
            UIColor(red: 0.33, green: 0.77, blue: 0.82, alpha: s.paused ? 0.5 : 1).setStroke()
            arc.stroke()
        }

        let bigAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 112, weight: .bold).rounded,
            .foregroundColor: UIColor.white.withAlphaComponent(s.paused ? 0.6 : 1)
        ]
        let big = NSAttributedString(string: s.bigText, attributes: bigAttrs)
        let bigSize = big.size()
        big.draw(at: CGPoint(x: center.x - bigSize.width / 2, y: center.y - bigSize.height / 2 - 14))

        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 26, weight: .semibold),
            .foregroundColor: UIColor(white: 1, alpha: 0.75)
        ]
        let debugAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedSystemFont(ofSize: 16, weight: .regular),
            .foregroundColor: UIColor(white: 1, alpha: 0.4)
        ]
        NSAttributedString(string: s.debug, attributes: debugAttrs).draw(at: CGPoint(x: 12, y: size.height - 28))

        let label = NSAttributedString(string: s.label, attributes: labelAttrs)
        let labelSize = label.size()
        let maxWidth: CGFloat = 230
        let drawWidth = min(labelSize.width, maxWidth)
        label.draw(in: CGRect(x: center.x - drawWidth / 2, y: center.y + 56, width: drawWidth, height: labelSize.height))
    }

    // MARK: AVPictureInPictureSampleBufferPlaybackDelegate

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    setPlaying playing: Bool) {
        onSetPlaying?(playing)
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        playbackPaused
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    skipByInterval skipInterval: CMTime,
                                    completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

private extension UIFont {
    var rounded: UIFont {
        guard let descriptor = fontDescriptor.withDesign(.rounded) else { return self }
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}

/// Aloja la capa de vídeo en la jerarquía de vistas (iOS lo exige para poder abrir la ventana flotante).
struct PiPHostView: UIViewRepresentable {
    let layer: AVSampleBufferDisplayLayer

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.layer.addSublayer(layer)
        layer.frame = CGRect(x: 0, y: 0, width: 4, height: 4)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
