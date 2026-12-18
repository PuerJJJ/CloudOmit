import AppKit
import SwiftUI

enum AppVisualStyle {
    static let glass = "glass"
    static let classic = "classic"
    static let previewBackground = Color.white
}

struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    let state: NSVisualEffectView.State

    func makeNSView(context: Context) -> NSVisualEffectView {
        let effect = NSVisualEffectView()
        effect.material = material
        effect.blendingMode = blendingMode
        effect.state = state
        effect.isEmphasized = true
        return effect
    }

    func updateNSView(_ effect: NSVisualEffectView, context: Context) {
        effect.material = material
        effect.blendingMode = blendingMode
        effect.state = state
        effect.isEmphasized = true
    }
}

private struct PreviewDesktopBackdrop: View {
    var body: some View {
        AppVisualStyle.previewBackground
            .ignoresSafeArea()
    }
}

struct GlassBackdrop: View {
    let style: String
    let previewDesktop: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var glassActive: Bool {
        style == AppVisualStyle.glass && !reduceTransparency
    }

    var body: some View {
        ZStack {
            if glassActive {
                if previewDesktop {
                    PreviewDesktopBackdrop()
                } else {
                    VisualEffectView(
                        material: .underWindowBackground,
                        blendingMode: .behindWindow,
                        state: .active
                    )
                    .ignoresSafeArea()
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color(red: 0.08, green: 0.12, blue: 0.23).opacity(0.30), Color(red: 0.05, green: 0.10, blue: 0.16).opacity(0.22)]
                            : [Color.white.opacity(0.08), Color(red: 0.81, green: 0.91, blue: 1.0).opacity(0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .ignoresSafeArea()
                    RadialGradient(
                        colors: [Color.cyan.opacity(colorScheme == .dark ? 0.16 : 0.11), .clear],
                        center: .topTrailing,
                        startRadius: 20,
                        endRadius: 560
                    )
                    .ignoresSafeArea()
                }
            } else {
                Color(nsColor: .windowBackgroundColor)
                    .ignoresSafeArea()
                LinearGradient(
                    colors: [Color.accentColor.opacity(0.06), Color.clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            }
        }
    }
}

struct WindowSurfaceConfigurator: NSViewRepresentable {
    let useGlass: Bool

    final class SurfaceView: NSView {
        var useGlass = true {
            didSet { applyWindowSurface() }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            applyWindowSurface()
        }

        func applyWindowSurface() {
            guard let window else { return }
            if !window.styleMask.contains(.fullSizeContentView) {
                window.styleMask.insert(.fullSizeContentView)
            }
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = useGlass
            window.titlebarSeparatorStyle = .none
            window.isOpaque = !useGlass
            window.backgroundColor = useGlass ? .clear : .windowBackgroundColor
            window.invalidateShadow()
        }
    }

    func makeNSView(context: Context) -> SurfaceView {
        let view = SurfaceView()
        view.useGlass = useGlass
        return view
    }

    func updateNSView(_ view: SurfaceView, context: Context) {
        view.useGlass = useGlass
    }
}

private struct GlassSurfaceModifier: ViewModifier {
    let radius: CGFloat
    let tint: Color?
    let interactive: Bool
    @AppStorage("visualStyle") private var visualStyle = AppVisualStyle.glass
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if visualStyle == AppVisualStyle.glass && !reduceTransparency {
            if #available(macOS 26.0, *) {
                content
                    .background(.ultraThinMaterial, in: shape)
                    .background(Color.white.opacity(colorScheme == .dark ? 0.035 : 0.10), in: shape)
                    .background(tint ?? Color.clear, in: shape)
                    .glassEffect(.regular.interactive(interactive), in: shape)
                    .overlay {
                        shape.strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.52), lineWidth: 0.8)
                    }
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.10), radius: 14, y: 7)
            } else {
                content
                    .background(.ultraThinMaterial, in: shape)
                    .background(Color.white.opacity(colorScheme == .dark ? 0.035 : 0.10), in: shape)
                    .overlay {
                        shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8)
                    }
                    .shadow(color: .black.opacity(0.10), radius: 16, y: 8)
            }
        } else {
            content
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.94), in: shape)
                .overlay {
                    shape.strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.6)
                }
        }
    }
}

extension View {
    func glassSurface(cornerRadius: CGFloat = 18, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassSurfaceModifier(radius: cornerRadius, tint: tint, interactive: interactive))
    }

    func panelSurface(cornerRadius: CGFloat = 18) -> some View {
        modifier(GlassPanelSurfaceModifier(radius: cornerRadius))
    }
}

private struct GlassPanelSurfaceModifier: ViewModifier {
    let radius: CGFloat
    @AppStorage("visualStyle") private var visualStyle = AppVisualStyle.glass
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if visualStyle == AppVisualStyle.glass && !reduceTransparency {
            content
                .background(.ultraThinMaterial, in: shape)
                .background(Color.white.opacity(colorScheme == .dark ? 0.035 : 0.10), in: shape)
                .overlay {
                    shape.strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.55), lineWidth: 0.8)
                }
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.21 : 0.09), radius: 14, y: 7)
        } else {
            content
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.94), in: shape)
                .overlay {
                    shape.strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.6)
                }
        }
    }
}
