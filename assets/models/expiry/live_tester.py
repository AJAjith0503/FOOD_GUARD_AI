"""
 ╔══════════════════════════════════════════════════════════════╗
 ║       EXPIRY DATE DETECTION — LIVE AUTO-READ TESTER         ║
 ║   Detects region → Reads text via OCR → Shows Expiry Status ║
 ╚══════════════════════════════════════════════════════════════╝

  Fully automatic: Just point the camera at a food label.
  Controls:  S = Save screenshot   Q/ESC = Quit
"""

import cv2
import numpy as np
import time
import re
from datetime import datetime
from pathlib import Path
from ultralytics import YOLO
import easyocr

# ─── Configuration ───────────────────────────────────────────────
MODEL_PATH = Path(__file__).parent / "best_model.pt"
SAVE_DIR = Path(__file__).parent / "saved_detections"

CLASS_NAMES = {0: "Expiry Date", 1: "MFG / Best Before"}
CLASS_COLORS_BGR = {
    0: (255, 212, 0),    # Cyan
    1: (53, 107, 255),   # Orange
}


# ─── Date Parsing ────────────────────────────────────────────────

def parse_date(text):
    """Parse any date format from OCR text. Returns (datetime, type_str) or (None, 'UNKNOWN')."""
    if not text or len(text) < 3:
        return None, "UNKNOWN"

    original = text.upper().replace('\n', ' ').replace('|', '/').replace('\\', '/')

    # Determine type from keywords
    is_exp = any(kw in original for kw in ["EXP", "USE BY", "EXPIRY", "USE BEFORE", "VAL"])
    is_bb = any(kw in original for kw in ["BEST", "BB", "B.B", "BEFORE", "MFG", "PKD", "PACKED", "MFD"])
    date_type = "EXPIRY" if is_exp else ("MFG/BB" if is_bb else "EXPIRY")

    MONTHS = {
        'JAN': 1, 'FEB': 2, 'MAR': 3, 'APR': 4, 'MAY': 5, 'JUN': 6,
        'JUL': 7, 'AUG': 8, 'SEP': 9, 'OCT': 10, 'NOV': 11, 'DEC': 12
    }

    def build(day, month, year):
        try:
            if year < 100: year += 2000
            if not (2015 <= year <= 2040): return None
            if not (1 <= month <= 12): return None
            day = max(1, min(day, 31))
            if month in (4,6,9,11): day = min(day, 30)
            elif month == 2: day = min(day, 29)
            return datetime(year, month, day)
        except: return None

    # All patterns to try
    patterns = [
        # DD/MON/YYYY or DD-MON-YY  (e.g. 15/JAN/2025, 15-JAN-25)
        (r'(\d{1,2})\s*[/\-.\s]\s*([A-Z]{3,9})\s*[/\-.\s]\s*(\d{2,4})', 'dmy_alpha'),
        # MON/YYYY or MON-YY  (e.g. JAN/2025, JAN 25)
        (r'([A-Z]{3,9})\s*[/\-.\s]\s*(\d{2,4})', 'my_alpha'),
        # DD/MM/YYYY  (e.g. 15/01/2025)
        (r'(\d{1,2})\s*[/\-.\s]\s*(\d{1,2})\s*[/\-.\s]\s*(\d{4})', 'dmy_num4'),
        # YYYY/MM/DD  (e.g. 2025/01/15)
        (r'(20\d{2})\s*[/\-.\s]\s*(\d{1,2})\s*[/\-.\s]\s*(\d{1,2})', 'ymd'),
        # DD/MM/YY  (e.g. 15/01/25)
        (r'(\d{1,2})\s*[/\-.\s]\s*(\d{1,2})\s*[/\-.\s]\s*(\d{2})\b', 'dmy_num2'),
        # MM/YYYY  (e.g. 01/2025)
        (r'(\d{1,2})\s*[/\-.\s]\s*(\d{4})', 'my_num'),
    ]

    # Search near keywords first, then full text
    search_zones = []
    kw_patterns = [r'EXP(?:IRY)?\.?', r'USE\s*BY', r'BB', r'BEST\s*BEFORE',
                   r'MFG\.?', r'MFD\.?', r'PKD\.?', r'PACKED', r'VAL(?:ID)?']
    for kp in kw_patterns:
        m = re.search(kp, original)
        if m:
            search_zones.append(original[m.end():m.end()+35])

    search_zones.append(original)  # full text as fallback

    for zone in search_zones:
        for pattern, ptype in patterns:
            m = re.search(pattern, zone)
            if not m:
                continue
            g = m.groups()
            dt = None

            if ptype == 'dmy_alpha':
                mon_str = g[1][:3]
                if mon_str in MONTHS:
                    dt = build(int(g[0]), MONTHS[mon_str], int(g[2]))

            elif ptype == 'my_alpha':
                mon_str = g[0][:3]
                if mon_str in MONTHS:
                    dt = build(1, MONTHS[mon_str], int(g[1]))

            elif ptype == 'dmy_num4':
                dt = build(int(g[0]), int(g[1]), int(g[2]))

            elif ptype == 'ymd':
                dt = build(int(g[2]), int(g[1]), int(g[0]))

            elif ptype == 'dmy_num2':
                dt = build(int(g[0]), int(g[1]), int(g[2]))

            elif ptype == 'my_num':
                dt = build(1, int(g[0]), int(g[1]))

            if dt:
                return dt, date_type

    return None, "UNKNOWN"


# ─── Drawing ─────────────────────────────────────────────────────

def overlay_rect(img, pt1, pt2, color, alpha=0.7):
    """Draw a filled semi-transparent rectangle."""
    overlay = img.copy()
    cv2.rectangle(overlay, pt1, pt2, color, -1)
    cv2.addWeighted(overlay, alpha, img, 1 - alpha, 0, img)


def draw_box(img, x1, y1, x2, y2, cls_id, conf):
    """Draw detection box with corner brackets and label."""
    color = CLASS_COLORS_BGR.get(cls_id, (255, 255, 255))
    label = f"{CLASS_NAMES.get(cls_id, '?')} {conf:.0%}"

    # Thin box
    cv2.rectangle(img, (x1, y1), (x2, y2), color, 2)

    # Thick corner brackets
    c = min(25, (x2-x1)//4, (y2-y1)//4)
    t = 3
    cv2.line(img, (x1, y1), (x1+c, y1), color, t)
    cv2.line(img, (x1, y1), (x1, y1+c), color, t)
    cv2.line(img, (x2, y1), (x2-c, y1), color, t)
    cv2.line(img, (x2, y1), (x2, y1+c), color, t)
    cv2.line(img, (x1, y2), (x1+c, y2), color, t)
    cv2.line(img, (x1, y2), (x1, y2-c), color, t)
    cv2.line(img, (x2, y2), (x2-c, y2), color, t)
    cv2.line(img, (x2, y2), (x2, y2-c), color, t)

    # Label pill
    font = cv2.FONT_HERSHEY_SIMPLEX
    (tw, th), _ = cv2.getTextSize(label, font, 0.5, 1)
    overlay_rect(img, (x1, y1 - th - 12), (x1 + tw + 12, y1), color, alpha=0.85)
    cv2.putText(img, label, (x1 + 6, y1 - 6), font, 0.5, (0, 0, 0), 1, cv2.LINE_AA)


def draw_result_panel(img, status_text, date_str, date_type, raw_ocr, cls_id):
    """Draw the big result panel at the bottom of the screen."""
    h, w = img.shape[:2]

    panel_h = 130
    panel_y = h - panel_h - 50  # above the bottom bar

    # Panel background
    overlay_rect(img, (10, panel_y), (w - 10, panel_y + panel_h), (15, 15, 15), alpha=0.88)

    # Left accent bar
    if "EXPIRED" in status_text:
        accent = (0, 0, 255)
    elif "SAFE" in status_text:
        accent = (0, 220, 100)
    else:
        accent = (0, 200, 255)

    cv2.rectangle(img, (10, panel_y), (16, panel_y + panel_h), accent, -1)

    # Status (big text)
    font = cv2.FONT_HERSHEY_SIMPLEX
    cv2.putText(img, status_text, (30, panel_y + 38), font, 0.9, accent, 2, cv2.LINE_AA)

    # Date
    cv2.putText(img, f"Date Found: {date_str}", (30, panel_y + 68), font, 0.6, (255, 255, 255), 1, cv2.LINE_AA)

    # Type
    type_label = f"Detected as: {date_type}"
    cv2.putText(img, type_label, (30, panel_y + 92), font, 0.5, (160, 160, 160), 1, cv2.LINE_AA)

    # Raw OCR text
    raw_display = raw_ocr[:70] if raw_ocr else ""
    cv2.putText(img, f"OCR: {raw_display}", (30, panel_y + 116), font, 0.4, (100, 100, 100), 1, cv2.LINE_AA)


def draw_scanning_panel(img, raw_text=""):
    """Show that we're scanning for a date."""
    h, w = img.shape[:2]
    panel_h = 80
    panel_y = h - panel_h - 50

    overlay_rect(img, (10, panel_y), (w - 10, panel_y + panel_h), (15, 15, 15), alpha=0.8)
    cv2.rectangle(img, (10, panel_y), (16, panel_y + panel_h), (0, 200, 255), -1)

    font = cv2.FONT_HERSHEY_SIMPLEX
    # Animated dots
    dots = "." * (int(time.time() * 3) % 4)
    cv2.putText(img, f"Reading expiry date{dots}", (30, panel_y + 32),
                font, 0.7, (0, 200, 255), 2, cv2.LINE_AA)

    if raw_text:
        cv2.putText(img, f'OCR reads: "{raw_text[:60]}"', (30, panel_y + 60),
                    font, 0.45, (140, 140, 140), 1, cv2.LINE_AA)


# ─── Main ────────────────────────────────────────────────────────

def main():
    print("=" * 60)
    print("  EXPIRY DATE DETECTION — LIVE AUTO-READ TESTER")
    print("=" * 60)

    # Load model
    print(f"\n📦 Loading model: {MODEL_PATH.name}")
    if not MODEL_PATH.exists():
        print(f"❌ Model not found at {MODEL_PATH}")
        return
    model = YOLO(str(MODEL_PATH))
    print("✅ YOLO model loaded!")

    # Load OCR
    print("🔤 Loading EasyOCR (first time may download ~100MB)...")
    reader = easyocr.Reader(['en'], gpu=False, verbose=False)
    print("✅ EasyOCR ready!")

    # Open camera
    print("\n📷 Opening camera...")
    cap = cv2.VideoCapture(0)
    if not cap.isOpened():
        print("❌ Could not open camera! Check if another app is using it.")
        return

    cap.set(cv2.CAP_PROP_FRAME_WIDTH, 1280)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 720)
    actual_w = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
    actual_h = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
    print(f"✅ Camera: {actual_w}x{actual_h}")

    print("\n🟢 READY! Point camera at a food product label.")
    print("   The system will auto-detect and read expiry dates.")
    print("   Press S to save a screenshot, Q to quit.\n")

    # ── State ──
    OCR_INTERVAL = 1.5        # seconds between OCR scans (OCR is slow)
    last_ocr_time = 0
    current_result = None     # {"status": ..., "date_str": ..., "type": ..., "raw": ..., "cls_id": ...}
    result_hold_time = 0      # timestamp when result was found
    RESULT_DISPLAY_SECS = 8   # how long to keep showing a result
    last_raw_ocr = ""
    fps = 0
    frame_count = 0
    fps_timer = time.time()
    save_count = 0
    SAVE_DIR.mkdir(exist_ok=True)

    window_name = "Expiry Date Detection - Live Tester"
    cv2.namedWindow(window_name, cv2.WINDOW_NORMAL)
    cv2.resizeWindow(window_name, 960, 540)

    while True:
        ret, frame = cap.read()
        if not ret:
            break

        display = frame.copy()
        h, w = display.shape[:2]
        now = time.time()

        # ── FPS ──
        frame_count += 1
        if now - fps_timer >= 1.0:
            fps = frame_count / (now - fps_timer)
            frame_count = 0
            fps_timer = now

        # ── YOLO Detection (every frame — it's fast) ──
        results = model.predict(frame, conf=0.25, verbose=False)
        detections = []
        if results and len(results) > 0 and results[0].boxes is not None:
            for box in results[0].boxes:
                cls_id = int(box.cls[0])
                conf = float(box.conf[0])
                x1, y1, x2, y2 = [int(c) for c in box.xyxy[0].tolist()]
                detections.append((x1, y1, x2, y2, cls_id, conf))
                draw_box(display, x1, y1, x2, y2, cls_id, conf)

        # ── Auto OCR on detected regions ──
        if len(detections) > 0 and (now - last_ocr_time) > OCR_INTERVAL:
            last_ocr_time = now
            all_texts = []

            for (x1, y1, x2, y2, cls_id, conf) in detections:
                # Crop detected region with padding
                pad = 20
                ry1, ry2 = max(0, y1 - pad), min(h, y2 + pad)
                rx1, rx2 = max(0, x1 - pad), min(w, x2 + pad)
                roi = frame[ry1:ry2, rx1:rx2]

                if roi.size == 0:
                    continue

                # Run OCR on the cropped region
                ocr_out = reader.readtext(roi)
                texts = [r[1] for r in ocr_out if r[2] > 0.2]  # filter low conf
                region_text = " ".join(texts)
                if region_text.strip():
                    all_texts.append((region_text, cls_id))

            # Try to parse date from OCR results
            combined = " | ".join([t[0] for t in all_texts])
            last_raw_ocr = combined

            if combined.strip():
                found_date, date_type = parse_date(combined)

                if found_date:
                    today = datetime.now()
                    if found_date < today:
                        days_ago = (today - found_date).days
                        status = f"EXPIRED! ({days_ago} days ago)"
                    else:
                        days_left = (found_date - today).days
                        status = f"SAFE - {days_left} days remaining"

                    det_cls = all_texts[0][1] if all_texts else 0
                    current_result = {
                        "status": status,
                        "date_str": found_date.strftime("%d %b %Y"),
                        "type": date_type,
                        "raw": combined,
                        "cls_id": det_cls
                    }
                    result_hold_time = now

                    # Terminal output
                    icon = "❌" if "EXPIRED" in status else "✅"
                    print(f"  {icon} {status}  |  Date: {found_date.strftime('%d %b %Y')}  |  OCR: \"{combined[:50]}\"")

        # ── Draw result or scanning panel ──
        if current_result and (now - result_hold_time) < RESULT_DISPLAY_SECS:
            draw_result_panel(display,
                              current_result["status"],
                              current_result["date_str"],
                              current_result["type"],
                              current_result["raw"],
                              current_result["cls_id"])
        elif len(detections) > 0:
            draw_scanning_panel(display, last_raw_ocr)

        # ── Top HUD bar ──
        overlay_rect(display, (0, 0), (w, 48), (10, 10, 10), alpha=0.8)
        cv2.putText(display, "EXPIRY DATE DETECTOR", (14, 32),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 212, 255), 2, cv2.LINE_AA)

        # Live dot
        dot_color = (0, 255, 100)
        cv2.circle(display, (w - 130, 26), 6, dot_color, -1)
        cv2.putText(display, "LIVE", (w - 116, 32),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.5, dot_color, 1, cv2.LINE_AA)
        cv2.putText(display, f"{fps:.0f}fps", (w - 60, 32),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.4, (120, 120, 120), 1, cv2.LINE_AA)

        # Detection count
        det_text = f"{len(detections)} region(s) detected" if detections else "No date region detected — point at label"
        det_color = (0, 220, 100) if detections else (80, 80, 80)

        # Bottom bar
        overlay_rect(display, (0, h - 36), (w, h), (10, 10, 10), alpha=0.8)
        cv2.putText(display, det_text, (14, h - 12),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.45, det_color, 1, cv2.LINE_AA)
        cv2.putText(display, "S:Save  Q:Quit", (w - 140, h - 12),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.4, (80, 80, 80), 1, cv2.LINE_AA)

        # ── Show ──
        cv2.imshow(window_name, display)

        # ── Keys ──
        key = cv2.waitKey(1) & 0xFF
        if key == ord('q') or key == 27:
            break
        elif key == ord('s'):
            save_count += 1
            ts = datetime.now().strftime("%Y%m%d_%H%M%S")
            path = SAVE_DIR / f"detection_{ts}_{save_count}.jpg"
            cv2.imwrite(str(path), display)
            print(f"  💾 Saved: {path}")

    cap.release()
    cv2.destroyAllWindows()
    print("\n👋 Tester closed.")


if __name__ == "__main__":
    main()
