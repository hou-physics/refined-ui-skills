import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// Frost Shockwave（来自海獭德语 2026-12-03"问 Albert"的打开动画，第四版定稿）。
// 用法见同目录上一级的 SKILL.md。只依赖 SwiftUI；着色器在 FrostShockwave.metal。

// MARK: - 配色

/// 四个色：outer（光带外侧）、mid、inner（光带里侧）、pale（最浅，只用在收尾光晕里）。
public struct FrostShockwavePalette: Sendable {
    public var outer: Color
    public var mid: Color
    public var inner: Color
    public var pale: Color
    /// 深色外观下光带的透明度、浅色外观下的透明度。
    public var darkAlpha: Double = 0.45
    public var lightAlpha: Double = 0.5

    public init(outer: Color, mid: Color, inner: Color, pale: Color) {
        self.outer = outer; self.mid = mid; self.inner = inner; self.pale = pale
    }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }

    /// Frost：薄荷、青蓝、带一点青柠，清爽（定稿）。
    public static let frost = FrostShockwavePalette(outer: rgb(50, 170, 210), mid: rgb(40, 190, 150),
                                                    inner: rgb(140, 210, 90), pale: rgb(180, 235, 215))
    /// Halo：橙 → 琥珀 → 金，暖。
    public static let halo = FrostShockwavePalette(outer: rgb(255, 150, 60), mid: rgb(255, 190, 70),
                                                   inner: rgb(255, 225, 120), pale: rgb(255, 245, 210))
    /// Aurora：紫 → 粉 → 蓝。
    public static let aurora = FrostShockwavePalette(outer: rgb(120, 90, 230), mid: rgb(220, 110, 200),
                                                     inner: rgb(90, 170, 250), pale: rgb(230, 215, 255))
}

// MARK: - 参数与曲线（纯函数，可单测）

public enum FrostShockwaveMath {
    /// 波本身多长（秒）。收尾光晕在 duration × endAt 时结束。
    public static let duration: TimeInterval = 0.9
    /// 点下以后先等多久再扫（秒）：让底下的新页面先画好，扫开时不露空页。
    public static let lead: TimeInterval = 0.15
    /// 曲线有多"冲"：1 − e^(−k t)。越大越像"一下子铺开"。
    public static let k: Double = 4.5
    /// 椭圆：竖 / 横，和转角（负 = 右上倾，y 朝下）。
    public static let aspect: CGFloat = 0.55
    public static let angle: Double = -12 * .pi / 180
    /// 光带高斯 σ（点）：大 = 弥散的雾，小 = 一道线。
    public static let bandWidth: CGFloat = 95
    /// 透镜那一圈宽（点）、峰值偏移（点）、色散峰值（点）：都要小，"有一点点扭曲"。
    public static let frontWidth: CGFloat = 90
    public static let maxRefraction: Double = 2.5
    public static let maxChroma: Double = 0.8
    /// 露出圈比光带中心落后多少（点）、柔边多宽（点）。
    public static let revealBehind: CGFloat = 40
    public static let revealSoftEdge: CGFloat = 160
    /// 光带过去后留下那层淡色的峰值。
    public static let washPeak: Double = 0.28
    /// 收尾光晕：按 q（= 已过时间 / duration）从 edgeStart 亮起、edgePeak 最亮、edgeEnd 没了。
    public static let edgeStart: Double = 0.55
    public static let edgePeak: Double = 0.8
    public static let edgeEnd: Double = 1.35
    public static let endAt: Double = 1.4
    /// 屏幕圆角（收尾光晕贴着它走）。iPhone 约 55，Mac 窗口约 10–12。
    public static let cornerRadius: CGFloat = 55

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private static func smooth(_ x: Double) -> Double { let c = clamp(x); return c * c * (3 - 2 * c) }

    public static func ease(_ t: Double) -> Double {
        let c = clamp(t)
        return (1 - exp(-k * c)) / (1 - exp(-k))
    }

    /// 椭圆距离（和 .metal 里同一条式子）。
    public static func ellipticDistance(_ p: CGPoint, from o: CGPoint) -> CGFloat {
        let vx = Double(p.x - o.x), vy = Double(p.y - o.y)
        let c = cos(-angle), s = sin(-angle)
        return CGFloat(hypot(c * vx - s * vy, (s * vx + c * vy) / Double(aspect)))
    }

    /// 光带最后推到多远：露出圈（扣掉柔边）到头时盖住最远的角。
    public static func maxRadius(origin: CGPoint, in size: CGSize) -> CGFloat {
        let corners = [CGPoint.zero, CGPoint(x: size.width, y: 0), CGPoint(x: 0, y: size.height), CGPoint(x: size.width, y: size.height)]
        let far = corners.map { ellipticDistance($0, from: origin) }.max() ?? 0
        return far + revealBehind + revealSoftEdge + 20
    }

    public static func radius(progress p: Double, origin: CGPoint, in size: CGSize) -> CGFloat {
        maxRadius(origin: origin, in: size) * CGFloat(ease(p))
    }

    public static func revealRadius(progress p: Double, origin: CGPoint, in size: CGSize) -> CGFloat {
        max(0, radius(progress: p, origin: origin, in: size) - revealBehind)
    }

    public static func bandOpacity(_ p: Double) -> Double {
        let c = clamp(p)
        guard c > 0 else { return 0 }
        return smooth(c / 0.1) * pow(1 - c, 1.1)
    }

    public static func refraction(_ p: Double) -> Double { maxRefraction * pow(1 - clamp(p), 1.2) }
    public static func chroma(_ p: Double) -> Double { maxChroma * pow(1 - clamp(p), 1.2) }

    public static func washOpacity(_ q: Double) -> Double {
        let c = clamp(q)
        guard c > 0 else { return 0 }
        return washPeak * smooth(c / 0.12) * pow(1 - c, 1.6)
    }

    public static func edgeOpacity(_ q: Double) -> Double {
        if q <= edgeStart || q >= edgeEnd { return 0 }
        return q < edgePeak ? smooth((q - edgeStart) / (edgePeak - edgeStart)) : 1 - smooth((q - edgePeak) / (edgeEnd - edgePeak))
    }

    /// 整个效果（含等待和收尾光晕）总共多久（秒）。
    public static var total: TimeInterval { lead + duration * endAt }
}

// MARK: - 快照

#if canImport(UIKit)
public typealias FrostShockwaveImage = UIImage
#elseif canImport(AppKit)
public typealias FrostShockwaveImage = NSImage
#endif

/// 点下那一刻给当前窗口拍一张。为什么要快照：UIKit/AppKit 托管的滚动视图、输入框进不了 SwiftUI 着色器，拍下来的图可以。
@MainActor
public enum FrostShockwaveSnapshot {
    public static func capture() -> FrostShockwaveImage? {
        #if canImport(UIKit)
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
            .flatMap(\.windows)
        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first, window.bounds.width > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(window.screen.scale, 2)   // 2 倍够了，3 倍拍图慢、着色器取样也慢
        format.opaque = true
        return UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
        #elseif canImport(AppKit)
        guard let view = NSApp.keyWindow?.contentView, view.bounds.width > 0,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(rep)
        return image
        #endif
    }
}

// MARK: - 控制器

/// 一次冲击波：起点（窗口坐标）、开始时刻、快照。
public struct FrostShockwaveWave: Equatable {
    public let id = UUID()
    public let origin: CGPoint
    public let start: Date
    public let snapshot: FrostShockwaveImage
    public static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

/// 发一次波：fire(from:) 先拍屏、立刻调 open()（新页面马上在底下打开，不要淡入），波放完自己撤掉。
@MainActor
@Observable
public final class FrostShockwave {
    public private(set) var wave: FrostShockwaveWave?
    public var palette: FrostShockwavePalette

    public init(palette: FrostShockwavePalette = .frost) { self.palette = palette }

    /// origin：手指按下的位置，窗口坐标（.global）。open：把目标页面打开（同步、不带动画）。
    public func fire(from origin: CGPoint, reduceMotion: Bool = false, open: () -> Void) {
        guard wave == nil else { return }                 // 正在放：不重放
        guard !reduceMotion, let shot = FrostShockwaveSnapshot.capture() else {
            withAnimation(.easeOut(duration: 0.22)) { open() }   // 减弱动态效果 / 拍不到：普通淡入
            return
        }
        let w = FrostShockwaveWave(origin: origin, start: Date(), snapshot: shot)
        wave = w
        var still = Transaction(); still.disablesAnimations = true
        withTransaction(still) { open() }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(FrostShockwaveMath.total + 0.05))
            if self?.wave?.id == w.id { self?.wave = nil }
        }
    }

    /// 目标页面被关掉时调一下，别把冲击波那层留在屏幕上。
    public func cancel() { wave = nil }
}

// MARK: - 那一层

public extension View {
    /// 挂在"最外层"：必须盖在新打开的页面上面（overlay 的顺序：先页面，后这一层）。
    func frostShockwaveLayer(_ fx: FrostShockwave) -> some View {
        overlay {
            if let wave = fx.wave {
                FrostShockwaveOverlay(wave: wave, palette: fx.palette)
            }
        }
    }
}

public struct FrostShockwaveOverlay: View {
    let wave: FrostShockwaveWave
    let palette: FrostShockwavePalette
    @Environment(\.colorScheme) private var scheme

    public init(wave: FrostShockwaveWave, palette: FrostShockwavePalette) {
        self.wave = wave; self.palette = palette
    }

    public var body: some View {
        GeometryReader { geo in
            let frame = geo.frame(in: .global)
            let o = CGPoint(x: wave.origin.x - frame.minX, y: wave.origin.y - frame.minY)
            TimelineView(.animation) { context in
                let q = max(0, (context.date.timeIntervalSince(wave.start) - FrostShockwaveMath.lead) / FrostShockwaveMath.duration)
                layer(size: geo.size, origin: o, p: min(1, q), q: q)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)          // 底下已经是新页面：放的时候就能点、能打字
        .accessibilityHidden(true)
    }

    private func layer(size: CGSize, origin o: CGPoint, p: Double, q: Double) -> some View {
        let dark = scheme == .dark
        let M = FrostShockwaveMath.self
        #if canImport(UIKit)
        let image = Image(uiImage: wave.snapshot)
        #else
        let image = Image(nsImage: wave.snapshot)
        #endif
        return image
            .resizable()
            .frame(width: size.width, height: size.height)
            .layerEffect(
                ShaderLibrary.frostShockwave(
                    .float2(o), .float(Float(M.angle)), .float(M.aspect),
                    .float(M.radius(progress: p, origin: o, in: size)), .float(M.frontWidth),
                    .float(M.refraction(p)), .float(M.chroma(p)),
                    .float(M.bandWidth),
                    .float(Float(M.bandOpacity(p) * (dark ? palette.darkAlpha : palette.lightAlpha))),
                    .color(palette.outer), .color(palette.mid), .color(palette.inner), .color(palette.pale),
                    .float(dark ? 1 : 0),
                    .float(M.revealRadius(progress: p, origin: o, in: size)), .float(M.revealSoftEdge),
                    .float(Float(M.washOpacity(q) * (dark ? 1 : 0.8))),
                    .float(Float(M.edgeOpacity(q) * (dark ? 0.9 : 0.75))),
                    .float(Float(q)), .float(M.cornerRadius),
                    .float2(size)
                ),
                maxSampleOffset: CGSize(width: 24, height: 24)
            )
    }
}
