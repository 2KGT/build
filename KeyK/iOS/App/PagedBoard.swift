import SwiftUI
import UIKit

/// Thanh chuyển trang: nút < > ở hai góc, số trang ở giữa.
struct PageBar: View {
    let titles: [String]
    @Binding var page: Int

    var body: some View {
        HStack {
            arrow("chevron.left", L("Trang trước"), to: page - 1)
            Spacer()
            VStack(spacing: 1) {
                Text(titles.indices.contains(page) ? titles[page] : "").font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(verbatim: "\(page + 1)/\(titles.count)").font(.caption2).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            arrow("chevron.right", L("Trang sau"), to: page + 1)
        }
    }

    private func arrow(_ icon: String, _ label: String, to target: Int) -> some View {
        Button { withAnimation { page = target } } label: {
            Image(systemName: icon).font(.body.weight(.semibold))
                .frame(width: 44, height: 36).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(!titles.indices.contains(target))
        .accessibilityLabel(label)
    }
}

/// UIImageView tự chạy ảnh động (SwiftUI Image chỉ vẽ khung đầu).
struct AnimatedImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> UIImageView {
        let v = UIImageView()
        v.contentMode = .scaleAspectFit
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return v
    }
    func updateUIView(_ v: UIImageView, context: Context) {
        if v.image !== image { v.image = image }
        v.startAnimating()
    }
}

/// Nhấp nhô liên tục cho hình tĩnh.
struct Bob: ViewModifier {
    @State private var up = false
    func body(content: Content) -> some View {
        content.offset(y: up ? -3 : 2)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { up = true }
            }
    }
}

/// Bản xem trước bàn phím nổi: kéo được, đóng được.
struct FloatingKeyboardPreview: View {
    let settings: ThemeSettings
    let wallpaper: UIImage?
    var extraHeight: CGFloat = 0
    @Binding var visible: Bool
    @Environment(\.colorScheme) private var scheme
    @State private var offset: CGSize = .zero
    @GestureState private var drag: CGSize = .zero

    var body: some View {
        if visible {
            let file = Wallpaper.url.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            let active = settings.wallpaperActive(fileExists: file)
            VStack(spacing: 4) {
                HStack {
                    Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                    Text(L("Xem trước")).font(.caption.weight(.semibold))
                    Spacer()
                    Button { visible = false } label: { Image(systemName: "xmark.circle.fill").font(.title3) }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(L("Đóng xem trước"))
                }
                .padding(.horizontal, 10).padding(.top, 6)
                .contentShape(Rectangle())
                .gesture(DragGesture()
                    .updating($drag) { v, state, _ in state = v.translation }
                    .onEnded { v in
                        offset.width += v.translation.width
                        offset.height += v.translation.height
                    })
                ThemePreview(palette: settings.palette(systemDark: scheme == .dark, wallpaperActive: active),
                             wallpaper: active ? (wallpaper ?? ThemeSettingsView.loadPreviewImage()) : nil,
                             dim: settings.dim, large: true, systemDark: scheme == .dark,
                             keyStyle: settings.effectiveKeyStyle)
                    .frame(height: min(max(160 + extraHeight, 130), 240))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .allowsHitTesting(false)
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 18).fill(.regularMaterial))
            .shadow(radius: 10)
            .padding(.horizontal, 12)
            .padding(.bottom, 132)   // trên thanh tab nổi
            .offset(x: offset.width + drag.width, y: offset.height + drag.height)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
