-- ==============================================================================
-- إعداد قاعدة البيانات - Supabase SQL Setup
-- 
-- يتم تنفيذ هذا النص البرمجي في خادم قاعدة البيانات لمرة واحدة لتأسيس الجداول 
-- ==============================================================================

-- تفعيل الدعم البرمجي لملحقات المتجهات المعقدة
-- تعتبر هذه الخطوة الأهم للتمكن من العمل على تحليل الشعاع الرياضي القادم من الذكاء الاصطناعي
CREATE EXTENSION IF NOT EXISTS vector;

-- جدول (targets): يحتفظ بقائمة المشتبه فيهم الجنائية
CREATE TABLE IF NOT EXISTS targets (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    crime_reason TEXT,
    image_url TEXT,
    threat_level VARCHAR(50) DEFAULT 'Low',
    -- تخزين متجه الوجوه الذي يتكون من 512 نقطة رياضية لوصف مقاييس وجه المجرم
    face_vector VECTOR(512), 
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- جدول (cameras): يحتفظ بكافة معرفات ومواقع أجهزة المراقبة في الميدان وروابط بثوها
CREATE TABLE IF NOT EXISTS cameras (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    location TEXT,
    ip_url TEXT NOT NULL,
    status VARCHAR(50) DEFAULT 'Offline',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- جدول (detection_logs): يحتفظ بسجلات الانذار والحالات التي يتم تأكيد تطابق بصمة لها
CREATE TABLE IF NOT EXISTS detection_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    target_id UUID REFERENCES targets(id) ON DELETE CASCADE, 
    camera_id UUID REFERENCES cameras(id) ON DELETE CASCADE,
    timestamp TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    similarity_score FLOAT NOT NULL,
    cropped_image_url TEXT, 
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- الفهرس (HNSW): مهمته البحث في قاعدة البيانات بشكل فائق السرعة
-- يمنع اختناق السيرفر عند وجود 100 ألف شخص في القوائم الأمنية ومقارنته بالصورة الحية
CREATE INDEX ON targets USING hnsw (face_vector vector_cosine_ops);


-- دالة الاتصال المباشر (RPC)
-- نبرمج الخادم لكي يبحث ويجد التطابقات فور تلقيه البصمة بدلاً من سحبها لبايثون
CREATE OR REPLACE FUNCTION match_face(query_embedding VECTOR(512), match_threshold FLOAT, match_count INT)
RETURNS TABLE (
    id UUID,
    name TEXT,
    crime_reason TEXT,
    threat_level VARCHAR(50),
    image_url TEXT,
    similarity FLOAT
)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT
        t.id,
        t.name,
        t.crime_reason,
        t.threat_level,
        t.image_url,
        -- رمز المتباينة <=> هو أمر حصري من سوبابيس لحساب المسافة الجيبية بدقة رياضية مذهلة
        1 - (t.face_vector <=> query_embedding) AS similarity
    FROM
        targets t
    WHERE
        -- تصفية وتجاهل الوجوه التي تحتوي على نسب تشابه مخفضة من استهلاك قوة الخادم
        1 - (t.face_vector <=> query_embedding) > match_threshold
    ORDER BY
        -- ترتيب التطابقات بحيث يظهر الشخص الأكثر تشابها في الخانة الأولى للاكتشاف
        t.face_vector <=> query_embedding
    LIMIT match_count;
END;
$$;
