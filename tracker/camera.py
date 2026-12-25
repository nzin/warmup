"""Webcam capture and MediaPipe pose detection. Frames are never saved or sent."""

import time

import cv2
import mediapipe as mp
from mediapipe.tasks.python import BaseOptions, vision

PERMISSION_TIMEOUT_S = 90


class CameraError(Exception):
    def __init__(self, state, detail):
        super().__init__(detail)
        self.state = state


def _open_camera(index, on_waiting, keep_running):
    """Wait for the camera, which includes the time macOS takes to ask for permission."""
    deadline = time.monotonic() + PERMISSION_TIMEOUT_S
    while time.monotonic() < deadline and keep_running():
        capture = cv2.VideoCapture(index, cv2.CAP_AVFOUNDATION)
        capture.set(cv2.CAP_PROP_FRAME_WIDTH, 1280)
        capture.set(cv2.CAP_PROP_FRAME_HEIGHT, 720)
        if capture.isOpened() and capture.read()[0]:
            return capture
        capture.release()
        on_waiting()
        time.sleep(1.0)
    raise CameraError(
        "camera_unavailable",
        "No camera image. Check System Settings > Privacy & Security > Camera.",
    )


def frames(index, model_path, on_waiting, keep_running):
    """Yield (points, aspect, captured_at, world) for each camera frame. `world` is in 3D."""
    if not model_path.is_file():
        raise CameraError("error", f"Pose model not found: {model_path}")
    options = vision.PoseLandmarkerOptions(
        base_options=BaseOptions(model_asset_path=str(model_path)),
        running_mode=vision.RunningMode.VIDEO,
        num_poses=1,
    )
    with vision.PoseLandmarker.create_from_options(options) as landmarker:
        capture = _open_camera(index, on_waiting, keep_running)
        try:
            start = time.monotonic()
            last_ms = -1
            while keep_running():
                ok, frame = capture.read()
                captured_at = time.monotonic()
                if not ok:
                    raise CameraError("error", "The camera stopped sending images.")
                image = mp.Image(
                    image_format=mp.ImageFormat.SRGB,
                    data=cv2.cvtColor(frame, cv2.COLOR_BGR2RGB),
                )
                last_ms = max(last_ms + 1, int((captured_at - start) * 1000))
                result = landmarker.detect_for_video(image, last_ms)
                poses = result.pose_landmarks
                points = [(p.x, p.y, p.visibility) for p in poses[0]] if poses else []
                worlds = result.pose_world_landmarks
                world = [(p.x, p.y, p.z) for p in worlds[0]] if worlds else []
                height, width = frame.shape[:2]
                yield points, width / height, captured_at, world
        finally:
            capture.release()
