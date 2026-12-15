import unittest
from pathlib import Path

import cv2
import numpy as np

from src.vision import server


class VisionTests(unittest.TestCase):
    def test_config_and_models_resolve_from_service_directory(self):
        directory = Path(server.__file__).parent
        config = server.read_config(server.resolve_local_path('config.yaml'))
        for key in ('yunet_model', 'emotion_model', 'eye_model', 'mediapipe_eye_model', 'yawn_model'):
            with self.subTest(model=key):
                path = Path(server.resolve_local_path(config[key]))
                self.assertEqual(path.parent, directory / 'models')
                self.assertTrue(path.is_file())

    def test_empty_frame_returns_no_face(self):
        recognizer = server.YuNetEmotiEffRecognizer()
        ok, frame = cv2.imencode('.jpg', np.zeros((240, 320, 3), dtype=np.uint8))
        self.assertTrue(ok)
        result = recognizer.predict_from_bytes(frame.tobytes())
        self.assertEqual(result.status, 'no_face')
        self.assertIsNone(result.face_box)


class SchedulerTests(unittest.IsolatedAsyncioTestCase):
    async def test_latest_frame_per_user(self):
        scheduler = server.LatestFrameScheduler()
        await scheduler.submit('a', b'old', None)
        await scheduler.submit('b', b'other', None)
        await scheduler.submit('a', b'new', None)
        self.assertEqual((await scheduler.take())[:2], ('a', b'new'))
        self.assertEqual((await scheduler.take())[:2], ('b', b'other'))
        stats = await scheduler.snapshot()
        self.assertEqual(stats['droppedCount'], 1)
        self.assertEqual(stats['queuedUsers'], 0)
