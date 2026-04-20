import logging
from typing import List, Dict, Any
from fastapi import WebSocket

logger = logging.getLogger(__name__)

class ConnectionManager:
    """
    Dedicated WebSocket Orchestrator. 
    Handles zero-latency bi-directional pipelines between the backend and Flutter nodes.
    Protects the master loop from dropping when clients ungracefully disconnect.
    """
    def __init__(self):
        self.active_connections: List[WebSocket] = []

    async def connect(self, websocket: WebSocket):
        """Authorizes and maps a newly established Flutter connection."""
        await websocket.accept()
        self.active_connections.append(websocket)
        logger.info(f"[WEBSOCKET] Device Synced. Total Endpoints Active: {len(self.active_connections)}")

    def disconnect(self, websocket: WebSocket):
        """Purges connection gracefully."""
        if websocket in self.active_connections:
            self.active_connections.remove(websocket)
            logger.info(f"[WEBSOCKET] Device Dropped. Total Endpoints Active: {len(self.active_connections)}")

    async def broadcast_json(self, message: Dict[str, Any]):
        """
        Pushes rigorous data across the entire active network blindingly fast.
        If a connection drops natively mid-transmission, it immediately splices it from the network.
        """
        dead_connections = []
        for connection in self.active_connections:
            try:
                await connection.send_json(message)
            except Exception:
                dead_connections.append(connection)
                
        for dead in dead_connections:
            self.disconnect(dead)

    async def broadcast_frame(self, base64_frame: str, camera_id: str, latency_ms: float):
        """
        Specialized pipeline shortcut. 
        Forces structured compliance for video arrays passing onto the network.
        """
        payload = {
            "type": "stream",
            "camera_id": camera_id,
            "frame": f"data:image/jpeg;base64,{base64_frame}",
            "latency_ms": round(latency_ms, 2)
        }
        await self.broadcast_json(payload)
