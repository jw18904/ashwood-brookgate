import SwiftUI

/// The muscles an exercise works, shown on Milo (front) and Flipped Milo (back): the main muscle
/// in deep red, the muscles that help in a lighter red. The figures' shapes don't change; each
/// muscle is a region laid over them, and only the parts of Milo inside it are coloured.
struct MiloMuscleMap: View {
    let highlight: (Muscle) -> MuscleHighlight
    /// Makes the muscles tappable (used to choose what to train).
    var onTap: ((Muscle) -> Void)? = nil

    static let primaryColor = Color(red: 0.84, green: 0.15, blue: 0.24)
    static let secondaryColor = Color(red: 0.96, green: 0.52, blue: 0.55)

    static func color(_ level: MuscleHighlight) -> Color {
        level == .primary ? primaryColor : secondaryColor
    }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            figure(.front, title: "Front")
            figure(.back, title: "Back")
        }
    }

    private func figure(_ side: MiloFigure.Side, title: String) -> some View {
        VStack(spacing: 8) {
            MiloFigure(side: side, highlight: highlight, onTap: onTap)
            Text(title)
                .appFont(.caption)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Regions

    /// Where a muscle sits on one side of Milo, in the logo's front-facing coordinates (they're
    /// mirrored with the figure for the back). Only the parts of Milo's shapes inside count, so
    /// the regions' outer edges don't matter. Chest and abs share his torso, split across the
    /// bottom of the ribcage.
    static func regions(for muscle: Muscle, side: MiloFigure.Side) -> [[(Double, Double)]] {
        switch (muscle, side) {
        case (.chest, .front): return chest
        case (.core, .front): return abs
        case (.shoulders, _): return delts
        case (.biceps, .front), (.triceps, .back): return upperArms
        case (.forearms, _): return forearms
        case (.quads, .front): return quads
        case (.adductors, .front): return adductors
        case (.traps, .back): return traps
        case (.back, .back): return upperBack
        case (.lowerBack, .back): return lowerBack
        case (.glutes, .back), (.abductors, .back): return glutes
        case (.hamstrings, .back): return hamstrings
        case (.calves, .back): return calves
        case (.calves, .front): return shins
        default: return []
        }
    }

    private static func p(_ points: [(Double, Double)]) -> [(Double, Double)] { points }

    // Arms: his left arm's shoulder is near (330, 474), elbow (228, 414), hand (270, 305); his right
    // upper arm runs out to the elbow near (619, 443), and the forearm rises from there.
    private static let forearms = [p([(225, 290), (285, 290), (290, 392), (225, 418)]),
                                   p([(575, 300), (660, 300), (660, 440), (585, 420)])]
    private static let upperArms = [p([(225, 418), (290, 392), (312, 392), (306, 478), (225, 478)]),
                                    p([(560, 395), (660, 395), (660, 495), (560, 495)])]
    private static let delts = [p([(312, 392), (332, 390), (372, 470), (330, 478), (306, 478)]),
                                p([(515, 400), (560, 400), (560, 495), (515, 495)])]
    // Torso.
    private static let chest = [p([(345, 398), (380, 398), (452, 452), (522, 412), (526, 430), (506, 520),
                                   (505, 545), (400, 545)])]
    private static let abs = [p([(330, 545), (515, 545), (486, 615), (449, 642), (365, 592), (355, 560)])]
    private static let traps = [p([(355, 398), (380, 398), (452, 452), (440, 470), (372, 470)]),
                                p([(462, 456), (497, 424), (535, 415), (535, 470), (470, 470)])]
    private static let upperBack = [p([(372, 470), (515, 470), (515, 578), (340, 578), (340, 480)])]
    private static let lowerBack = [p([(340, 578), (515, 578), (515, 620), (340, 620)])]
    // Legs.
    private static let glutes = [p([(280, 624), (560, 624), (600, 706), (280, 706)])]
    private static let quads = [p([(285, 620), (356, 600), (446, 656), (430, 760), (200, 760), (200, 690)]),
                                p([(482, 618), (560, 640), (630, 775), (520, 790), (470, 745)])]
    private static let hamstrings = [p([(240, 706), (640, 706), (640, 800), (240, 800)])]
    private static let adductors = [p([(400, 652), (446, 654), (482, 620), (500, 650), (496, 720), (472, 748),
                                       (396, 742)])]
    // The whole lower leg, feet included: from behind below the hamstrings, and from the front
    // below the knee, so choosing Legs colours Milo's legs from hip to toe.
    private static let calves = [p([(80, 800), (760, 800), (760, 1000), (80, 1000)])]
    private static let shins = [p([(80, 760), (760, 760), (760, 1000), (80, 1000)])]
}

#Preview {
    MiloMuscleMap { muscle in
        switch muscle {
        case .chest: return .primary
        case .triceps, .shoulders: return .secondary
        default: return .none
        }
    }
    .padding()
    .background(Theme.background)
}
