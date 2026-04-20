import cv2
import numpy as np
import faiss
import logging
from typing import Dict, Any, List, Tuple

# Attempt to load SourceAFIS for true fingerprint minutiae extraction and matching
try:
    from sourceafis import FingerprintImage, FingerprintTemplate, FingerprintMatcher
    SOURCEAFIS_AVAILABLE = True
except ImportError:
    SOURCEAFIS_AVAILABLE = False
    logging.warning("sourceafis package not found. Please run 'pip install sourceafis'")

logger = logging.getLogger(__name__)

class FingerprintAIEngine:
    """
    Isolated, highly optimized Biometric Engine for Fingerprint matching.
    Enforces a strict 7-Step hybrid pipeline:
    1. Background Crop
    2. Normalization
    3. Denoising
    4. CLAHE Enhancement
    5. Minutiae Extraction
    6. Fast Similarity Search (FAISS)
    7. 1-to-1 Rigorous Matching (SourceAFIS)
    """

    def __init__(self):
        # Initialize any persistent parameters here
        self.default_size = (500, 500)
        self.match_threshold = 40.0  # Common threshold for reliable SourceAFIS matches
        
        # --- FIX: Stateful FAISS Index ---
        self.faiss_index = None
        self.is_faiss_built = False
        # ---------------------------------

    # =========================================================================
    # STEP 1: CROP (BACKGROUND REMOVAL)
    # =========================================================================
    def crop_background(self, img: np.ndarray) -> np.ndarray:
        """Isolates the fingerprint area using contours and bounding rects."""
        if len(img.shape) == 3:
            gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
        else:
            gray = img.copy()

        # Thresholding: Invert colors to make ridges pop
        _, thresh = cv2.threshold(gray, 240, 255, cv2.THRESH_BINARY_INV)
        
        # Find external contours bounding the fingerprint
        contours, _ = cv2.findContours(thresh, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
        
        if contours:
            # Isolate the largest contour assuming it's the fingerprint imprint
            c = max(contours, key=cv2.contourArea)
            x, y, w, h = cv2.boundingRect(c)
            
            # Avoid extreme clipping if the contour is too small
            if w > 50 and h > 50:
                cropped = gray[y:y+h, x:x+w]
                return cropped
                
        return gray

    # =========================================================================
    # STEP 2: NORMALIZATION
    # =========================================================================
    def normalize_img(self, img: np.ndarray) -> np.ndarray:
        """Standardizes size and illumination."""
        # Resize to standard AFIS dimensions
        resized = cv2.resize(img, self.default_size, interpolation=cv2.INTER_AREA)
        
        # Normalize mathematical bounds between absolute 0 and 255
        normalized = np.zeros_like(resized)
        cv2.normalize(resized, normalized, 0, 255, cv2.NORM_MINMAX)
        
        # Mean/Std balancing could theoretically be applied here using:
        # mean, std = cv2.meanStdDev(normalized)
        return normalized

    # =========================================================================
    # STEP 3: DENOISING
    # =========================================================================
    def denoise(self, img: np.ndarray) -> np.ndarray:
        """Removes sensor noise, ink bloats, and sweat pores from ridges."""
        # Median Blur destroys salt and pepper noise
        median = cv2.medianBlur(img, 3)
        
        # Gaussian Blur smooths rough ridges
        gaussian = cv2.GaussianBlur(median, (3, 3), 0)
        
        # Morphology (Closing) bridges small gaps in broken ridges
        kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (3, 3))
        denoised = cv2.morphologyEx(gaussian, cv2.MORPH_CLOSE, kernel)
        
        return denoised

    # =========================================================================
    # STEP 4: ENHANCEMENT
    # =========================================================================
    def enhance_contrast(self, img: np.ndarray) -> np.ndarray:
        """CLAHE radically deepens ridge contrast without washing out the center."""
        clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
        enhanced = clahe.apply(img)
        return enhanced

    # =========================================================================
    # STEP 5: MINUTIAE EXTRACTION
    # =========================================================================
    def extract_minutiae(self, processed_img: np.ndarray):
        """Converts an OpenCV image matrix into a SourceAFIS biometric template."""
        if not SOURCEAFIS_AVAILABLE:
            return None
            
        try:
            # Encode flat matrix back to safe binary format for the AFIS ingestion
            _, buffer = cv2.imencode('.png', processed_img)
            img_bytes = buffer.tobytes()
            
            # Construct the ISO standard Minutiae Tree
            afis_img = FingerprintImage(img_bytes)
            template = FingerprintTemplate(afis_img)
            return template
        except Exception as e:
            logger.error(f"[AFIS EXTRACTION ERROR] {e}")
            return None

    # =========================================================================
    # STEP 6: SIMILARITY SEARCH (FAISS)
    # =========================================================================
    def build_faiss_index(self, db_vectors: np.ndarray) -> None:
        """
        --- FIX: FAISS Index State Optimization ---
        Initializes and populates the FAISS HNSW index strictly ONCE.
        This must be called during FastAPI server startup, NOT per frame.
        """
        if db_vectors is None or len(db_vectors) == 0:
            self.is_faiss_built = False
            return
            
        try:
            d = db_vectors.shape[1]
            self.faiss_index = faiss.IndexHNSWFlat(d, 32)
            self.faiss_index.add(db_vectors.astype('float32'))
            self.is_faiss_built = True
            logger.info("Successfully built FAISS HNSW graph in memory.")
        except Exception as e:
            logger.error(f"[FAISS BUILD ERROR] {e}")
            self.is_faiss_built = False

    def fast_similarity_search(self, query_vector: np.ndarray, top_k: int = 5) -> List[int]:
        """
        Uses pre-built FAISS state to rapidly filter mathematically.
        No longer rebuilds the math graph per frame!
        """
        if not self.is_faiss_built or self.faiss_index is None:
            logger.warning("FAISS Index not built! Aborting fast filter.")
            return []
            
        try:
            query = np.expand_dims(query_vector, axis=0).astype('float32')
            distances, indices = self.faiss_index.search(query, top_k)
            return indices[0].tolist()
        except Exception as e:
            logger.error(f"[FAISS SEARCH ERROR] {e}")
            return []

    # =========================================================================
    # STEP 7: FINAL MATCHING (SourceAFIS)
    # =========================================================================
    def final_match(self, probe_template, candidate_templates: List) -> Tuple[float, bool, int]:
        """
        Rigorous 1-to-1 Minutiae spatial matching.
        Returns Match Score %, boolean is_match, and the index of the winning candidate.
        """
        if not candidate_templates or probe_template is None or not SOURCEAFIS_AVAILABLE:
            return 0.0, False, -1
            
        try:
            matcher = FingerprintMatcher(probe_template)
            
            best_score = 0.0
            best_idx = -1
            
            # Iterate only through the Top-K filtered candidates
            for i, candidate in enumerate(candidate_templates):
                if candidate is None:
                    continue
                score = matcher.match(candidate)
                if score > best_score:
                    best_score = score
                    best_idx = i
                    
            is_match = best_score >= self.match_threshold
            
            # Map native SourceAFIS unbounded arbitrary score logic to a human 100% scale
            # (Assuming 60.0 score roughly yields 100% confidence for display needs)
            score_percentage = min(100.0, (best_score / (self.match_threshold * 1.5)) * 100.0)
            
            return score_percentage, is_match, best_idx
            
        except Exception as e:
            logger.error(f"[AFIS MATCHING ERROR] {e}")
            return 0.0, False, -1

    # =========================================================================
    # MASTER ORCHESTRATOR
    # =========================================================================
    def execute_pipeline(self, 
                         raw_img: np.ndarray, 
                         query_vector: np.ndarray = None, 
                         candidate_templates: list = None) -> Dict[str, Any]:
        """Fully executes the 7-step pipeline gracefully."""
        
        # Steps 1 to 4: OpenCV Image Cleansing
        cropped = self.crop_background(raw_img)
        normalized = self.normalize_img(cropped)
        denoised = self.denoise(normalized)
        enhanced = self.enhance_contrast(denoised)
        
        # Step 5: Extract True Template
        probe_template = self.extract_minutiae(enhanced)

        response = {
            "is_match": False,
            "match_score_percent": 0.0,
            "matched_index": -1
        }

        # Check if FAISS is built or if we have candidate templates to run vs full match
        if not self.is_faiss_built and candidate_templates is None:
            # Registration Mode: Just returning the pipeline materials
            response["processed_img"] = enhanced
            response["template"] = probe_template
            return response

        # Step 6: FAISS HNSW Fast Filtering
        filtered_templates = []
        filtered_original_indices = []
        
        if self.is_faiss_built and query_vector is not None:
            # --- FIX: Filter purely by querying the state machine ---
            top_indices = self.fast_similarity_search(query_vector, top_k=5)
            
            for idx in top_indices:
                if candidate_templates and idx < len(candidate_templates):
                    filtered_templates.append(candidate_templates[idx])
                    filtered_original_indices.append(idx)
        else:
            # Bypass FAISS if no tensor was provided
            filtered_templates = candidate_templates
            filtered_original_indices = list(range(len(candidate_templates))) if candidate_templates else []

        # Step 7: The Rigorous SourceAFIS Minutiae Match
        score_percent, is_match, local_best_idx = self.final_match(probe_template, filtered_templates)
        
        final_global_idx = -1
        if local_best_idx != -1 and local_best_idx < len(filtered_original_indices):
            final_global_idx = filtered_original_indices[local_best_idx]

        response.update({
            "is_match": is_match,
            "match_score_percent": round(score_percent, 2),
            "matched_index": final_global_idx
        })

        return response
