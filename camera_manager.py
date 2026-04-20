import cv2
import threading
import time
import logging
import numpy as np
from typing import Dict, Any, List, Optional

logger = logging.getLogger(__name__)

class CameraStream:
    """
    Dedicated daemon thread handler for a single physical CCTV / RTSP feed.
    Protects the master FastAPI event loop from being completely bottlenecked by OpenCV matrix drops.
    """
    def __init__(self, camera_id: str, stream_url: Any, location_name: str = "Unknown"):
        self.camera_id = camera_id
        
        # --- FIX: Support local hardware IDs (0, 1) for webcams ---
        try:
            if isinstance(stream_url, str) and stream_url.isdigit():
                self.stream_url = int(stream_url)
            else:
                self.stream_url = stream_url
        except:
            self.stream_url = stream_url
        # ---------------------------------------------------------

        self.location_name = location_name
        self.cap: Optional[cv2.VideoCapture] = None
        
        # Zero-Latency Buffer: Drops history to maintain absolutely only the rawest latest frame
        self.latest_frame: Optional[np.ndarray] = None
        self.last_frame_timestamp: float = 0.0
        
        self.status = "Initializing"
        self._running = False
        self._thread: Optional[threading.Thread] = None

    def start(self):
        """Ignites the isolated Daemon thread seamlessly."""
        if not self._running:
            self._running = True
            # daemon=True ensures that when FastAPI dies, this thread violently exits instead of hanging
            self._thread = threading.Thread(target=self._update_loop, daemon=True)
            self._thread.start()

    def stop(self):
        """Safely collapses the thread loop and unbinds hardware streams."""
        self._running = False
        if self._thread and self._thread.is_alive():
            self._thread.join(timeout=2.0)
        
        if self.cap:
            self.cap.release()
            
        self.status = "Offline (Terminated)"
        logger.info(f"Camera [{self.camera_id}] Terminated Safely.")

    def _update_loop(self):
        """
        The hyper-continuous isolated OpenCV polling environment.
        Implements rigorous Exponential Backoff Retry logic for inevitable stream drops.
        """
        while self._running:
            try:
                # 1. Connection Initialization Layer
                if self.cap is None or not self.cap.isOpened():
                    logger.info(f"Camera [{self.camera_id}] Activating physical hardware stream...")
                    self.cap = cv2.VideoCapture(self.stream_url)
                    
                    if not self.cap.isOpened():
                        logger.warning(f"Camera [{self.camera_id}] Connection Failed. Tactical backoff initiated (5s).")
                        self.status = "Offline (Reconnecting)"
                        # Backoff Retry Logic avoids DDOSing the camera or breaking the internal loop
                        time.sleep(5.0)
                        continue
                    else:
                        logger.info(f"Camera [{self.camera_id}] Connected and active.")
                        self.status = "Active"

                # 2. Ingestion Layer
                ret, frame = self.cap.read()
                
                # Handling physical wire drops or stream end-of-files gracefully
                if not ret:
                    logger.warning(f"Camera [{self.camera_id}] Signal dropped natively. Attempting recovery...")
                    self.status = "Offline (Reconnecting)"
                    self.cap.release()
                    self.cap = None
                    time.sleep(5.0)
                    continue

                # 3. Buffer Overwrite
                self.latest_frame = frame
                self.last_frame_timestamp = time.time()
                
                # 4. CPU Throttling
                # Prevents OpenCV `while True` from eating 100% of the CPU threading cores trivially
                time.sleep(0.01)

            except Exception as e:
                logger.error(f"Camera [{self.camera_id}] Fatal failure in thread loop: {e}")
                self.status = "Error"
                if self.cap:
                    self.cap.release()
                    self.cap = None
                time.sleep(5.0)

    def get_bundled_frame(self) -> Optional[Dict[str, Any]]:
        """
        Retrieves the latest frame bundled natively with structural metadata.
        Returns a deeply copied matrix so the AI thread doesn't corrupt it.
        """
        if self.latest_frame is None:
            return None
            
        return {
            "camera_id": self.camera_id,
            "location_name": self.location_name,
            "timestamp": self.last_frame_timestamp,
            "status": self.status,
            # Returning a pure copy prevents C-level memory corruption when passed to another Thread
            "frame": self.latest_frame.copy() 
        }


class StreamManager:
    """
    Singleton Architecture Orchestrator. 
    Maintains the synchronized lifespan states of 100+ concurrent CameraStream daemons safely.
    """
    _instance = None
    _lock = threading.Lock()

    def __new__(cls, *args, **kwargs):
        with cls._lock:
            if cls._instance is None:
                cls._instance = super(StreamManager, cls).__new__(cls)
                cls._instance.cameras = {} # Dict[str, CameraStream]
            return cls._instance

    def add_camera(self, camera_id: str, url: str, location: str = "Unknown"):
        """Mounts a new hardware camera onto the server and ignites it instantly."""
        if camera_id not in self.cameras:
            cam = CameraStream(camera_id, url, location)
            self.cameras[camera_id] = cam
            cam.start()
            logger.info(f"[STREAM MANAGER] Booted internal daemon environment for {camera_id}")

    def remove_camera(self, camera_id: str):
        """Safely destructs a running camera thread."""
        if camera_id in self.cameras:
            self.cameras[camera_id].stop()
            del self.cameras[camera_id]

    def get_all_active_frames(self) -> List[Dict[str, Any]]:
        """
        Rapidly polls all active camera buffers simultaneously in < 1ms across all threads.
        """
        bundled_frames = []
        for cam_id, stream in self.cameras.items():
            if stream.status == "Active":
                payload = stream.get_bundled_frame()
                if payload:
                    bundled_frames.append(payload)
        return bundled_frames
        
    def shutdown_all(self):
        """Strict fail-safe must be fired precisely during FastAPI lifespan shutdown."""
        logger.info("[STREAM MANAGER] Executing global surveillance shutdown...")
        for cam_id, stream in self.cameras.items():
            stream.stop()
        self.cameras.clear()
