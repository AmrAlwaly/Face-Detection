import os
import logging
import numpy as np
from typing import Dict, Any, List, Tuple
from dotenv import load_dotenv
from supabase import create_client, Client

logger = logging.getLogger(__name__)

# Force load environment variables for security isolation
load_dotenv()

SUPABASE_URL = os.getenv("SUPABASE_URL")
SUPABASE_KEY = os.getenv("SUPABASE_SERVICE_ROLE_KEY")

class SupabaseManager:
    """
    The Supabase Administrative Bridge.
    Fully uncoupled from FastAPI HTTP logic.
    """
    def __init__(self):
        if not SUPABASE_URL or not SUPABASE_KEY:
            raise ValueError("CRITICAL: Supabase credentials missing from .env file.")
        
        self.client: Client = create_client(SUPABASE_URL, SUPABASE_KEY)

    # =========================================================================
    # CORE GETTERS
    # =========================================================================
    def get_all_targets(self) -> List[Dict[str, Any]]:
        try:
            response = self.client.table("targets").select("id, name, threat_level, face_vector, fingerprint_vector, fingerprint_template").execute()
            return response.data
        except Exception as e:
            logger.error(f"[DB ERROR] Error fetching targets: {e}")
            return []

    def get_cameras(self) -> List[Dict[str, Any]]:
        try:
            response = self.client.table("cameras").select("*").execute()
            return response.data
        except Exception as e:
            logger.error(f"[DB ERROR] Error fetching cameras: {e}")
            return []

    def get_logs(self, limit: int = 50) -> List[Dict[str, Any]]:
        try:
            # Join natively with targets table to get the human-readable names recursively
            response = self.client.table("detection_logs").select("*, targets(name, threat_level)").order("timestamp", desc=True).limit(limit).execute()
            return response.data
        except Exception as e:
            logger.error(f"[DB ERROR] Error fetching logs: {e}")
            return []

    # =========================================================================
    # CORE SETTERS
    # =========================================================================
    def add_target(self, metadata: dict) -> str:
        """Inserts target securely and returns the generated PG UUID."""
        try:
            response = self.client.table("targets").insert(metadata).execute()
            return response.data[0].get("id", "")
        except Exception as e:
            logger.error(f"[DB ERROR] Target insertion failed: {e}")
            return ""
            
    def update_fingerprint(self, target_id: str, vector: List[float], template_str: str) -> bool:
        """Appends biometric records to an existing target natively."""
        try:
            self.client.table("targets").update({
                "fingerprint_vector": vector,
                "fingerprint_template": template_str
            }).eq("id", target_id).execute()
            return True
        except Exception as e:
            logger.error(f"[DB ERROR] Fingerprint update failed: {e}")
            return False

    def add_camera_db(self, name: str, location: str, ip_url: str) -> Dict[str, Any]:
        """Registers a physical feed globally into the PostgreSQL node."""
        try:
            data = {"name": name, "location": location, "ip_url": ip_url, "status": "Online"}
            response = self.client.table("cameras").insert(data).execute()
            return response.data[0]
        except Exception as e:
            logger.error(f"[DB ERROR] Camera insertion failed: {e}")
            return {}

    def log_detection(self, target_id: str, camera_id: str, score: float) -> bool:
        try:
            data = {
                "target_id": target_id,
                "camera_id": camera_id,
                "similarity_score": score
            }
            self.client.table("detection_logs").insert(data).execute()
            return True
        except Exception as e:
            logger.error(f"[DB ERROR] Failed to log detection: {e}")
            return False

    def upload_image_bytes(self, file_bytes: bytes, filename: str, bucket_name: str = "targets") -> str:
        """
        Uploads directly from RAM (byte buffer) to avoid blocking the OS physical disk speeds natively.
        """
        try:
            destination_path = f"uploads/{filename}"
            self.client.storage.from_(bucket_name).upload(destination_path, file_bytes, file_options={"content-type": "image/jpeg"})
            return self.client.storage.from_(bucket_name).get_public_url(destination_path)
        except Exception as e:
            logger.error(f"[DB ERROR] Failed to upload blob: {e}")
            return ""

    # =========================================================================
    # DYNAMIC CACHE SYNC
    # =========================================================================
    def sync_ai_cache(self, fingerprint_engine) -> Tuple[List[str], np.ndarray, List[Any], List[dict]]:
        """
        Ignites the AI Pipeline caches. 
        Modified to also return native face_vectors and metadata globally to the main process cache.
        """
        targets = self.get_all_targets()
        
        target_ids = []
        fingerprint_vectors_list = []
        fingerprint_templates = []
        face_nodes = []
        
        for t in targets:
            tid = t.get("id")
            target_ids.append(tid)
            
            face_vec = t.get("face_vector")
            if face_vec:
                face_nodes.append({
                    "id": tid,
                    "name": t.get("name"),
                    "threat_level": t.get("threat_level"),
                    "vector": face_vec
                })
            
            f_vec = t.get("fingerprint_vector")
            fingerprint_vectors_list.append(f_vec if f_vec else [0.0] * 512)
            fingerprint_templates.append(t.get("fingerprint_template"))

        # Consolidate internal memory purely mathematically
        db_fingerprint_vectors = np.array(fingerprint_vectors_list, dtype='float32')

        # Trigger the critical FAISS graph build ONCE on the fingerprint engine!
        if db_fingerprint_vectors.size > 0:
            fingerprint_engine.build_faiss_index(db_fingerprint_vectors)
            
        logger.info(f"[CACHE SYNC] Successfully loaded {len(targets)} targets into RAM.")
        
        return target_ids, db_fingerprint_vectors, fingerprint_templates, face_nodes
