import os
import contextlib
import logging
import asyncio
import time
import base64
import psutil
import shutil
import cv2
import numpy as np
from datetime import datetime
from typing import Dict, Any, List

from fastapi import FastAPI, WebSocket, WebSocketDisconnect, File, UploadFile, BackgroundTasks, Form, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

# =========================================================================
# CORE MODULE IMPORTS (Enforcing Strict Modularity)
# =========================================================================
from database_manager import SupabaseManager
from ai_engine import AIVisionEngine, fast_numpy_cosine_similarity
from fingerprint_engine import FingerprintAIEngine
from camera_manager import StreamManager
from websocket_manager import ConnectionManager

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# =========================================================================
# GLOBAL SINGLETONS & IN-MEMORY STATE 
# =========================================================================
db_manager = SupabaseManager()
face_engine = AIVisionEngine()
fingerprint_engine = FingerprintAIEngine()
stream_manager = StreamManager()
ws_manager = ConnectionManager()

GLOBAL_AI_CACHE = {
    "target_ids": [],
    "face_nodes": [], # Dictionaries of {id, name, threat_level, vector}
    "fingerprint_db_vectors": None,
    "fingerprint_candidate_templates": []
}

# --- GLOBAL SYSTEM STATE ---
IS_TRACKING_ENABLED = True
LATENCY_BUFFER = [] # Used for 1s average calculation
# ---------------------------

background_tasks_server = set()

# =========================================================================
# PYDANTIC VALIDATION MODELS
# =========================================================================
class CameraCreate(BaseModel):
    name: str
    location: str
    ip_url: str

# =========================================================================
# VISION / ALERT LOOP
# =========================================================================
def get_hardware_metrics() -> Dict[str, Any]:
    cpu = psutil.cpu_percent(interval=None)
    ram = psutil.virtual_memory().percent
    disk = shutil.disk_usage("/")
    return {
        "type": "metrics",
        "cpu_usage": round(cpu, 1),
        "ram_usage": round(ram, 1),
        "disk_usage": round((disk.used / disk.total) * 100.0, 1)
    }

async def visual_ingestion_loop():
    logger.info("[Nerve Center] Booting Core Alert Operations.")
    last_metrics_time = time.time()
    
    while True:
        try:
            # 1. 1Hz Metric Throttling Loop
            # Only poll OS hardware usage exactly once per second to prevent thrashing
            current_time = time.time()
            if current_time - last_metrics_time >= 1.0:
                metrics = get_hardware_metrics()
                
                # --- PHASE 7: Aggregate Latency Metrics ---
                if LATENCY_BUFFER:
                    avg_latency = sum(LATENCY_BUFFER) / len(LATENCY_BUFFER)
                    metrics["inference_latency"] = round(avg_latency, 2)
                    LATENCY_BUFFER.clear()
                else:
                    metrics["inference_latency"] = 0.0
                # ------------------------------------------

                await ws_manager.broadcast_json(metrics)
                last_metrics_time = current_time

            active_frames = stream_manager.get_all_active_frames()
            
            for bundle in active_frames:
                frame = bundle["frame"]
                cam_id = bundle["camera_id"]
                location = bundle["location_name"]
                capture_timestamp = bundle["timestamp"]
                
                # --- PHASE 7: Skip AI processing if tracking is disabled ---
                if not IS_TRACKING_ENABLED:
                    # Still broadcast the frame so the UI doesn't freeze
                    await ws_manager.broadcast_frame(
                        base64.b64encode(cv2.imencode('.jpg', cv2.resize(frame, (640, 360)), [int(cv2.IMWRITE_JPEG_QUALITY), 60])[1]).decode('utf-8'),
                        cam_id, 
                        0.0
                    )
                    continue
                # ------------------------------------------------------------

                ai_result = await asyncio.to_thread(face_engine.process_frame, frame)
                latency_ms = (time.time() - capture_timestamp) * 1000.0
                
                # Cache latency for the 1s hardware metrics broadcast
                LATENCY_BUFFER.append(latency_ms)

                try:
                    resized = cv2.resize(frame, (640, 360))
                    _, buffer = cv2.imencode('.jpg', resized, [int(cv2.IMWRITE_JPEG_QUALITY), 60])
                    b64_frame = base64.b64encode(buffer).decode('utf-8')
                    await ws_manager.broadcast_frame(b64_frame, cam_id, latency_ms)
                except Exception as e:
                    pass

                # True Semantic Alert Mapping via GLOBAL_AI_CACHE
                if ai_result.get("detected") and ai_result.get("face_vector"):
                    query_vec = ai_result.get("face_vector")
                    
                    if GLOBAL_AI_CACHE["face_nodes"]:
                        pool_matrix = np.array([node["vector"] for node in GLOBAL_AI_CACHE["face_nodes"]])
                        similarities = fast_numpy_cosine_similarity(query_vec, pool_matrix)
                        best_match_idx = np.argmax(similarities)
                        best_score = float(similarities[best_match_idx])
                        
                        # --- DIAGNOSTIC LOG: Print score for every tracked face ---
                        logger.info(f"[DIAGNOSTIC] Tracked ID: {ai_result.get('track_id')} | Similarity: {best_score:.4f} | Threshold: 0.65")
                        # ---------------------------------------------------------
                        
                        if best_score >= 0.65: # --- ADJUSTED THREADHOLD: Lowered from 0.75 for debugging ---
                            match_node = GLOBAL_AI_CACHE["face_nodes"][best_match_idx]
                            
                            logger.info(f"🚨 MATCH DETECTED: {match_node['name']} (Score: {best_score:.2f})")
                            
                            db_manager.log_detection(
                                target_id=match_node["id"], 
                                camera_id=cam_id,
                                score=round(best_score * 100.0, 2)
                            )
                            
                            alert_payload = {
                                "type": "alert",
                                "target_name": match_node["name"],
                                "similarity_score": round(best_score * 100.0, 2),
                                "location": location,
                                "threat_level": match_node["threat_level"],
                                "cropped_face_url": "", # Optional dynamically appended url
                                "camera_id": cam_id,
                                "track_id": ai_result.get("track_id")
                            }
                            
                            logger.info(f"🚨 Sending WebSocket Alert for {match_node['name']}...")
                            await ws_manager.broadcast_json(alert_payload)
            
            await asyncio.sleep(0.03)

        except asyncio.CancelledError:
            break
        except Exception as e:
            await asyncio.sleep(1.0)


def sync_global_cache():
    """Forces the internal memory arrays to refresh exactly on DB writes."""
    target_ids, fp_vectors, fp_templates, face_nodes = db_manager.sync_ai_cache(fingerprint_engine)
    GLOBAL_AI_CACHE["target_ids"] = target_ids
    GLOBAL_AI_CACHE["fingerprint_db_vectors"] = fp_vectors
    GLOBAL_AI_CACHE["fingerprint_candidate_templates"] = fp_templates
    GLOBAL_AI_CACHE["face_nodes"] = face_nodes
    node_count = len(face_nodes)
    logger.info(f"🔄 Global RAM Cache Updated. {node_count} Target Nodes now active in memory.")


@contextlib.asynccontextmanager
async def lifespan(app: FastAPI):
    try:
        sync_global_cache()
        
        # --- PHASE 7: Webcam Fallback Logic ---
        db_cameras = db_manager.get_cameras()
        if not db_cameras:
            logger.info("[SERVER BOOT] No cameras in DB. Mounting local hardware Camera 0 (Webcam)...")
            stream_manager.add_camera("MAIN_WEBCAM_0", 0, "LOCAL_STATION")
        else:
            for cam in db_cameras:
                stream_manager.add_camera(str(cam.get("id")), cam.get("ip_url", ""), cam.get("location", "Zone X"))
        # --------------------------------------
        
        loop_task = asyncio.create_task(visual_ingestion_loop())
        background_tasks_server.add(loop_task)
    except Exception as e:
        logger.error(f"[CRITICAL BOOT FAILURE] {e}")

    yield 
    for task in background_tasks_server:
        task.cancel()
    stream_manager.shutdown_all()

app = FastAPI(title="SENTINEL MATRIX - Administration API", lifespan=lifespan)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_credentials=True, allow_methods=["*"], allow_headers=["*"])


# =========================================================================
# PHASE 6 ADMINISTRATIVE REST ENDPOINTS
# =========================================================================

def upload_image_task(img_bytes: bytes, filename: str, db_id: str):
    """Background task to avoid blocking API while cloud uploads run."""
    img_url = db_manager.upload_image_bytes(img_bytes, filename)
    # Ideally, we update the row here with the new URL dynamically (Omitted for brevity/modularity focus)

@app.post("/targets/register")
async def register_target(
    background_tasks: BackgroundTasks,
    name: str = Form(...),
    threat_level: str = Form("Low"),
    image: UploadFile = File(...)
):
    img_bytes = await image.read()
    nparr = np.frombuffer(img_bytes, np.uint8)
    img_cv = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
    
    if img_cv is None:
        raise HTTPException(status_code=400, detail="Invalid physically corrupted image natively.")
        
    vec = face_engine.extract_face_vector(img_cv)
    if not vec:
        logger.warning(f"❌ Verification Failed. No face vector extracted for {name}.")
        raise HTTPException(status_code=400, detail="No human face natively verifiable in payload.")
        
    logger.info(f"✅ Face AI Vector Generated for {name} (Length: {len(vec)})")
        
    metadata = {
        "name": name,
        "threat_level": threat_level,
        "face_vector": vec
    }
    
    db_id = db_manager.add_target(metadata)
    if not db_id:
        logger.error("❌ Database Write Failed natively.")
        raise HTTPException(status_code=500, detail="Native Postgres Exception.")

    logger.info(f"✅ Target [{name}] successfully saved to Supabase (ID: {db_id})")

    filename = f"{db_id}_{int(time.time())}.jpg"
    background_tasks.add_task(upload_image_task, img_bytes, filename, db_id)
    
    # Dynamic reload: Recognizes suspect strictly instantly exactly inside the stream.
    sync_global_cache()
    
    return {"status": "success", "message": f"Object [{name}] enrolled physically into the Matrix.", "id": db_id}

@app.post("/fingerprints/register")
async def register_fingerprint(
    target_id: str = Form(...),
    image: UploadFile = File(...)
):
    img_bytes = await image.read()
    nparr = np.frombuffer(img_bytes, np.uint8)
    img_cv = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
    
    if img_cv is None:
        raise HTTPException(status_code=400, detail="Invalid physical fingerprint matrix dropped.")
        
    # Execute native phase 2 extraction physically
    result = fingerprint_engine.execute_pipeline(img_cv, candidate_templates=None)
    template_data = result.get("template")
    
    if not template_data:
        raise HTTPException(status_code=400, detail="Fingerprint ridges deeply corrupted or completely unreadable.")
        
    # Assuming Deep Learning Vector extraction happens parallelly in a real scenario
    # We stub string template serialization natively
    serialized_template = str(template_data)  
    db_manager.update_fingerprint(target_id, [0.0]*512, serialized_template)
    
    sync_global_cache()
    return {"status": "success", "message": "Biometric appendage mapped securely."}

@app.post("/cameras")
async def add_camera(camera: CameraCreate):
    cam_db = db_manager.add_camera_db(camera.name, camera.location, camera.ip_url)
    if not cam_db:
        raise HTTPException(status_code=500, detail="Failed to map node into PostgreSQL.")
        
    cam_id = str(cam_db.get("id"))
    stream_manager.add_camera(cam_id, camera.ip_url, camera.location)
    return {"status": "success", "message": "Node dynamically synchronized completely natively into stream tracker."}

@app.get("/cameras")
async def get_cameras():
    db_cams = db_manager.get_cameras()
    active_status = {k: v.status for k, v in stream_manager.cameras.items()}
    
    for cam in db_cams:
        cam_id = str(cam.get("id"))
        cam["live_status"] = active_status.get(cam_id, "Offline natively")
        
    return {"status": "success", "data": db_cams}

@app.get("/logs")
async def fetch_logs(limit: int = 50):
    logs = db_manager.get_logs(limit=limit)
    return {"status": "success", "data": logs}

@app.post("/settings/tracking")
async def toggle_tracking(enabled: bool):
    global IS_TRACKING_ENABLED
    IS_TRACKING_ENABLED = enabled
    state_str = "ENABLED" if enabled else "DISABLED"
    logger.info(f"[SYSTEM SETTINGS] AI Tracking has been {state_str} by Administrator.")
    return {"status": "success", "is_tracking_enabled": IS_TRACKING_ENABLED}

@app.websocket("/ws/stream")
async def websocket_stream(websocket: WebSocket):
    await ws_manager.connect(websocket)
    try:
        while True:
            await websocket.receive_text()
    except WebSocketDisconnect:
        ws_manager.disconnect(websocket)
