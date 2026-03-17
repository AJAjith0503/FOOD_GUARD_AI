
import tensorflow as tf
import os

model_path = r"d:\new_share\food_guard_ai_3\assets\models\food_freshness_model\food_freshness_model.tflite"

if not os.path.exists(model_path):
    print(f"Error: Model not found at {model_path}")
else:
    try:
        interpreter = tf.lite.Interpreter(model_path=model_path)
        interpreter.allocate_tensors()
        
        input_details = interpreter.get_input_details()
        output_details = interpreter.get_output_details()
        
        print(f"Model: {os.path.basename(model_path)}")
        print(f"Input Shape: {input_details[0]['shape']}")
        print(f"Output Shape: {output_details[0]['shape']}")
        
        # If output is [1, N], N is the number of classes
        if len(output_details[0]['shape']) == 2:
            print(f"Detected Classes: {output_details[0]['shape'][1]}")
    except Exception as e:
        print(f"Error inspecting model: {e}")
