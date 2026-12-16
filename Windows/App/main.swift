import Foundation
import TrillCore
import TrillHost

let game = Game()
let smoke = CommandLine.arguments.contains("--smoke")
var frames = 0
game.testing = smoke
let code = hostRun(
    { now in
        if smoke {
            frames += 1
            switch frames {
            case 1: game.opts = Options()
            case 2: game.page = .settings
            case 3: game.begin()
            case 4:
                for i in 0..<32 {
                    let t = game.zero + Double(i) * game.round.interval
                    let key = game.opts.keys[i % 2]
                    game.input(1, key, 0, t)
                    game.input(2, key, 0, t + 0.01)
                }
                game.tick(game.zero + 4)
                precondition(game.page == .results && game.reports.first?.score == 100)
            case 5: game.home()
            default: break
            }
        }
        game.draw(now)
    }, { kind, x, y, time in game.input(Int(kind), Int(x), Int(y), time) }, smoke ? 1 : 0)
if smoke { precondition(frames >= 5) }
precondition(code == 0)
