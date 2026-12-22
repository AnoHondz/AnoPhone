import Foundation

@main struct AnoRoutineTests {
    static func main() {
        assert(AnoFocusClock.remaining(deadline: 100, now: 101) == 0)
        assert(AnoFocusClock.remaining(deadline: 100.4, now: 100) == 1)
        assert(AnoFocusClock.remaining(deadline: .infinity, now: 0) == 0)
        assert(AnoFocusClock.remaining(deadline: 1000000, now: 0) == 86400)
        assert(AnoFocusClock.label(seconds: 1500) == "25:00")
        assert(AnoFocusClock.label(seconds: -1) == "00:00")
        assert(AnoLocalCommand.parse("Start 25 minute timer") == .startFocus(25))
        assert(AnoLocalCommand.parse("  OPEN   AWS ") == .openLink("aws"))
        assert(AnoLocalCommand.parse("cancel timer") == .stopFocus)
        assert(AnoLocalCommand.parse("start 999 minute timer") == nil)
        assert(AnoLocalCommand.parse("send money") == nil)
        assert(AnoLocalCommand.parse("open github and delete projects") == nil)
        assert(Set(AnoRoutine.links.map(\.id)).count == AnoRoutine.links.count)
        assert(AnoRoutine.links.allSatisfy { URL(string: $0.value)?.scheme == "https" })
        print("AnoRoutine tests passed.")
    }
}
