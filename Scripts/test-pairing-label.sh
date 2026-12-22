#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
let suite = "SkyPhone.LabelTest." + UUID().uuidString
let defaults = UserDefaults(suiteName:suite)!
defer { defaults.removePersistentDomain(forName:suite) }
for invalid in ["", "ABCDEF", "123", "XYZ!", "a b", "aab", "A😀B", "I0O", "John’s iPhone"] {
    defaults.set(invalid,forKey:"skyphone.pairingLabel")
    let label = PairingHostLabel.load(from:defaults)
    precondition(label.wholeMatch(of:/SkyPhone [A-HJ-NP-Z]{3}/) != nil)
    precondition(label == PairingHostLabel.load(from:defaults))
}
print("Local label validation and stability passed")
SWIFT
swiftc -swift-version 6 Examples/CellUseDemo/PairingHostLabel.swift "$tmp/main.swift" -o "$tmp/check"
"$tmp/check"
