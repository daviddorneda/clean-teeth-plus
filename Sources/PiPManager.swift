import AVFoundation
import AVKit
import SwiftUI
import UIKit

/// Lo que se dibuja en la ventana de imagen en imagen.
struct PiPSurface {
    var name: String
    var active: Bool
    var done: Bool
}

struct PiPSnapshot {
    var bigText = ""
    var kicker = ""
    var title = ""
    var side = ""
    var surfaces: [PiPSurface] = []
    var nextTitle = ""
    var next = ""
    var footer = ""
    var pausedText = ""
    var segments = 1
    var segmentIndex = -1
    var areaProgress = 0.0
    var progress = 0.0
    var paused = false
    var finished = false
    var dark = true
}

/// Imagen en imagen: dibuja el temporizador como vídeo (un fotograma cada medio segundo)
/// en una capa de búfers y deja que iOS lo muestre en una ventana flotante.
final class PiPManager: NSObject, ObservableObject,
                        AVPictureInPictureControllerDelegate,
                        AVPictureInPictureSampleBufferPlaybackDelegate {

    let layer = AVSampleBufferDisplayLayer()
    private var controller: AVPictureInPictureController?
    private var playbackPaused = false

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

    func stop() {
        if controller?.isPictureInPictureActive == true { controller?.stopPictureInPicture() }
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
        guard let buffer = Self.pixelBuffer(for: snapshot) else { return }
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

    // MARK: Dibujo

    private static let teal = UIColor(red: 0.33, green: 0.77, blue: 0.82, alpha: 1)
    private static let mint = UIColor(red: 0.36, green: 0.75, blue: 0.52, alpha: 1)

    /// Dibuja un texto reduciendo la letra hasta que cabe en `maxWidth`. Devuelve su alto.
    @discardableResult
    private static func text(_ string: String, size: CGFloat, weight: UIFont.Weight, color: UIColor,
                             at origin: CGPoint, maxWidth: CGFloat, rounded: Bool = false,
                             minSize: CGFloat = 13, centered: Bool = false) -> CGFloat {
        var fontSize = size
        var attrs: [NSAttributedString.Key: Any] = [:]
        var measured = CGSize.zero
        while true {
            var font = UIFont.systemFont(ofSize: fontSize, weight: weight)
            if rounded { font = font.rounded }
            attrs = [.font: font, .foregroundColor: color]
            measured = NSAttributedString(string: string, attributes: attrs).size()
            if measured.width <= maxWidth || fontSize <= minSize { break }
            fontSize -= 1
        }
        let x = centered ? origin.x - min(measured.width, maxWidth) / 2 : origin.x
        NSAttributedString(string: string, attributes: attrs)
            .draw(in: CGRect(x: x, y: origin.y, width: maxWidth, height: measured.height))
        return measured.height
    }

    private static func wedge(center: CGPoint, inner: CGFloat, outer: CGFloat,
                              start: CGFloat, end: CGFloat) -> UIBezierPath {
        let path = UIBezierPath(arcCenter: center, radius: outer, startAngle: start, endAngle: end, clockwise: true)
        path.addArc(withCenter: center, radius: inner, startAngle: end, endAngle: start, clockwise: false)
        path.close()
        return path
    }

    private static func draw(_ s: PiPSnapshot, in ctx: CGContext) {
        let dark = s.dark
        let background = dark ? UIColor(white: 0.07, alpha: 1) : UIColor(white: 0.97, alpha: 1)
        let primary = dark ? UIColor.white : UIColor.black
        let secondary = primary.withAlphaComponent(0.55)
        let faint = primary.withAlphaComponent(0.10)

        background.setFill()
        ctx.fill(CGRect(origin: .zero, size: size))

        // Anillo segmentado con el progreso total por fuera, como en la app.
        let center = CGPoint(x: 172, y: size.height / 2)
        let start = -CGFloat.pi / 2
        let n = max(1, s.segments)
        let gap: CGFloat = (n > 12 ? 2.5 : 4) * .pi / 180
        let span = (.pi * 2) / CGFloat(n)
        for i in 0..<n {
            let a0 = start + span * CGFloat(i) + gap / 2
            let a1 = start + span * CGFloat(i + 1) - gap / 2
            let done = s.finished || i < s.segmentIndex
            teal.withAlphaComponent(done ? 0.55 : 0.13).setFill()
            wedge(center: center, inner: 92, outer: 126, start: a0, end: a1).fill()
            if i == s.segmentIndex && !s.finished {
                // El segmento actual se va llenando según avanza la cara, como en la app.
                let end = a0 + (a1 - a0) * CGFloat(max(0.02, min(1, s.areaProgress)))
                teal.withAlphaComponent(s.paused ? 0.6 : 1).setFill()
                wedge(center: center, inner: 92, outer: 126, start: a0, end: end).fill()
            }
        }
        let track = UIBezierPath(arcCenter: center, radius: 141, startAngle: 0, endAngle: .pi * 2, clockwise: true)
        track.lineWidth = 10
        faint.setStroke()
        track.stroke()
        if s.progress > 0 {
            let arc = UIBezierPath(arcCenter: center, radius: 141, startAngle: start,
                                   endAngle: start + .pi * 2 * CGFloat(min(1, s.progress)), clockwise: true)
            arc.lineWidth = 10
            arc.lineCapStyle = .round
            mint.setStroke()
            arc.stroke()
        }

        // Segundos en el centro.
        let numberColor = primary.withAlphaComponent(s.paused ? 0.55 : 1)
        let numberHeight = text(s.bigText, size: 78, weight: .bold, color: numberColor,
                                at: CGPoint(x: center.x, y: center.y - 52), maxWidth: 150, rounded: true,
                                minSize: 40, centered: true)
        if s.paused, !s.pausedText.isEmpty {
            text(s.pausedText, size: 17, weight: .semibold, color: UIColor.systemOrange,
                 at: CGPoint(x: center.x, y: center.y - 52 + numberHeight - 4), maxWidth: 130, centered: true)
        }

        // Columna de información.
        let x: CGFloat = 340
        let width: CGFloat = size.width - x - 28
        var y: CGFloat = 38
        if !s.kicker.isEmpty {
            y += text(s.kicker, size: 15, weight: .bold, color: mint, at: CGPoint(x: x, y: y), maxWidth: width) + 6
        }
        y += text(s.title, size: 38, weight: .bold, color: primary, at: CGPoint(x: x, y: y),
                  maxWidth: width, rounded: true, minSize: 22) + 14

        if !s.side.isEmpty {
            let font = UIFont.systemFont(ofSize: 26, weight: .semibold)
            let sideWidth = NSAttributedString(string: s.side, attributes: [.font: font]).size().width
            let pill = CGRect(x: x, y: y, width: min(width, sideWidth + 32), height: 44)
            teal.setFill()
            UIBezierPath(roundedRect: pill, cornerRadius: 22).fill()
            text(s.side, size: 26, weight: .semibold, color: .white,
                 at: CGPoint(x: pill.minX + 16, y: pill.minY + 6), maxWidth: pill.width - 32)
            y += 44 + 14
        }

        if s.surfaces.count > 1 {
            var chipX = x
            for surface in s.surfaces {
                let font = UIFont.systemFont(ofSize: 15, weight: .semibold)
                let w = NSAttributedString(string: surface.name, attributes: [.font: font]).size().width + 20
                if chipX + w > x + width { break }
                let rect = CGRect(x: chipX, y: y, width: w, height: 28)
                let chip = UIBezierPath(roundedRect: rect, cornerRadius: 14)
                if surface.active {
                    teal.withAlphaComponent(0.22).setFill()
                    chip.fill()
                    teal.setStroke()
                } else {
                    (surface.done ? mint : faint).withAlphaComponent(surface.done ? 0.9 : 1).setStroke()
                }
                chip.lineWidth = 1.5
                chip.stroke()
                let color: UIColor = surface.active ? teal : (surface.done ? mint : secondary)
                text(surface.name, size: 15, weight: .semibold, color: color,
                     at: CGPoint(x: rect.minX + 10, y: rect.minY + 4), maxWidth: w - 20)
                chipX += w + 8
            }
            y += 28 + 16
        }

        if !s.next.isEmpty {
            y += text(s.nextTitle, size: 14, weight: .semibold, color: secondary, at: CGPoint(x: x, y: y), maxWidth: width) + 2
            text(s.next, size: 20, weight: .semibold, color: primary.withAlphaComponent(0.85),
                 at: CGPoint(x: x, y: y), maxWidth: width)
        }

        // Pie: tiempo total que falta y barra de progreso.
        let barY = size.height - 34
        if !s.footer.isEmpty {
            text(s.footer, size: 18, weight: .semibold, color: secondary,
                 at: CGPoint(x: x, y: barY - 30), maxWidth: width)
        }
        let barRect = CGRect(x: x, y: barY, width: width, height: 8)
        faint.setFill()
        UIBezierPath(roundedRect: barRect, cornerRadius: 4).fill()
        if s.progress > 0 {
            mint.setFill()
            UIBezierPath(roundedRect: CGRect(x: barRect.minX, y: barRect.minY,
                                             width: barRect.width * CGFloat(min(1, s.progress)), height: 8),
                         cornerRadius: 4).fill()
        }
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
