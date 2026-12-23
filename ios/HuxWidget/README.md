# HUX widget — one-time Xcode setup

Xcode can't be scripted safely from here, so add the widget target once by
hand. The Swift code is ready in `HuxWidget.swift`.

1. Open `ios/Runner.xcworkspace` in Xcode.
2. **File → New → Target… → Widget Extension** → Next.
   - Product Name: `HuxWidget`
   - Untick **Include Live Activity**, **Include Control** and
     **Include Configuration App Intent**.
   - Finish. If asked "Activate HuxWidget scheme?", choose **Cancel**
     (keep running the Runner scheme).
3. Xcode creates a `HuxWidget` folder with its own `HuxWidget.swift` and a
   `HuxWidgetBundle.swift`. **Delete the generated Swift files** (Move to
   Trash) and add ours: right-click the HuxWidget group → **Add Files to
   "Runner"…** → pick `ios/HuxWidget/HuxWidget.swift`, target membership
   **HuxWidget** only.
   - Keep the generated `Assets.xcassets` and `Info.plist`.
4. **Signing & Capabilities** → select the **Runner** target → **+ Capability**
   → **App Groups** → tick / add `group.in.co.hux.huxApp`
   (`Runner.entitlements` already lists it).
5. Same for the **HuxWidget** target: + Capability → App Groups →
   `group.in.co.hux.huxApp`. Same Team as Runner.
6. HuxWidget target → **General → Minimum Deployments**: iOS 15.5 (same as
   the app). Bundle identifier should be `in.co.hux.huxApp.HuxWidget`.
7. Run the app once (Runner scheme), go to the home screen, long-press →
   **+** → search **HUX** → add **HUX Today** (small or medium).

What it shows: Charge, today's headline and session. Never health records,
medicines, sleep stages or other readings — anyone near the phone can see a
home-screen widget.

## If the build fails with "Cycle inside Runner"

Runner target → **Build Phases** → drag **Embed Foundation Extensions** above
**Thin Binary** (and above any "Run Script"). This is a known Xcode ordering
issue with Flutter apps that have an extension.
