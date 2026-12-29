import SwiftUI
import UIKit

private enum CoverTurnSide { case front, back }

struct ReadingDesk: View {
    @ObservedObject var desk: DeskStore
    let layout: DeskLayout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turningCoverSide: CoverTurnSide?

    var body: some View {
        let single = layout.count == 1
        let closed = layout.first == 0 || desk.readingBackCover || turningCoverSide != nil
        let showingBack = turningCoverSide == .back || (turningCoverSide == nil && desk.readingBackCover)
        let boardWidth = !single && closed ? layout.book.width / 2 : layout.book.width
        let boardX = !single && closed
            ? layout.book.midX + (showingBack ? -boardWidth / 2 : boardWidth / 2)
            : layout.book.midX
        ZStack {
            RoundedRectangle(cornerRadius: max(5, 10 * layout.scale))
                .fill(desk.book.coverColor.color)
                .frame(width: boardWidth + 18 * layout.scale, height: layout.book.height + 18 * layout.scale)
                .shadow(color: .black.opacity(0.3), radius: 7, y: 5)
                .position(x: boardX, y: layout.book.midY)
                .allowsHitTesting(false)
            if reduceMotion {
                StillPages(book: desk.book, first: layout.first, single: single)
                    .frame(width: layout.book.width, height: layout.book.height)
                    .shadow(color: .black.opacity(0.28), radius: 7, y: 6)
                    .gesture(DragGesture(minimumDistance: 22).onEnded { drag in
                        let forward = drag.translation.width < 0
                        let target = single && forward && layout.first == desk.book.pageCount ? desk.backCoverIndex
                            : (single && !forward && desk.readingBackCover ? desk.book.pageCount
                               : layout.destination(forward ? 1 : -1))
                        desk.go(target)
                    })
            } else {
                PageReader(desk: desk, first: layout.first, single: single, turningCoverSide: $turningCoverSide)
                    .id(single)
                    .frame(width: layout.book.width, height: layout.book.height)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
    }
}

private struct StillPages: View {
    let book: Journal
    let first: Int
    let single: Bool
    var body: some View {
        HStack(spacing: 0) {
            if !single && first == 0 { Color.clear }
            if first < book.pages.count {
                Image(uiImage: book.readingImage(first)).resizable().aspectRatio(0.75, contentMode: .fit)
            } else {
                book.coverColor.color
            }
            if !single && first > 0 {
                if first < book.pageCount {
                    Image(uiImage: book.readingImage(first + 1)).resizable().aspectRatio(0.75, contentMode: .fit)
                } else { Color.clear }
            }
        }
    }
}

// Swiping, curling a corner, releasing and cancelling are all handled by UIKit.
// A negative index represents the empty tabletop beside a closed front cover.
private struct PageReader: UIViewControllerRepresentable {
    @ObservedObject var desk: DeskStore
    let first: Int
    let single: Bool
    @Binding var turningCoverSide: CoverTurnSide?

    func makeCoordinator() -> Coordinator {
        Coordinator(desk: desk, single: single, turningCoverSide: $turningCoverSide)
    }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let spine: UIPageViewController.SpineLocation = single ? .min : .mid
        let pager = UIPageViewController(transitionStyle: .pageCurl,
            navigationOrientation: .horizontal, options: [.spineLocation: NSNumber(value: spine.rawValue)])
        pager.view.backgroundColor = .clear
        pager.view.isOpaque = false
        pager.view.clipsToBounds = false
        pager.view.layer.shadowColor = UIColor.black.cgColor
        pager.view.layer.shadowOpacity = 0.28
        pager.view.layer.shadowRadius = 7
        pager.view.layer.shadowOffset = CGSize(width: 0, height: 6)
        pager.isDoubleSided = !single
        pager.dataSource = context.coordinator
        pager.delegate = context.coordinator
        context.coordinator.show(first, in: pager, animated: false)
        return pager
    }

    func updateUIViewController(_ pager: UIPageViewController, context: Context) {
        context.coordinator.show(first, in: pager, animated: true)
    }

    static func dismantleUIViewController(_ pager: UIPageViewController, coordinator: Coordinator) {
        coordinator.disposed = true
        pager.dataSource = nil
        pager.delegate = nil
    }

    @MainActor final class Coordinator: NSObject, UIPageViewControllerDelegate, UIPageViewControllerDataSource {
        let desk: DeskStore
        let single: Bool
        var disposed = false
        private var busy = false
        private var shown: Int?
        private var pending: Int?
        private var turningCoverSide: Binding<CoverTurnSide?>

        init(desk: DeskStore, single: Bool, turningCoverSide: Binding<CoverTurnSide?>) {
            self.desk = desk
            self.single = single
            self.turningCoverSide = turningCoverSide
        }

        private func coverSide(indices: [Int]) -> CoverTurnSide? {
            if indices.contains(where: { $0 == -1 || $0 == 0 }) { return .front }
            if indices.contains(where: { $0 >= desk.backCoverIndex }) { return .back }
            return nil
        }

        private func sheet(_ index: Int) -> ReaderLeaf? {
            let emptyRight = index == desk.book.pages.count && !desk.book.pageCount.isMultiple(of: 2)
            let back = desk.backCoverIndex
            guard desk.book.pages.indices.contains(index) || index == back ||
                    (!single && (index == -1 || emptyRight || index == back + 1)) else { return nil }
            return ReaderLeaf(index: index, book: desk.book)
        }

        func show(_ first: Int, in pager: UIPageViewController, animated: Bool) {
            guard !disposed else { return }
            if busy {
                if first != shown { pending = first }
                return
            }
            guard first != shown else { return }
            let left = (!single && first == 0) ? -1 : first
            var leaves = [UIViewController]()
            guard let front = sheet(left) else { return }
            leaves.append(front)
            if !single {
                guard let back = sheet(left + 1) else { return }
                leaves.append(back)
            }
            let direction: UIPageViewController.NavigationDirection = first < (shown ?? 0) ? .reverse : .forward
            if animated, let side = coverSide(indices: [shown ?? first, first]) {
                DispatchQueue.main.async { [weak self] in
                    guard let self, !self.disposed else { return }
                    self.turningCoverSide.wrappedValue = side
                }
            }
            shown = first
            busy = animated
            pager.setViewControllers(leaves, direction: direction, animated: animated) { [weak self, weak pager] _ in
                guard let self, let pager, !self.disposed else { return }
                self.busy = false
                self.turningCoverSide.wrappedValue = nil
                self.resume(in: pager)
            }
        }

        private func resume(in pager: UIPageViewController) {
            if let next = pending {
                pending = nil
                show(next, in: pager, animated: true)
            }
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                viewControllerBefore viewController: UIViewController) -> UIViewController? {
            guard let old = viewController as? ReaderLeaf else { return nil }
            let previous = single && old.index == desk.backCoverIndex ? desk.book.pageCount : old.index - 1
            return sheet(previous)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                viewControllerAfter viewController: UIViewController) -> UIViewController? {
            guard let old = viewController as? ReaderLeaf else { return nil }
            let next = single && old.index == desk.book.pageCount ? desk.backCoverIndex : old.index + 1
            return sheet(next)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                willTransitionTo pendingViewControllers: [UIViewController]) {
            busy = true
            let indices = ((pageViewController.viewControllers ?? []) + pendingViewControllers)
                .compactMap { ($0 as? ReaderLeaf)?.index }
            turningCoverSide.wrappedValue = coverSide(indices: indices)
            desk.turning = true
        }

        func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            guard !disposed else { return }
            busy = false
            if completed, let leaf = pageViewController.viewControllers?.first as? ReaderLeaf {
                let index = max(0, leaf.index)
                shown = index
                if pending == nil { desk.focus(index) }
            }
            desk.turning = false
            turningCoverSide.wrappedValue = nil
            resume(in: pageViewController)
        }
    }
}

private final class ReaderLeaf: UIViewController {
    let index: Int
    private let book: Journal

    init(index: Int, book: Journal) {
        self.index = index
        self.book = book
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func loadView() {
        let picture = UIImageView()
        picture.backgroundColor = .clear
        picture.isOpaque = false
        picture.contentMode = .scaleToFill
        if index == book.pageCount + (book.pageCount.isMultiple(of: 2) ? 1 : 2) {
            picture.backgroundColor = book.coverColor.ui
            picture.isAccessibilityElement = true
            picture.accessibilityLabel = "Back cover"
        } else if book.pages.indices.contains(index) {
            let page = book.pages[index]
            picture.image = book.readingImage(index)
            picture.isAccessibilityElement = true
            picture.accessibilityLabel = page.caption.isEmpty ? book.label(index) : page.caption
        }
        view = picture
    }
}

// Bind the edging to the moving leaf. The empty side of a closed book
// remains transparent, even halfway through an interactive page curl.
private extension Journal {
    func readingImage(_ index: Int) -> UIImage {
        let page = pages[index]
        let art = (try? Materials.pageImage(page, title: title, scale: 2))
            ?? Materials.background(page, title: title)
        if index == 0 { return art }
        return Materials.renderer(pageSize).image { output in
            let c = output.cgContext
            let left = !index.isMultiple(of: 2)
            let paper = CGRect(origin: .zero, size: pageSize)
            art.draw(in: paper)
            let colors = [UIColor.black.withAlphaComponent(0.28).cgColor,
                          UIColor.black.withAlphaComponent(0.07).cgColor, UIColor.clear.cgColor]
            if let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) {
                let edge = left ? paper.maxX : paper.minX
                c.clip(to: paper)
                c.drawLinearGradient(shade, start: CGPoint(x: edge, y: 0),
                                     end: CGPoint(x: edge + (left ? -38 : 38), y: 0), options: [])
            }
        }
    }
}
