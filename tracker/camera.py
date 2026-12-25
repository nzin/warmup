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


def _landmarker(model_path, players):
    options = vision.PoseLandmarkerOptions(
        base_options=BaseOptions(model_asset_path=str(model_path)),
        running_mode=vision.RunningMode.VIDEO,
        num_poses=players,
    )
    return vision.PoseLandmarker.create_from_options(options)


def frames(index, model_path, on_waiting, keep_running, players=lambda: 1):
    """Yield (people, aspect, captured_at) for each camera frame.

    `people` holds (points, world) for up to `players()` bodies, a number that may change
    from one frame to the next. `world` is in 3D.
    """
    if not model_path.is_file():
        raise CameraError("error", f"Pose model not found: {model_path}")
    landmarker, made_for = None, 0
    capture = None
    try:
        capture = _open_camera(index, on_waiting, keep_running)
        start = time.monotonic()
        last_ms = -1
        while keep_running():
            if players() != made_for:
                if landmarker:
                    landmarker.close()
                made_for = players()
                landmarker = _landmarker(model_path, made_for)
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
            people = [
                (
                    [(p.x, p.y, p.visibility) for p in pose],
                    [(p.x, p.y, p.z) for p in world],
                )
                for pose, world in zip(result.pose_landmarks, result.pose_world_landmarks)
            ]
            height, width = frame.shape[:2]
            yield people, width / height, captured_at
    finally:
        if capture:
            capture.release()
        if landmarker:
            landmarker.close()
