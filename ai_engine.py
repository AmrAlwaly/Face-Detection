import time
import cv2
import numpy as np
import threading
from typing import Dict, Any, Optional, List
from ultralytics import YOLO
from deepface import DeepFace

# ==============================================================================
# الذكاء الاصطناعي - AI Engine
# 
# هذه الوحدة معزولة تماماً لضمان عدم استهلاك الذاكرة العشوائية بشكل متكرر
# مسؤولة عن تتبع الوجوه باستخدام YOLOv8 واستخراج البصمة الوجهية ArcFace
# ==============================================================================

class AIVisionEngine:
    # تطبيق نمط Singleton لضمان تحميل النماذج الضخمة مرة واحدة فقط في الذاكرة
    _instance = None
    _lock = threading.Lock()

    def __new__(cls, *args, **kwargs):
        with cls._lock:
            if cls._instance is None:
                cls._instance = super(AIVisionEngine, cls).__new__(cls)
                cls._instance._initialize()
            return cls._instance

    def _initialize(self):
        print("[AI ENGINE] Initializing YOLOv8 Object Tracker...")
        
        # تحميل نموذج الذكاء الاصطناعي للمتابعة 
        # مخصص لمتابعة صنف الأشخاص فقط لتخفيف العبء على المعالج
        self.yolo_model = YOLO("yolov8n.pt") 
        
        # ذاكرة تخزين مؤقتة (Dictionary) لمنع معالجة نفس الشخص عدة مرات
        self.tracking_memory = {}  
        self.memory_lock = threading.Lock()
        
        print("[AI ENGINE] Initializing DeepFace Architecture...")
        try:
            # تحميل أوزان شبكة ArcFace مسبقاً لمنع التأخير أثناء البث المباشر
            DeepFace.build_model("ArcFace")
            print("[AI ENGINE] Models Loaded Successfully.")
        except Exception as e:
            print(f"[AI ENGINE] Error during DeepFace initialization: {e}")

    def purify_image(self, img: np.ndarray) -> np.ndarray:
        try:
            gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
            
            # فلترة وتحسين الإضاءة في الصورة باستخدام خوارزمية CLAHE
            # هذه الخطوة مهمة جداً لرفع دقة استخراج الوجه في ظروف الإضاءة السيئة
            clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
            purified = clahe.apply(gray)
            
            # إعادة الصورة إلى الألوان الطبيعية لأن DeepFace يحتاج صور ملونة
            return cv2.cvtColor(purified, cv2.COLOR_GRAY2BGR) 
        except:
            return img

    def get_threat_level(self, dominant_emotion: str) -> str:
        # تقييم مستوى التهديد بناءً على تعابير الوجه المستخرجة
        high_threats = ['angry', 'disgust', 'fear']
        if dominant_emotion.lower() in high_threats:
            return "High"
        return "Low"

    def process_frame(self, frame: np.ndarray) -> Dict[str, Any]:
        start_time = time.perf_counter()
        
        # --- FIX: OOM Memory Leak Patch (TTL Cleanup) ---
        # Safely sweep memory every frame and purge IDs older than 300s (5 mins)
        current_time = time.time()
        with self.memory_lock:
            # Evaluating list explicitly to avoid modifying dict during iteration
            expired_ids = [t_id for t_id, timestamp in list(self.tracking_memory.items()) if current_time - timestamp > 300]
            for t_id in expired_ids:
                del self.tracking_memory[t_id]
        # ------------------------------------------------
        
        # تجهيز القالب الافتراضي للبيانات المرجعة للاستجابة السريعة
        result_payload = {
            "latency_ms": 0.0,
            "detected": False,
            "track_id": None,
            "face_vector": None,
            "cropped_image": None,
            "threat_level": "Low",
            "attributes": {}
        }
        
        try:
            # التعديل الجوهري هنا: إضافة tracker="botsort.yaml" لتشغيل الذاكرة البصرية
            # تحديد classes=[0] يجبر الخوارزمية على تجاهل السيارات والتركيز على البشر فقط
            results = self.yolo_model.track(
                frame, 
                persist=True, 
                tracker="botsort.yaml", 
                classes=[0], 
                verbose=False
            )
            
            # التحقق من وجود وجوه متبعة قبل استكمال المعالجة
            if not results or results[0].boxes is None or results[0].boxes.id is None:
                raise ValueError("No tracking IDs in frame.")

            # استخلاص إحداثيات المربعات المحيطة بالأشخاص وأرقامهم التسلسلية
            boxes = results[0].boxes.xyxy.cpu().numpy()
            track_ids = results[0].boxes.id.int().cpu().tolist()

            for box, t_id in zip(boxes, track_ids):
                
                # فحص الذاكرة: إذا تم تحليل هذا الشخص مسبقاً، تخطى المعالجة لتوفير قدرة الـ CPU
                with self.memory_lock:
                    if t_id in self.tracking_memory:
                        continue 

                x1, y1, x2, y2 = map(int, box)
                
                # إضافة توسيع (Padding) لمربع القص لضمان التقاط تفاصيل الوجه كاملة 
                h, w = frame.shape[:2]
                px, py = 20, 20
                x1, y1 = max(0, x1 - px), max(0, y1 - py)
                x2, y2 = min(w, x2 + px), min(h, y2 + py)
                
                cropped = frame[y1:y2, x1:x2]
                if cropped.size == 0:
                    continue
                    
                # تطبيق فلتر التصفية لرفع دقة الصورة قبل إعطائها لمحرك الوجوه
                purified_crop = self.purify_image(cropped)
                
                # استخراج البيانات الحيوية (العمر، الجنس، الانفعال) بصمت لمنع إزعاج الطرفية
                # منع إيقاف النظام في حالة فشل التقاط الوجه تماماً عبر enforce_detection=False
                analysis = DeepFace.analyze(img_path=purified_crop, actions=['emotion', 'age', 'gender'], enforce_detection=False, silent=True)
                if isinstance(analysis, list):
                    analysis = analysis[0]
                    
                # الإجراء الأهم: استخراج بصمة الوجه كشعاع بمقاس 512 نقطة باستخدام نموذج ArcFace
                embeddings = DeepFace.represent(img_path=purified_crop, model_name="ArcFace", enforce_detection=False)
                vector = embeddings[0]["embedding"]
                
                dom_emotion = analysis.get("dominant_emotion", "neutral")
                threat = self.get_threat_level(dom_emotion)
                
                # تدوين هذا الشخص في الذاكرة لتجاهل صوره في الإطارات القادمة
                with self.memory_lock:
                    self.tracking_memory[t_id] = time.time()

                # تجميع المخرجات النهائية لإرسالها إلى الخادم
                result_payload.update({
                    "detected": True,
                    "track_id": t_id,
                    "face_vector": vector,
                    "cropped_image": cropped,
                    "threat_level": threat,
                    "attributes": analysis
                })
                
                # كسر الحلقة للخروج فور معالجة وجه واحد لعدم تعطيل البث المباشر
                break 

        except Exception as e:
            pass 
            
        result_payload["latency_ms"] = (time.perf_counter() - start_time) * 1000
        return result_payload

    def extract_face_vector(self, img_np: np.ndarray) -> List[float]:
        """Strictly extracts the mathematical 512D ArcFace vector for static image registration."""
        try:
            purified = self.purify_image(img_np)
            embeddings = DeepFace.represent(img_path=purified, model_name="ArcFace", enforce_detection=False)
            return embeddings[0]["embedding"]
        except Exception as e:
            print(f"[FACE EXTRACTION ERROR] {e}")
            return []


def fast_numpy_cosine_similarity(query_vector: List[float], pool_matrix: np.ndarray) -> np.ndarray:
    Q = np.array(query_vector)
    
    # دالة مطابقة سريعة تعمل مباشرة على الذاكرة العشوائية لحساب نسبة التشابه الجيبية (Cosine)
    # تستخدم في حال تم جلب كامل قاعدة البيانات من Supabase
    dot_product = np.dot(pool_matrix, Q)
    norm_pool = np.linalg.norm(pool_matrix, axis=1)
    norm_q = np.linalg.norm(Q)
    denom = norm_pool * norm_q
    
    # تأمين العملية الحسابية ضد حوادث القسمة على صفر
    denom[denom == 0] = 1e-10 
    
    similarities = dot_product / denom
    return similarities
