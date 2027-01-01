#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.." 2>/dev/null || exit 1
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
python3 - "$scratch" <<'PY'
import pathlib, re, sys
root=pathlib.Path.cwd()
scratch=pathlib.Path(sys.argv[1])
source=(root/'Sidey/ContextAIApp.swift').read_text()
enum_and_sink=source[source.index('enum AnalyticsEvent:'):source.index('@main')]
pairs=re.findall(r'case (\w+) = "([a-z][a-z0-9_]+)"',enum_and_sink)
assert len(pairs)==len(set(pairs))==len({x[1] for x in pairs}), "duplicate event wire names"
assert all(len(x[1])<64 for x in pairs), "unexpected event length"
used=set()
for path in (root/'Sidey').rglob('*.swift'):
    txt=path.read_text()
    for line in txt.splitlines():
        if 'AppAnalytics.trackEvent(' not in line: continue
        # Every emitted event is a typed literal or finite ternary branch.
        expr=line.partition('AppAnalytics.trackEvent(')[2]
        found=re.findall(r'\.(\w+)',expr)
        used.update(name for name in found if name in dict(pairs))
        assert any(name in dict(pairs) for name in found), f'non-enum event call: {path.name}'
        assert not re.search(r'["\[]',expr.split(')')[0]), f'dynamic/raw event: {path.name}'
assert used==set(dict(pairs)), f'unused cases: {set(dict(pairs)) - used}'
assert 'Aptabase.shared.trackEvent(event.rawValue)' in enum_and_sink
assert 'Aptabase.shared.trackEvent("daily_heartbeat")' in enum_and_sink
assert len(re.findall(r'Aptabase\.shared\.trackEvent\(', '\n'.join(p.read_text() for p in (root/'Sidey').rglob('*.swift')))) == 2
old_names={"show_assistant","show_settings","send_request","add_assistant","add_assistant_bulk","daily_heartbeat"}
print(f'Event catalog: {len(pairs)+1} total; all six legacy wire names retained.')
assert old_names<=set(x[1] for x in pairs)|{"daily_heartbeat"}
(scratch/'main.swift').write_text('''
import Foundation
// An in-memory SDK and preferences double; no real application preferences or network.
final class UserDefaults {
    static let standard = UserDefaults()
    var enabled = false
    func bool(forKey key: String) -> Bool {
        precondition(key == "allowAnalytics")
        return enabled
    }
}
struct InitOptions { var host: String }
final class Aptabase {
    static let shared = Aptabase()
    var sent = [String]()
    var flushCount = 0
    var initializeCount = 0
    func initialize(appKey: String, with options: InitOptions) {
        initializeCount += 1
        precondition(options.host == "https://appstats.ct106.cc")
    }
    func trackEvent(_ name: String) {
        precondition(Thread.isMainThread)
        sent.append(name)
    }
    func flush() { flushCount += 1 }
}
'''+enum_and_sink+'''
let analytics = Aptabase.shared
let prefs = UserDefaults.standard
AppAnalytics.initialize()
AppAnalytics.initialize()
precondition(analytics.initializeCount == 1)
for event in AnalyticsEvent.allCases { AppAnalytics.trackEvent(event) }
precondition(analytics.sent.isEmpty)
AppAnalytics.trackDailyHeartbeat()
AppAnalytics.trackDailyHeartbeat()
precondition(analytics.sent == ["daily_heartbeat"])
prefs.enabled = true
for event in AnalyticsEvent.allCases { AppAnalytics.trackEvent(event) }
precondition(analytics.sent.dropFirst() == AnalyticsEvent.allCases.map(\\.rawValue)[...])
let count = analytics.sent.count
let signal = DispatchSemaphore(value: 0)
DispatchQueue.global().async {
    AppAnalytics.trackEvent(.sendRequest)
    signal.signal()
}
signal.wait()
prefs.enabled = false
RunLoop.main.run(until: Date().addingTimeInterval(0.1))
precondition(analytics.sent.count == count, "consent revoked before background delivery")
let beforeFlush = analytics.flushCount
RunLoop.main.run(until: Date().addingTimeInterval(2.1))
precondition(analytics.flushCount == beforeFlush + 1, "feature events should use one coalesced flush")
prefs.enabled = true
DispatchQueue.global().async {
    AppAnalytics.trackEvent(.sendRequest)
    signal.signal()
}
signal.wait()
RunLoop.main.run(until: Date().addingTimeInterval(0.1))
precondition(analytics.sent.last == "send_request")
print("PASS: all fixed wire names, opt-in, main-queue delivery, revoked consent, documented heartbeat, batch flush, idempotent initialization")
''')
PY
xcrun swiftc -module-cache-path "$scratch/cache" "$scratch/main.swift" -o "$scratch/analytics-tests"
"$scratch/analytics-tests"
