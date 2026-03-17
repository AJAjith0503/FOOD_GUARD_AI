"""
============================================================
  FoodGuard AI - YOLO to TFLite Conversion Script
  Run this in Google Colab for a clean, conflict-free environment.
  
  Steps:
  1. Upload 'best_model.pt' to Google Colab
  2. Run each cell in order
  3. Download 'expiry_model.tflite'
  4. Place it in: assets/models/expiry/expiry_model.tflite
============================================================
"""

# ── Cell 1: Install dependencies ──────────────────────────
# Run this first
"""
!pip install ultralytics onnx onnx2tf onnxruntime -q
"""

# ── Cell 2: Upload the model ──────────────────────────────
"""
from google.colab import files
uploaded = files.upload()  # Select best_model.pt
"""

# ── Cell 3: Export to ONNX ────────────────────────────────
"""
from ultralytics import YOLO

model = YOLO('best_model.pt')
model.export(format='onnx', imgsz=640, opset=12, simplify=True)
print("✅ ONNX export done → best_model.onnx")
"""

# ── Cell 4: Convert ONNX to TFLite ───────────────────────
"""
import onnx2tf

onnx2tf.convert(
    input_onnx_file_path='best_model.onnx',
    output_folder_path='tflite_out',
    non_verbose=True,
    copy_onnx_input_output_names_to_tflite=True,
)
print("✅ TFLite conversion done!")
"""

# ── Cell 5: Rename and Download ───────────────────────────
"""
import os, shutil

tflite_files = [f for f in os.listdir('tflite_out') if f.endswith('.tflite')]
print("Generated files:", tflite_files)

# Copy the main one
shutil.copy(os.path.join('tflite_out', tflite_files[0]), 'expiry_model.tflite')

from google.colab import files
files.download('expiry_model.tflite')
print("✅ Downloaded! Place it in: assets/models/expiry/expiry_model.tflite")
"""
