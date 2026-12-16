# Person segmentation, for the camera's background

MediaPipe's Selfie Segmentation models (Google), as ONNX, from
onnx-community on Hugging Face, unchanged:

- `selfie_segmentation_landscape.onnx`: 256×144, for a webcam's 16:9
  (onnx-community/mediapipe_selfie_segmentation_landscape, `onnx/model.onnx`)
- `selfie_segmentation.onnx`: 256×256, for a phone held upright
  (onnx-community/mediapipe_selfie_segmentation, `onnx/model.onnx`)

Licensed under the Apache License, Version 2.0:
https://www.apache.org/licenses/LICENSE-2.0

Each takes RGB from 0 to 1, channels first (1×3×H×W), and gives how
likely each pixel is a person (1×1×H×W). Run in `src/camera_backdrop.rs`.
