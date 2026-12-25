import SwiftUI

/// The maths of the thread, ported from components/Thread.tsx.
enum ThreadShape {
  struct Knot { var centre: Double; var k: Double; var tug: Double; var flip: Double }

  static func points(width w: Double, height h: Double, knots: [Knot], size: Double, voice: Double, time: Double) -> [CGPoint] {
    guard w > 0 else { return [] }
    let reach = 150 * size, wide = max(size, 0.3)
    let wind = size < 0.5 ? 11.5 : 18.2 // Fewer loops when there is little room.
    return stride(from: 0.0, through: w, by: 1.2).map { s in
      var x = s, y = h / 2
      for n in knots {
        let u = ((s - n.centre) / reach) * n.flip
        if abs(u) > 1.6 { continue }
        let near = exp(-pow(abs(u), 2.6) * 2.2) * n.k, a = u * wind + n.tug
        x += n.flip * near * wide * (74 * sin(a) + 36 * sin(a * 0.42 + 1))
        y += near * h * (0.3 * cos(a + 0.3) + 0.17 * sin(a * 0.42))
      }
      y += voice * h * 0.3 * sin(s / 17 - time * 13) * pow(sin(.pi * s / w), 2)
      return CGPoint(x: x, y: y)
    }
  }
}

struct Loop: Equatable { let id: Int; var done: Bool }

/// One knot per unfinished step; finishing a step pulls its knot straight. It moves with the voice.
struct ThreadView: View {
  var loops: [Loop]
  var busy: Bool
  var level: Double
  var paused: Bool
  @Environment(\.accessibilityReduceMotion) private var still
  @State private var motion = Motion()

  /// Eases between frames.
  private final class Motion { var tight: [Int: Double] = [:]; var voice = 0.0 }

  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 60, paused: paused || still)) { context in
      Canvas { canvas, size in
        let time = still ? 0 : context.date.timeIntervalSinceReferenceDate
        motion.voice += ((still ? 0 : level) - motion.voice) * 0.25
        let count = Double(max(loops.count, 1)), slot = size.width / count
        let scale = min(size.height / 170, 1.35, slot / 330)
        let active = loops.firstIndex { !$0.done }
        let knots = loops.enumerated().map { i, loop in
          let goal = loop.done ? 0.0 : 1.0, was = motion.tight[loop.id] ?? 0
          let k = still ? goal : was + (goal - was) * 0.055
          motion.tight[loop.id] = k
          // The knot being worked on tugs back and forth.
          return ThreadShape.Knot(centre: slot * (Double(i) + 0.5), k: k,
                                  tug: busy && i == active ? 0.5 * sin(time * 2.4) : 0, flip: i % 2 == 0 ? 1 : -1)
        }
        var path = Path()
        path.addLines(ThreadShape.points(width: size.width, height: size.height, knots: knots,
                                         size: scale, voice: motion.voice, time: time))
        canvas.stroke(path, with: .color(Theme.indigo), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
      }
    }
    .accessibilityHidden(true)
  }
}
