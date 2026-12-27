// Decoration views a flow layout subclass adds (Containers/UICollectionView.swift): views of
// the kinds the layout registers, placed at the attributes it returns, behind the cells at a
// zIndex of 0 or less and above them for a higher one, going when they leave the elements.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private final class Plank: UICollectionReusableView {}
@MainActor private final class Badge: UICollectionReusableView {}

/// A shelf: a plank under each section's row, and a badge over the first item.
@MainActor private final class Shelf: UICollectionViewFlowLayout {
    var showsBadge = true
    var badgeZIndex = 1
    override init() {
        super.init()
        register(Plank.self, forDecorationViewOfKind: "plank")
        register(Badge.self, forDecorationViewOfKind: "badge")
    }
    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        var attributes = super.layoutAttributesForElements(in: rect) ?? []
        for section in 0..<(collectionView?.numberOfSections ?? 0) {
            guard let first = layoutAttributesForItem(at: IndexPath(item: 0, section: section)) else { continue }
            let plank = UICollectionViewLayoutAttributes(forDecorationViewOfKind: "plank", with: IndexPath(item: 0, section: section))
            plank.frame = CGRect(x: 0, y: first.frame.maxY - 10, width: 320, height: 20)
            plank.zIndex = -1
            if plank.frame.intersects(rect) { attributes.append(plank) }
        }
        if showsBadge, let first = layoutAttributesForItem(at: IndexPath(item: 0, section: 0)) {
            let badge = UICollectionViewLayoutAttributes(forDecorationViewOfKind: "badge", with: IndexPath(item: 0, section: 0))
            badge.frame = CGRect(x: first.frame.maxX - 10, y: first.frame.minY - 10, width: 20, height: 20)
            badge.zIndex = badgeZIndex
            attributes.append(badge)
        }
        return attributes
    }
}

/// Two decorations at the same place behind the cells, the lower one returned first.
@MainActor private final class Overlap: UICollectionViewFlowLayout {
    var lowZIndex = -2, highZIndex = -1
    override init() {
        super.init()
        register(Plank.self, forDecorationViewOfKind: "low")
        register(Badge.self, forDecorationViewOfKind: "high")
    }
    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        var attributes = super.layoutAttributesForElements(in: rect) ?? []
        for (kind, z) in [("low", lowZIndex), ("high", highZIndex)] {
            let decoration = UICollectionViewLayoutAttributes(forDecorationViewOfKind: kind, with: IndexPath(item: 0, section: 0))
            decoration.frame = CGRect(x: 0, y: 300, width: 100, height: 50)
            decoration.zIndex = z
            attributes.append(decoration)
        }
        return attributes
    }
}

@MainActor private final class Books: NSObject, UICollectionViewDataSource {
    func numberOfSections(in collectionView: UICollectionView) -> Int { 2 }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 3 }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
    }
}

@Suite @MainActor struct FlowDecorationTests {
    @Test func aFlowLayoutSubclassesDecorationsSitBehindOrAboveTheCells() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let layout = Shelf()
        layout.itemSize = CGSize(width: 60, height: 60)
        let collection = UICollectionView(frame: CGRect(x: 0, y: 0, width: 320, height: 400), collectionViewLayout: layout)
        collection.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        let books = Books()
        collection.dataSource = books
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.addSubview(collection)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))

        let planks = collection.subviews.compactMap { $0 as? Plank }
        let badges = collection.subviews.compactMap { $0 as? Badge }
        #expect(planks.count == 2 && badges.count == 1)
        // Each plank lies across its section's row at the frame the layout gave it.
        let first = try! #require(collection.cellForItem(at: IndexPath(item: 0, section: 0)))
        let second = try! #require(collection.cellForItem(at: IndexPath(item: 0, section: 1)))
        #expect(planks.map(\.frame).sorted { $0.minY < $1.minY } == [
            CGRect(x: 0, y: first.frame.maxY - 10, width: 320, height: 20),
            CGRect(x: 0, y: second.frame.maxY - 10, width: 320, height: 20),
        ])
        // The planks are behind every cell, the badge in front of them all.
        func index(_ view: UIView) -> Int { collection.subviews.firstIndex { $0 === view } ?? -1 }
        let cells = collection.subviews.compactMap { $0 as? UICollectionViewCell }
        #expect(cells.count == 6)
        let lowestCell = cells.map(index).min() ?? 0
        #expect(planks.allSatisfy { index($0) < lowestCell })
        #expect(index(badges[0]) == collection.subviews.count - 1)
        #expect(badges[0].frame == CGRect(x: first.frame.maxX - 10, y: first.frame.minY - 10, width: 20, height: 20))
        // A tap on the badge's corner over the cell reaches the badge, the top view there.
        #expect(collection.hitTest(CGPoint(x: first.frame.maxX - 5, y: first.frame.minY + 5), with: nil) === badges[0])

        // When the layout stops returning a decoration, its view goes.
        layout.showsBadge = false
        layout.invalidateLayout()
        collection.setNeedsLayout()
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(collection.subviews.compactMap { $0 as? Badge }.isEmpty)
        #expect(collection.subviews.compactMap { $0 as? Plank }.count == 2)

        // A decoration that comes down from above the cells to below the planks moves under them.
        layout.showsBadge = true
        layout.invalidateLayout()
        collection.setNeedsLayout()
        scene.layout(in: CGSize(width: 320, height: 400))
        layout.badgeZIndex = -2
        layout.invalidateLayout()
        collection.setNeedsLayout()
        scene.layout(in: CGSize(width: 320, height: 400))
        let badge = try! #require(collection.subviews.compactMap { $0 as? Badge }.first)
        #expect(index(badge) == 0)
        let lowest = collection.subviews.compactMap { $0 as? UICollectionViewCell }.map(index).min() ?? 0
        #expect(collection.subviews.compactMap { $0 as? Plank }.allSatisfy { index($0) < lowest })
    }

    @Test func decorationsBehindTheCellsStackByZIndex() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let layout = Overlap()
        layout.itemSize = CGSize(width: 60, height: 60)
        let collection = UICollectionView(frame: CGRect(x: 0, y: 0, width: 320, height: 400), collectionViewLayout: layout)
        collection.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        let books = Books()
        collection.dataSource = books
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.addSubview(collection)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))
        func index(_ view: UIView?) -> Int { view.flatMap { v in collection.subviews.firstIndex { $0 === v } } ?? -1 }
        // The higher zIndex is in front though the layout returned it second.
        var low = collection.subviews.first { $0 is Plank }, high = collection.subviews.first { $0 is Badge }
        #expect(index(low) == 0 && index(high) == 1)
        #expect(collection.hitTest(CGPoint(x: 50, y: 325), with: nil) === high)
        // Swapped, they swap places.
        layout.lowZIndex = 0
        layout.highZIndex = -3
        layout.invalidateLayout()
        collection.setNeedsLayout()
        scene.layout(in: CGSize(width: 320, height: 400))
        low = collection.subviews.first { $0 is Plank }
        high = collection.subviews.first { $0 is Badge }
        #expect(index(high) == 0 && index(low) == 1)
    }
}
