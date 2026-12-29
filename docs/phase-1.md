# Phase 1: measure the basics (in the starter project)

Status: code written, not yet compiled or tested on a device.

## Scope
- 240 fps capture, 1/2000 s shutter, tap-to-focus, stabilization off.
- Tap the ball to lock it; detector state machine (settle, armed, tracking, cooldown, wait).
- Ball speed and vertical launch from a straight-line fit; scale from ball size.
- Flight model carry/apex with per-club assumed spin; side-view trace.
- SwiftData sessions and shots; per-club averages.
- Settings: target side, shutter, self-test.

## Finish phase 1
1. Build in Xcode and fix any compile errors (code was written without a compiler).
2. Run the self-test in the Simulator: expect about 130 mph, 13 degrees, about 200 yd.
3. On the iPhone, confirm the fps readout shows about 240 and the overlay lines up with the ball.
4. Garage test: 5 x 7 iron, 10 x driver. Note misses and low-confidence reads.
5. Tune `ShotDetector.Config` (brightDelta, impactThreshold, search box size) only if real shots need it, and write down why.

## Done when
A good driver reads about 130 mph and roughly 200 yd carry on most swings, and missed shots are rare.
