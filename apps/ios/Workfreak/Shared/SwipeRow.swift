import Observation
import SwiftUI

/// Dok se red prevlači, stranice i liste stoje: potez pripada redu, ne stranici.
@MainActor
@Observable
final class SwipeLock {
    var active = false
    /// Otvorena je kartica preko stranice; dok je tu, prevlačenje ne menja stranicu.
    var modal = false
    /// Kratko ostaje uključeno posle poteza, da podizanje prsta ne okine dugme u redu.
    var swiped = false

    /// Dodir na dugme u redu: ne važi ako je to bio kraj prevlačenja.
    func tap(_ action: () -> Void) {
        if !swiped {
            action()
        }
    }

    func release() {
        active = false
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            if !active {
                swiped = false
            }
        }
    }

    nonisolated init() {}
}

/// Radnja koja se otkriva prevlačenjem reda. Ista radnja uvek postoji i kao dugme.
struct SwipeAction {
    let symbol: String
    let label: String
    let tint: Color
    let action: () -> Void
}

/// Red koji se prevlači: kratak potez otkriva radnju, potez do kraja je odmah izvršava.
/// `leading` se otkriva prevlačenjem udesno, `trailing` prevlačenjem ulevo.
struct SwipeRow<Content: View>: View {
    var leading: SwipeAction?
    var trailing: SwipeAction?
    var cornerRadius: CGFloat = 22
    @ViewBuilder var content: () -> Content

    @Environment(SwipeLock.self) private var lock
    @State private var offset: CGFloat = 0
    @State private var rest: CGFloat = 0
    @State private var tracking = false
    @State private var rejected = false
    @State private var origin: CGPoint?

    private let reveal: CGFloat = 72
    private let commit: CGFloat = 150

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                if let leading, offset > 0 {
                    button(leading)
                }
                Spacer(minLength: 0)
                if let trailing, offset < 0 {
                    button(trailing)
                }
            }
            content()
                .overlay {
                    // Otvoren red se prvim dodirom zatvara, bez radnje ispod prsta.
                    if rest != 0 {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { settle(0) }
                    }
                }
                .offset(x: offset)
        }
        .simultaneousGesture(drag)
        .onDisappear {
            if tracking {
                lock.release()
            }
        }
        .accessibilityActions {
            if let leading {
                Button(leading.label) { leading.action() }
            }
            if let trailing {
                Button(trailing.label) { trailing.action() }
            }
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { value in
                if value.startLocation != origin {
                    origin = value.startLocation
                    rejected = false
                }
                if !tracking {
                    // Pravac se odlučuje jednom, na početku: vodoravan potez pripada redu, ostalo je pomeranje liste.
                    guard !rejected else { return }
                    guard abs(value.translation.width) > abs(value.translation.height) * 1.4 else {
                        rejected = true
                        return
                    }
                    tracking = true
                    lock.active = true
                    lock.swiped = true
                }
                var next = rest + value.translation.width
                if leading == nil { next = min(0, next) }
                if trailing == nil { next = max(0, next) }
                offset = next
            }
            .onEnded { _ in
                origin = nil
                rejected = false
                guard tracking else { return }
                tracking = false
                lock.release()
                if offset > commit, let leading {
                    settle(0)
                    Haptics.press()
                    leading.action()
                } else if offset < -commit, let trailing {
                    settle(0)
                    Haptics.press()
                    trailing.action()
                } else if offset > reveal * 0.6 {
                    settle(reveal)
                } else if offset < -reveal * 0.6 {
                    settle(-reveal)
                } else {
                    settle(0)
                }
            }
    }

    private func settle(_ target: CGFloat) {
        rest = target
        withAnimation(.snappy(duration: 0.25)) {
            offset = target
        }
    }

    private func button(_ item: SwipeAction) -> some View {
        Button {
            settle(0)
            item.action()
        } label: {
            Image(systemName: item.symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: reveal - 8)
                .frame(maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(item.tint))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.label)
    }
}

/// Stranice jedna pored druge. Prevlačenje van redova sa svojom radnjom menja stranicu.
struct Pager<Content: View>: View {
    @Binding var page: Page
    @ViewBuilder var content: (Page) -> Content

    @Environment(SwipeLock.self) private var lock
    @State private var drag: CGFloat = 0
    @State private var dragging = false
    @State private var rejected = false
    @State private var origin: CGPoint?

    private var index: Int {
        Page.allCases.firstIndex(of: page) ?? 0
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            HStack(spacing: 0) {
                ForEach(Page.allCases) { item in
                    content(item)
                        .frame(width: width)
                        .allowsHitTesting(item == page)
                        .accessibilityHidden(item != page)
                        .environment(\.pageVisible, item == page || dragging)
                }
            }
            .scrollDisabled(dragging)
            .offset(x: -CGFloat(index) * width + drag)
            .animation(.snappy(duration: 0.3), value: page)
            .frame(width: width, alignment: .leading)
            .contentShape(Rectangle())
            .simultaneousGesture(swipe(width: width))
        }
    }

    private func swipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 18)
            .onChanged { value in
                if value.startLocation != origin {
                    origin = value.startLocation
                    rejected = false
                }
                // Potez koji je uzeo red ne menja stranicu.
                guard !lock.active, !lock.modal else {
                    if dragging {
                        dragging = false
                        drag = 0
                    }
                    rejected = true
                    return
                }
                if !dragging {
                    guard !rejected else { return }
                    guard abs(value.translation.width) > abs(value.translation.height) * 1.4 else {
                        rejected = true
                        return
                    }
                    dragging = true
                }
                var move = value.translation.width
                if (index == 0 && move > 0) || (index == Page.allCases.count - 1 && move < 0) {
                    move *= 0.25
                }
                drag = move
            }
            .onEnded { value in
                origin = nil
                rejected = false
                guard dragging else { return }
                dragging = false
                var target = index
                let projected = value.predictedEndTranslation.width
                if projected < -width * 0.4 {
                    target += 1
                } else if projected > width * 0.4 {
                    target -= 1
                }
                target = min(Page.allCases.count - 1, max(0, target))
                withAnimation(.snappy(duration: 0.3)) {
                    page = Page.allCases[target]
                    drag = 0
                }
            }
    }
}
