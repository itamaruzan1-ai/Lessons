#!/bin/bash
# All the rules, and then a file that version 1.42 itself wrote. Runs on a Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
export TZ=Asia/Jerusalem
B=build/check; mkdir -p $B/was
xcrun swiftc -swift-version 5 Shared/Model.swift Shared/Day.swift Tests/main.swift -o $B/tests
$B/tests
WAS=71ca5208454c67265d63b569ae86b4be33c5cd72
git cat-file -e $WAS 2>/dev/null || git fetch -q --depth 1 origin $WAS
for f in Model Day; do git show $WAS:Shared/$f.swift > $B/was/$f.swift; done
xcrun swiftc -swift-version 5 $B/was/Model.swift $B/was/Day.swift Tests/Facts/main.swift -o $B/old
xcrun swiftc -swift-version 5 -D NOW Shared/Model.swift Shared/Day.swift Tests/Facts/main.swift -o $B/new
# 1.42 writes its file, both versions say what is in it, and they have to agree on every line
$B/old copy Tests/Facts/data.json $B/1.42.json
$B/old facts $B/1.42.json > $B/old.txt
$B/new facts $B/1.42.json > $B/new.txt
diff $B/old.txt $B/new.txt && echo "ok   $(wc -l < $B/new.txt | tr -d ' ') facts of version 1.42 are the same"
$B/new stamped $B/1.42.json > $B/stamped.txt
diff $B/old.txt $B/stamped.txt && echo "ok   keeping the prices inside the lessons changes none of them"
# One device is new and the other still old: what the old one does not know comes back unharmed
$B/new fresh $B/1.42.json $B/fresh.json
$B/old copy $B/fresh.json $B/through.json
$B/new merged $B/fresh.json $B/through.json
