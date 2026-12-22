#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/cache
swiftc -module-cache-path .build/cache Sources/{TimerModel,TimerLayout}.swift Tests/TimerTests.swift -o .build/TimerTests
.build/TimerTests
swiftc -module-cache-path .build/cache Sources/{TimerModel,Appearance,Focus,Updates,Store}.swift Tests/StoreTests.swift -o .build/StoreTests
.build/StoreTests
swiftc -module-cache-path .build/cache Sources/{TimerModel,Appearance,Focus,Updates,Store}.swift Tests/ReminderTests.swift -o .build/ReminderTests
.build/ReminderTests
swiftc -module-cache-path .build/cache Sources/{TimerModel,Appearance,Focus,Updates,Store}.swift Tests/FocusTests.swift -o .build/FocusTests
.build/FocusTests
swiftc -module-cache-path .build/cache Sources/Updates.swift Tests/UpdateTests.swift -o .build/UpdateTests
.build/UpdateTests
