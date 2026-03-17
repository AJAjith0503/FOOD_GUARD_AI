"""
Converts best_model.onnx (YOLOv8) to expiry_model.tflite
using onnx -> tensorflow -> tflite pipeline.
"""
import subprocess
import sys
import os

# Install required packages
def install(pkg):
    subprocess.check_call([sys.executable, "-m", "pip", "install", pkg, "-q"])

print("Installing onnx2tf...")
install("onnx2tf")

import onnx2tf
import shutil

ONNX_PATH = os.path.join(os.path.dirname(__file__), "best_model.onnx")
OUTPUT_DIR = os.path.join(os.path.dirname(__file__), "tflite_out")
FINAL_PATH = os.path.join(os.path.dirname(__file__), "expiry_model.tflite")

print(f"\nConverting: {ONNX_PATH}")

onnx2tf.convert(
    input_onnx_file_path=ONNX_PATH,
    output_folder_path=OUTPUT_DIR,
    output_tfv1_pb=False,
    copy_onnx_input_output_names_to_tflite=True,
    non_verbose=True,
)

# Find the generated tflite file
tflite_files = [f for f in os.listdir(OUTPUT_DIR) if f.endswith(".tflite")]
if not tflite_files:
    print("ERROR: No TFLite file generated!")
    sys.exit(1)

generated = os.path.join(OUTPUT_DIR, tflite_files[0])
shutil.copy(generated, FINAL_PATH)

size_mb = os.path.getsize(FINAL_PATH) / (1024 * 1024)
print(f"\n✅ Success! Saved to: {FINAL_PATH}")
print(f"   Size: {size_mb:.2f} MB")
print("\nNext step: flutter run")
