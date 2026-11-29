import SwiftUI
import DoYourWorkCore

/// A picture waiting to be moved and scaled, so a full-screen cover can be shown for it.
struct CropItem: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// "Move and scale": the photo behind a veil with a circle cut out, pinched and dragged until the
/// right part is in the circle. The maths (how big, how far it can move, what's kept) is
/// `PhotoCrop` in the core, the same on Android.
struct PhotoCropView: View {
    let image: UIImage
    /// The square of the photo that was in the circle, in the image's points.
    let onUse: (CGRect) -> Void
    let onCancel: () -> Void

    @State private var zoom: Double = 1
    @State private var offset = CGSize.zero
    /// The circle's size, kept for "Use photo", which is outside the layout that works it out.
    @State private var circle: Double = 1
    @State private var topInset: CGFloat = 0
    @GestureState private var pinch: Double = 1
    @GestureState private var drag = CGSize.zero

    var body: some View {
        // The bar stays in the safe area, below the status bar and the Dynamic Island; the photo
        // behind it fills the screen without stretching the bar's stack up with it.
        // Inside this full-screen cover SwiftUI reports no safe area, so the window's own top inset
        // keeps the bar below the status bar and the Dynamic Island.
        ZStack(alignment: .top) {
            photo
            bar.padding(.top, max(topInset, 20))
        }
        .ignoresSafeArea()
        .background(WindowInsets { topInset = $0 })
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("photo-crop")
    }

    private var photo: some View {
        GeometryReader { geo in
            // Upright the width decides (less 48); sideways, on an iPad, as big as fits clear of the
            // bar at the top, as on Android.
            let d = max(1, min(geo.size.width - 48, geo.size.height - 2 * (max(topInset, 20) + 44) - 16))
            let crop = PhotoCrop(width: image.size.width, height: image.size.height, circle: d)
            let z = PhotoCrop.clampZoom(zoom * pinch)
            let s = crop.scale(zoom: z)
            let o = crop.clamp(offset: (offset.width + drag.width, offset.height + drag.height), zoom: z)
            ZStack {
                // In an overlay, so a photo zoomed past the screen's size doesn't widen the layout.
                Color.black.overlay {
                    Image(uiImage: image).resizable()
                        .frame(width: image.size.width * s, height: image.size.height * s)
                        .offset(x: o.x, y: o.y)
                }
                .clipped()
                // The veil, with the circle cut out of it.
                Path { p in
                    p.addRect(CGRect(origin: .zero, size: geo.size))
                    p.addEllipse(in: CGRect(x: (geo.size.width - d) / 2, y: (geo.size.height - d) / 2, width: d, height: d))
                }
                .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                .frame(width: geo.size.width, height: geo.size.height)
                .allowsHitTesting(false)
                Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1)
                    .frame(width: d, height: d).allowsHitTesting(false)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                SimultaneousGesture(
                    MagnifyGesture().updating($pinch) { v, state, _ in state = v.magnification }
                        .onEnded { v in
                            zoom = PhotoCrop.clampZoom(zoom * v.magnification)
                            settle(crop)
                        },
                    DragGesture().updating($drag) { v, state, _ in state = v.translation }
                        .onEnded { v in
                            offset.width += v.translation.width; offset.height += v.translation.height
                            settle(crop)
                        }
                )
            )
            .onTapGesture(count: 2) {
                withAnimation(.easeOut(duration: 0.2)) { zoom = zoom < 1.5 ? 2 : 1; settle(crop) }
            }
            .onAppear { circle = d }
            .onChange(of: d) { _, new in circle = new }
        }
    }

    private var bar: some View {
            ZStack {
                Text("Move and scale").fontWeight(.semibold)
                HStack {
                    Button("Cancel") { onCancel() }
                    Spacer()
                    Button("Use photo") {
                        let crop = PhotoCrop(width: image.size.width, height: image.size.height, circle: circle)
                        let c = crop.crop(zoom: zoom, offset: (offset.width, offset.height))
                        onUse(CGRect(x: c.x, y: c.y, width: c.side, height: c.side))
                    }
                    .fontWeight(.bold).accessibilityIdentifier("photo-use")
                }
            }
            .font(.app(.callout)).foregroundStyle(.white)
            .padding(.horizontal, 20).frame(minHeight: 44)
    }

    /// Keeps what's been dragged inside the limits, so a later pinch starts from where it shows.
    private func settle(_ crop: PhotoCrop) {
        let o = crop.clamp(offset: (offset.width, offset.height), zoom: zoom)
        offset = CGSize(width: o.x, height: o.y)
    }
}

/// Reports the top safe-area inset of the window it's in.
private struct WindowInsets: UIViewRepresentable {
    let onChange: (CGFloat) -> Void

    func makeUIView(context: Context) -> Probe { Probe(onChange: onChange) }
    func updateUIView(_ uiView: Probe, context: Context) {}

    final class Probe: UIView {
        let onChange: (CGFloat) -> Void
        private var last: CGFloat = -1
        init(onChange: @escaping (CGFloat) -> Void) { self.onChange = onChange; super.init(frame: .zero) }
        required init?(coder: NSCoder) { nil }
        override func didMoveToWindow() { super.didMoveToWindow(); report() }
        override func safeAreaInsetsDidChange() { super.safeAreaInsetsDidChange(); report() }
        override func layoutSubviews() { super.layoutSubviews(); report() }
        private func report() {
            guard let top = window?.safeAreaInsets.top, top != last else { return }
            last = top
            DispatchQueue.main.async { [onChange] in onChange(top) }
        }
    }
}
