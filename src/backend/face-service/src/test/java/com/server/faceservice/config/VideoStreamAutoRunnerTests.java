package com.server.faceservice.config;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.assertFalse;

class VideoStreamAutoRunnerTests {
    @Test
    void onlyRecentFramesFromThisAttemptReportOnline() {
        assertTrue(VideoStreamAutoRunner.CameraRuntimeStatus.isReceiving("reconnecting", true, 8000, 6000, 10000));
        assertFalse(VideoStreamAutoRunner.CameraRuntimeStatus.isReceiving("reconnecting", false, 8000, 6000, 10000));
        assertFalse(VideoStreamAutoRunner.CameraRuntimeStatus.isReceiving("reconnecting", true, 8000, 8500, 10000));
        assertFalse(VideoStreamAutoRunner.CameraRuntimeStatus.isReceiving("reconnecting", true, 8000, 6000, 14000));
        assertFalse(VideoStreamAutoRunner.CameraRuntimeStatus.isReceiving("offline", true, 8000, 6000, 10000));
    }

    @Test
    void localSourceKeyUsesDeviceIndex() {
        CameraConfig camera = new CameraConfig("local", "Local", "local", 2, "", "local");
        assertEquals("local:2", VideoStreamAutoRunner.cameraSourceKey(camera));
    }

    @Test
    void rtspSourceKeyUsesUrl() {
        CameraConfig camera = new CameraConfig("remote", "Remote", "rtsp", 0, "rtsp://host/live", "remote");
        assertEquals("rtsp:rtsp://host/live", VideoStreamAutoRunner.cameraSourceKey(camera));
    }
}
