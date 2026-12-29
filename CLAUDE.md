# GolfSim: iPhone camera golf simulator

Personal SwiftUI app (iOS 17+, iPhone only) that films swings into a garage net at
240 fps, tracks the ball for the first few feet, measures ball speed and vertical
launch angle, and estimates carry with a physics flight model. Owner is a
left-handed golfer who mostly practices driver (~200 yd carry, 7 iron ~150 yd).

Read `docs/SPEC.md` for the full spec, and the `docs/phase-N.md` file for the
phase you're working on. `docs/BUILD.md` is the human build/run/test guide.

## Layout
- `GolfSim.xcodeproj`: Xcode 16 project using file-system synchronized folders
  (objectVersion 77). Any file added under `GolfSim/` joins the app target
  automatically; don't hand-edit the pbxproj to add files. `project.yml` is an
  XcodeGen backup of the same settings.
- `GolfSim/App`: app entry (SwiftData container) and tab view.
- `GolfSim/Capture`: `CameraManager` (AVFoundation, 240 fps format, custom
  exposure, focus) and `CameraPreview` (preview layer + overlay + tap).
- `GolfSim/Detection`: `ShotDetector` (state machine + classic CV tracker on
  the luma plane), `TrackFitter` (line fit, pixel to m/s via 42.67 mm ball),
  `LumaFrame`/`IRect` helpers. Pure Swift, no AVFoundation: testable.
- `GolfSim/Physics/BallFlight.swift`: drag + Magnus point-mass model.
  `tools/flight_model_check.py` is its Python mirror; keep them in sync.
- `GolfSim/Models`: SwiftData `PracticeSession` and `Shot`, `Club`, `ClubStats`.
- `GolfSim/Views`: Range (camera + metrics), Sessions, Settings, shot trace.
- `GolfSim/Debug/SyntheticShot.swift`: renders fake frames and runs the real
  pipeline. Exposed as Settings > Run tracking self-test.
- `tools/tracker_prototype.py` + `tools/tracker_sim.py`: the Python prototype
  the Swift tracker was ported from, with a synthetic-shot simulator.

## Conventions and gotchas
- Coordinates: camera buffers stay in the sensor's native landscape orientation
  (`videoRotationAngle = 0`); the UI is locked to landscape-right so preview and
  buffer match. Image y grows downward. `targetDirection` is -1 when the ball
  flies toward the left of the screen (lefty, face-on), +1 for right.
- The detector runs only on `CameraManager.videoQueue`. Change its config or
  call it only via that queue. Events hop to main in `RangeViewModel`.
- Storage is SI (meters, m/s); convert with `Units` only in the UI.
- Swift language mode 5. Debug builds use `-O` for the app target because the
  tracker must keep up with 240 fps; switch to `-Onone` only for debugging.
- This code was written without a compiler. If the first build fails, fix the
  errors with minimal changes and keep behavior the same.
- Spin is never measured; carry/curve are estimates. Say so in any UI text.

## Checking your work
- Compile: `xcodebuild -project GolfSim.xcodeproj -scheme GolfSim -destination 'generic/platform=iOS Simulator' build`
- Logic: run the self-test in the Simulator, or add an XCTest target (phase 2)
  that calls `SyntheticShot.runSelfTest()` and asserts speed within 2%.
- Real camera behavior can only be checked on the iPhone.
