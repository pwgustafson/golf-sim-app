# Phase 2: accuracy and replay

## Features
1. **Calibration stick:** Settings > Calibrate. User lays a 48 in alignment stick on the target line through the ball and taps both ends on the preview. Store pixels-per-meter; prefer it over ball size when set. Show which scale is in use.
2. **Ball-size averaging:** during settling, re-measure the ball every 10 frames and use the median radius.
3. **Correction factor:** Settings slider (0.90 to 1.10) multiplying ball speed, for matching a launch monitor.
4. **Debug overlay:** toggle that draws every candidate cluster and the predicted point each frame; show brightDelta and gain live.
5. **Swing replay:** ring buffer of the last 1.5 s of frames (downscaled luma or the full pixel buffers via `AVAssetWriter` started on impact); save a slow-motion clip with each shot; play it from the session detail.
6. **Unit tests:** add an XCTest target. Tests: `SyntheticShot.runSelfTest()` at 40/58/75 m/s within 2%; `BallFlight` checks matching `tools/flight_model_check.py`; `TrackFitter` on hand-made points.
7. **Vision comparison:** run `VNDetectTrajectoriesRequest` on the same frames in a debug mode and log its speed/angle next to ours.

## Done when
10 swings in a row read within 3% of a launch monitor, or within 3 mph of each other on repeated good swings.
