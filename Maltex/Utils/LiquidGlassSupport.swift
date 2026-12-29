import SwiftUI

/// macOS 26 原生 Liquid Glass 渐进增强入口；旧系统回退到 macOS 14 兼容外观。
/// 仅用于控制层、导航层、悬浮胶囊与操作按钮，不用于列表行或数据卡片。
struct GlassGroupContainer<Content: View>: View {
    private let spacing: CGFloat?
    private let content: Content

    init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}

extension View {
    func maltexGlassButtonStyle(prominent: Bool = false) -> some View {
        modifier(MaltexGlassButtonStyleModifier(prominent: prominent))
    }

    func maltexSoftScrollEdgeEffect(for edges: Edge.Set = [.top, .bottom]) -> some View {
        modifier(MaltexSoftScrollEdgeEffectModifier(edges: edges))
    }

    func maltexGlassCapsule(
        tint: Color? = nil,
        interactive: Bool = false,
        fallbackFill: Color = Color.secondary.opacity(0.12)
    ) -> some View {
        modifier(
            MaltexGlassCapsuleModifier(
                tint: tint,
                interactive: interactive,
                fallbackFill: fallbackFill
            )
        )
    }
}

private struct MaltexGlassButtonStyleModifier: ViewModifier {
    let prominent: Bool

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                content.buttonStyle(.glassProminent)
            } else {
                content.buttonStyle(.glass)
            }
        } else if prominent {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

private struct MaltexSoftScrollEdgeEffectModifier: ViewModifier {
    let edges: Edge.Set

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: edges)
        } else {
            content
        }
    }
}

private struct MaltexGlassCapsuleModifier: ViewModifier {
    let tint: Color?
    let interactive: Bool
    let fallbackFill: Color

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(glassValue, in: .capsule)
        } else {
            content.background(Capsule().fill(fallbackFill))
        }
    }

    @available(macOS 26.0, *)
    private var glassValue: Glass {
        var glass = Glass.regular
        if let tint {
            glass = glass.tint(tint)
        }
        if interactive {
            glass = glass.interactive()
        }
        return glass
    }
}
