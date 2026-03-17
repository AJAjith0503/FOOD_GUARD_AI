
import os
import onnx
from onnx_tf.backend import prepare
import tensorflow as tf

def convert_onnx_to_tflite(onnx_path, tflite_path):
    print(f"Loading ONNX model from {onnx_path}...")
    onnx_model = onnx.load(onnx_path)
    
    print("Preparing TensorFlow representation...")
    tf_rep = prepare(onnx_model)
    
    tf_model_path = "tmp_tf_model"
    print(f"Exporting to TensorFlow saved model at {tf_model_path}...")
    tf_rep.export_graph(tf_model_path)
    
    print("Converting to TFLite...")
    converter = tf.lite.TFLiteConverter.from_saved_model(tf_model_path)
    # Optional: converter.optimizations = [tf.lite.Optimize.DEFAULT]
    tflite_model = converter.convert()
    
    print(f"Saving TFLite model to {tflite_path}...")
    with open(tflite_path, 'wb') as f:
        f.write(tflite_model)
    
    print("Cleanup...")
    # Add cleanup logic if needed
    
    print("Conversion complete!")

if __name__ == "__main__":
    project_root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    onnx_path = os.path.join(project_root, "assets", "models", "expiry", "best_model.onnx")
    tflite_path = os.path.join(project_root, "assets", "models", "expiry", "expiry_model.tflite")
    
    if os.path.exists(onnx_path):
        convert_onnx_to_tflite(onnx_path, tflite_path)
    else:
        print(f"Error: ONNX model not found at {onnx_path}")
