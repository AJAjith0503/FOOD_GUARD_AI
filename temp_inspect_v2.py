
import tensorflow as tf
import os
import sys

# Try to capture output directly
model_path = r"d:\new_share\food_guard_ai_3\assets\models\food_freshness_model\food_freshness_model.tflite"

if not os.path.exists(model_path):
    print(f"Error: Model not found at {model_path}")
    sys.exit(1)

try:
    interpreter = tf.lite.Interpreter(model_path=model_path)
    interpreter.allocate_tensors()
    
    input_details = interpreter.get_input_details()
    output_details = interpreter.get_output_details()
    
    print(f"MODEL_INFO: {os.path.basename(model_path)}")
    print(f"INPUT_SHAPE: {input_details[0]['shape']}")
    print(f"OUTPUT_SHAPE: {output_details[0]['shape']}")
    
    if len(output_details[0]['shape']) == 2:
        print(f"NUM_CLASSES: {output_details[0]['shape'][1]}")
except Exception as e:
    print(f"ERROR: {e}")
