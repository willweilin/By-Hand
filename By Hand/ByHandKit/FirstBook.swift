import Foundation

extension Journal {
    static func firstBook() -> Journal {
        var front = Leaf.cover(Pigment(0x223650))
        front.jacket?.finish = .framed
        front.jacket?.subtitle = "A small atlas of the night"
        front.jacket?.titleStyle = .editorial
        front.jacket?.titleSize = 60

        var left = Leaf()
        left.paper = Pigment(0xF7F1E5)
        left.caption = "A photograph of a rocket launch, with a small paper label."
        left.items = [
            Piece("BHprintLaunch", "Photo", 300, 356, 454, 330, -3),
            Piece("BHredTape", "Tape", 300, 192, 132, 32, -4),
            Piece("BHlaunchLabel", "Note", 295, 605, 270, 54, 0)
        ]

        var right = Leaf()
        right.paper = Pigment(0xF7F1E5)
        right.caption = "A photograph of the Hubble eXtreme Deep Field."
        var spaceLabel = Piece("BHspaceLabel", "Note", 302, 624, 250, 49, 0)
        spaceLabel.wash = .ocean
        right.items = [
            Piece("BHprintDeep", "Photo", 300, 352, 430, 383, 3),
            Piece("BHdotTape", "Tape", 300, 160, 132, 32, 5),
            spaceLabel
        ]
        return Journal(title: "Looking Up", pages: [front, left, right, Leaf(), Leaf()], current: 1)
    }
}
